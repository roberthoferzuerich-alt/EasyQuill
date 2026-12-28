import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'story_book_mode_screen.dart';
import '../services/markdown_lint_engine.dart';
import '../widgets/find_replace_dialog.dart';
import '../widgets/floating_image_frame.dart';
import '../widgets/image_crop_dialog.dart';
import '../widgets/markdown_lint_panel.dart';
import '../widgets/note_qr_dialog.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/markdown_image_store.dart';
import '../../../data/services/pdf_export_helper.dart';
import '../../../data/services/tts_service.dart';
import '../../../data/services/web_file_download.dart';
import '../../../theme/background_pattern_painter.dart';

enum ViewMode { editor, preview, split }

class MarkdownEditorScreen extends StatefulWidget {
  final NoteModel note;

  const MarkdownEditorScreen({super.key, required this.note});

  @override
  State<MarkdownEditorScreen> createState() => _MarkdownEditorScreenState();
}

class _MarkdownEditorScreenState extends State<MarkdownEditorScreen> {
  final DatabaseService _databaseService = DatabaseService();
  late _MarkdownSyntaxController _textController;
  late TextEditingController _titleController;
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _editorFocusNode = FocusNode();
  final ValueNotifier<String> _saveStatusNotifier = ValueNotifier<String>('');
  ViewMode _currentMode = ViewMode.split;
  DateTime? _reminderAt;
  bool _movedToTrash = false;
  Timer? _autoSaveTimer;
  List<MarkdownIssue> _lintIssues = const [];
  MarkdownIssue? _selectedLintIssue;
  bool _showLintPanel = false;
  String? _floatingImageSource;
  bool _showSearchBar = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<({int start, int end})> _searchMatches = const [];
  int _activeSearchMatchIndex = -1;
  static const String _authorTagPrefix = 'author:';
  static const String _defaultAuthorPrefsKey = 'default_note_author';

  /// Extrahiert alle Markdown-Überschriften (`#`, `##`, `###`) außerhalb von Code-Blöcken
  /// für das Kapitel-Inhaltsverzeichnis (Schnellsprung).
  static List<({int level, String title, int offset, int line})>
      extractMarkdownHeadings(String markdown) {
    final result = <({int level, String title, int offset, int line})>[];
    final lines = markdown.split('\n');
    var offset = 0;
    var inCodeBlock = false;
    final headingRegex = RegExp(r'^(#{1,3})\s+(.+?)\s*#*$');

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.startsWith('```')) {
        inCodeBlock = !inCodeBlock;
      } else if (!inCodeBlock) {
        final match = headingRegex.firstMatch(trimmed);
        if (match != null) {
          final level = match.group(1)!.length;
          final cleanTitle = match
              .group(2)!
              .replaceAll(RegExp(r'[*_`]+'), '')
              .trim();
          if (cleanTitle.isNotEmpty) {
            result.add((
              level: level,
              title: cleanTitle,
              offset: offset,
              line: i + 1,
            ));
          }
        }
      }
      offset += line.length + 1;
    }
    return result;
  }

  void _openStoryBookMode() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryBookModeScreen(
          title: _titleController.text.trim(),
          author: _author,
          markdownText: _textController.text,
          imageBuilder: _buildMarkdownImage,
        ),
      ),
    );
  }

  void _showChapterTocSheet() {
    final headings = extractMarkdownHeadings(_textController.text);
    if (headings.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Keine Überschriften (# / ##) im Dokument gefunden.'),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          key: const Key('markdown_toc_sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  const Icon(Icons.toc, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Inhaltsverzeichnis (${headings.length})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: headings.length,
                itemBuilder: (context, index) {
                  final h = headings[index];
                  final indent = (h.level - 1) * 16.0;
                  return ListTile(
                    key: Key('toc_heading_$index'),
                    dense: true,
                    contentPadding: EdgeInsets.only(
                      left: 20 + indent,
                      right: 16,
                    ),
                    leading: Text(
                      'H${h.level}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    title: Text(
                      h.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: h.level == 1
                            ? FontWeight.bold
                            : FontWeight.w500,
                        fontSize: h.level == 1 ? 14.5 : 13.5,
                      ),
                    ),
                    trailing: Text(
                      'Z. ${h.line}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.55),
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      if (_currentMode == ViewMode.preview) {
                        setState(() => _currentMode = ViewMode.split);
                      }
                      final safeOffset = h.offset.clamp(
                        0,
                        _textController.text.length,
                      );
                      _textController.selection = TextSelection.collapsed(
                        offset: safeOffset,
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          duration: const Duration(seconds: 1),
                          content: Text('Gesprungen zu: ${h.title}'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _showTtsBar = false;
  bool _isSpeaking = false;
  double _ttsRate = 0.88;
  TtsStoryPreset _ttsPreset = TtsStoryPreset.maerlitante;
  String? _ttsVoiceName;
  List<TtsVoiceInfo> _availableTtsVoices = const [];
  late List<String> _tags;
  late DateTime _noteDate;
  String _author = '';

  @override
  void initState() {
    super.initState();
    _textController = _MarkdownSyntaxController(text: widget.note.markdownText);
    _titleController = TextEditingController(text: widget.note.title);
    _reminderAt = widget.note.reminderAt;
    _tags = List<String>.from(widget.note.tags);
    _noteDate = widget.note.createdAt;
    _author = _extractAuthorFromTags(_tags);
    _loadDefaultAuthorIfEmpty();
    _loadTtsPreferences();
    _runMarkdownLint();
    _textController.addListener(_onBodyChanged);
    _initImagesAndCompact();
  }

  Future<void> _loadTtsPreferences() async {
    final prefs = await TtsService.loadPreferences();
    if (!mounted) return;
    setState(() {
      _ttsPreset = prefs.preset;
      _ttsRate = prefs.preset.defaultRate;
      _ttsVoiceName = prefs.voiceName;
    });
  }

  Future<void> _loadAvailableTtsVoices() async {
    final voices = await TtsService.getAvailableVoices();
    if (!mounted) return;
    setState(() {
      _availableTtsVoices = voices;
      if (_ttsVoiceName != null &&
          !voices.any((v) => v.name == _ttsVoiceName)) {
        _ttsVoiceName = null;
      }
    });
  }

  Future<void> _initImagesAndCompact() async {
    await MarkdownImageStore.initialize();
    final current = _textController.text;
    if (current.contains('data:image/')) {
      final compacted = await MarkdownImageStore.compactInlineDataUrls(current);
      if (mounted && compacted != _textController.text) {
        _textController.text = compacted;
        widget.note.markdownText = compacted;
        _runMarkdownLint();
        _scheduleAutoSave();
      }
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _runMarkdownLint() {
    final issues = MarkdownLintEngine.analyze(_textController.text);
    _lintIssues = issues;
    _textController.issues = issues;
    if (_selectedLintIssue != null) {
      final stillExists = issues.any(
        (i) =>
            i.ruleId == _selectedLintIssue!.ruleId &&
            i.lineNumber == _selectedLintIssue!.lineNumber,
      );
      if (!stillExists) {
        _selectedLintIssue = null;
        _textController.selectedIssue = null;
      }
    }
  }

  void _scheduleAutoSave() {
    if (_movedToTrash) return;
    _saveStatusNotifier.value = '';
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(seconds: 2), () {
      _saveNote(fromAutoSave: true);
    });
  }

  void _onBodyChanged() {
    if (_movedToTrash) return;
    _runMarkdownLint();
    if (_showSearchBar && _searchController.text.isNotEmpty) {
      _updateSearchMatches(_searchController.text, jumpToActive: false);
    }
    _scheduleAutoSave();
  }

  void _toggleSearchBar() {
    setState(() {
      _showSearchBar = !_showSearchBar;
      if (_showSearchBar) {
        _updateSearchMatches(_searchController.text, jumpToActive: false);
      } else {
        _searchMatches = const [];
        _activeSearchMatchIndex = -1;
        _textController.searchMatches = const [];
        _textController.activeSearchMatchIndex = -1;
      }
    });
    if (_showSearchBar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    }
  }

  void _updateSearchMatches(String query, {bool jumpToActive = true}) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchMatches = const [];
        _activeSearchMatchIndex = -1;
        _textController.searchMatches = const [];
        _textController.activeSearchMatchIndex = -1;
      });
      return;
    }

    final text = _textController.text;
    final pattern = RegExp(RegExp.escape(trimmed), caseSensitive: false);
    final matches = pattern
        .allMatches(text)
        .map((m) => (start: m.start, end: m.end))
        .toList();

    final nextIndex = matches.isEmpty
        ? -1
        : (_activeSearchMatchIndex >= 0 &&
                _activeSearchMatchIndex < matches.length)
            ? _activeSearchMatchIndex
            : 0;

    setState(() {
      _searchMatches = matches;
      _activeSearchMatchIndex = nextIndex;
      _textController.searchMatches = matches;
      _textController.activeSearchMatchIndex = nextIndex;
    });

    if (jumpToActive && nextIndex >= 0) {
      _selectSearchMatch(nextIndex);
    }
  }

  void _jumpSearchMatch(int delta) {
    if (_searchMatches.isEmpty) return;
    final nextIndex =
        (_activeSearchMatchIndex + delta) % _searchMatches.length;
    final wrappedIndex =
        nextIndex < 0 ? nextIndex + _searchMatches.length : nextIndex;
    setState(() {
      _activeSearchMatchIndex = wrappedIndex;
      _textController.activeSearchMatchIndex = wrappedIndex;
    });
    _selectSearchMatch(wrappedIndex);
  }

  void _selectSearchMatch(int index) {
    if (index < 0 || index >= _searchMatches.length) return;
    final match = _searchMatches[index];
    final textLen = _textController.text.length;
    final start = match.start.clamp(0, textLen);
    final end = match.end.clamp(start, textLen);
    if (_currentMode == ViewMode.preview) {
      setState(() => _currentMode = ViewMode.split);
    }
    _textController.selection = TextSelection(
      baseOffset: start,
      extentOffset: end,
    );
  }

  Future<void> _openFindReplaceDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => FindReplaceDialog(
        initialQuery: _searchController.text,
        getText: () => _textController.text,
        applyEdit: (start, length, replacement) {
          final current = _textController.text;
          final safeStart = start.clamp(0, current.length);
          final safeEnd = (safeStart + length).clamp(safeStart, current.length);
          final updated = current.replaceRange(safeStart, safeEnd, replacement);
          _textController.value = TextEditingValue(
            text: updated,
            selection: TextSelection.collapsed(
              offset: (safeStart + replacement.length).clamp(0, updated.length),
            ),
          );
          _runMarkdownLint();
          _scheduleAutoSave();
          if (mounted) setState(() {});
        },
        onSelectMatch: (start, end) {
          final textLen = _textController.text.length;
          final s = start.clamp(0, textLen);
          final e = end.clamp(s, textLen);
          if (_currentMode == ViewMode.preview) {
            setState(() => _currentMode = ViewMode.split);
          }
          _textController.selection = TextSelection(
            baseOffset: s,
            extentOffset: e,
          );
        },
      ),
    );
    if (mounted && _showSearchBar && _searchController.text.isNotEmpty) {
      _updateSearchMatches(_searchController.text, jumpToActive: false);
    }
  }

  String _extractAuthorFromTags(List<String> tags) {
    for (final t in tags) {
      if (t.startsWith(_authorTagPrefix)) {
        return t.substring(_authorTagPrefix.length).trim();
      }
    }
    return '';
  }

  Future<void> _loadDefaultAuthorIfEmpty() async {
    if (_author.isNotEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_defaultAuthorPrefsKey)?.trim() ?? '';
    if (!mounted || saved.isEmpty || _author.isNotEmpty) return;
    setState(() {
      _author = saved;
      _syncAuthorTag();
    });
  }

  void _syncAuthorTag() {
    _tags.removeWhere((t) => t.startsWith(_authorTagPrefix));
    final clean = _author.trim();
    if (clean.isNotEmpty) {
      _tags.add('$_authorTagPrefix$clean');
    }
    widget.note.tags = List<String>.from(_tags);
  }

  String _formatShortDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d.$m.${dt.year}';
  }

  Future<void> _editAuthorDialog() async {
    var draft = _author;
    const suggestions = ['Robert', 'Opa', 'Mama', 'Zoe', 'Jil'];

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ersteller zuweisen'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                key: const Key('markdown_author_dialog_field'),
                initialValue: _author,
                autofocus: true,
                onChanged: (val) => draft = val,
                decoration: const InputDecoration(
                  labelText: 'Name des Erstellers',
                  hintText: 'z. B. Robert',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onFieldSubmitted: (val) =>
                    Navigator.pop(dialogContext, val.trim()),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final name in suggestions)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(name, style: const TextStyle(fontSize: 12)),
                      onPressed: () => Navigator.pop(dialogContext, name),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            key: const Key('markdown_author_dialog_save'),
            onPressed: () => Navigator.pop(dialogContext, draft.trim()),
            child: const Text('Übernehmen'),
          ),
        ],
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      _author = result;
      _syncAuthorTag();
    });
    if (result.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_defaultAuthorPrefsKey, result);
    }
    _scheduleAutoSave();
  }

  Future<void> _pickNoteDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _noteDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _noteDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _noteDate.hour,
        _noteDate.minute,
      );
      widget.note.createdAt = _noteDate;
    });
    _scheduleAutoSave();
  }

  Widget _buildTitleMetaChips(Color textColor) {
    return Row(
      key: const Key('markdown_title_meta_row'),
      mainAxisSize: MainAxisSize.min,
      children: [
        ActionChip(
          key: const Key('markdown_author_chip'),
          visualDensity: VisualDensity.compact,
          avatar: Icon(
            Icons.person_outline,
            size: 15,
            color: textColor.withValues(alpha: 0.75),
          ),
          label: Text(
            _author.isEmpty ? 'Ersteller' : _author,
            style: TextStyle(
              fontSize: 12,
              color: _author.isEmpty
                  ? textColor.withValues(alpha: 0.6)
                  : textColor,
            ),
          ),
          onPressed: _editAuthorDialog,
        ),
        const SizedBox(width: 6),
        ActionChip(
          key: const Key('markdown_date_chip'),
          visualDensity: VisualDensity.compact,
          avatar: Icon(
            Icons.calendar_today_outlined,
            size: 14,
            color: textColor.withValues(alpha: 0.75),
          ),
          label: Text(
            _formatShortDate(_noteDate),
            style: TextStyle(fontSize: 12, color: textColor),
          ),
          onPressed: _pickNoteDate,
        ),
      ],
    );
  }

  void _toggleStoryTag(String tag) {
    setState(() {
      if (_tags.contains(tag)) {
        _tags.remove(tag);
      } else {
        _tags.add(tag);
        if ((tag == 'Zoe' || tag == 'Jil') && !_tags.contains('Geschichten')) {
          _tags.add('Geschichten');
        }
      }
      widget.note.tags = List<String>.from(_tags);
    });
    _scheduleAutoSave();
  }

  Future<void> _exportJson() async {
    try {
      await _saveNote();
      final title = _titleController.text.trim().isEmpty
          ? 'Notiz'
          : _titleController.text.trim();
      final safeTitle = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final fileName = '$safeTitle.json';
      final jsonStr = DatabaseService.exportSingleNoteToJson(widget.note);
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));

      if (kIsWeb) {
        await WebFileDownload.downloadBytes(bytes: bytes, fileName: fileName);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('JSON-Datei „$fileName“ heruntergeladen!')),
          );
        }
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$fileName');
        await file.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(file.path)], subject: 'JSON Export: $title');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fehler beim JSON-Export: $e')));
      }
    }
  }

  Future<void> _openQrDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => NoteQrDialog(
        title: _titleController.text,
        bodyText: _textController.text,
      ),
    );
  }

  Future<void> _toggleTtsSpeaking() async {
    if (_isSpeaking) {
      await TtsService.stop();
      if (mounted) setState(() => _isSpeaking = false);
      return;
    }

    final titlePart = _titleController.text.trim();
    final bodyPart = TtsService.prepareStorySpeechText(
      _textController.text,
      preset: _ttsPreset,
    );
    final combined = [
      if (titlePart.isNotEmpty) '$titlePart.',
      if (bodyPart.isNotEmpty) bodyPart,
    ].join(' ... ');

    if (combined.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kein Text zum Vorlesen vorhanden.')),
        );
      }
      return;
    }

    setState(() => _isSpeaking = true);
    final started = await TtsService.speak(
      combined,
      rate: _ttsRate,
      pitch: _ttsPreset.pitch,
      lang: _ttsPreset.preferredLang,
      voiceName: _ttsVoiceName,
      preferFemale: _ttsPreset.preferFemale,
      onComplete: () {
        if (mounted) setState(() => _isSpeaking = false);
      },
    );
    if (!started && mounted) {
      setState(() => _isSpeaking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Vorlesefunktion wird auf dieser Plattform nicht unterstützt (verfügbar in WebApp, Android & Windows).',
          ),
        ),
      );
    }
  }

  void _onContentChanged() {
    _scheduleAutoSave();
  }

  void _selectLintIssue(MarkdownIssue issue) {
    final textLen = _textController.text.length;
    final start = issue.startOffset.clamp(0, textLen);
    final end = issue.endOffset.clamp(start, textLen);
    setState(() {
      if (_currentMode == ViewMode.preview) {
        _currentMode = ViewMode.split;
      }
      _selectedLintIssue = issue;
      _textController.selectedIssue = issue;
    });
    _editorFocusNode.requestFocus();
    _textController.selection = TextSelection(
      baseOffset: start,
      extentOffset: end,
    );
  }

  void _acceptLintFix(MarkdownIssue issue) {
    final previousText = _textController.text;
    final fixedText = MarkdownLintEngine.applyFix(previousText, issue);
    if (fixedText == previousText) return;

    final cursorOffset = issue.startOffset.clamp(0, fixedText.length);
    _textController.value = TextEditingValue(
      text: fixedText,
      selection: TextSelection.collapsed(offset: cursorOffset),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Korrigiert: ${issue.title}'),
          action: SnackBarAction(
            label: 'Rückgängig',
            onPressed: () {
              _textController.value = TextEditingValue(
                text: previousText,
                selection: TextSelection.collapsed(
                  offset: cursorOffset.clamp(0, previousText.length),
                ),
              );
            },
          ),
        ),
      );
    }
  }

  void _acceptAllLintFixes() {
    final previousText = _textController.text;
    final fixedText = MarkdownLintEngine.applyAllFixes(previousText);
    if (fixedText == previousText) return;

    _textController.value = TextEditingValue(
      text: fixedText,
      selection: TextSelection.collapsed(
        offset: _textController.selection.baseOffset.clamp(0, fixedText.length),
      ),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Alle Markdown-Korrekturen angewendet.'),
          action: SnackBarAction(
            label: 'Rückgängig',
            onPressed: () {
              _textController.value = TextEditingValue(
                text: previousText,
                selection: TextSelection.collapsed(
                  offset: _textController.selection.baseOffset.clamp(
                    0,
                    previousText.length,
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    TtsService.stop();
    _autoSaveTimer?.cancel();
    _textController.removeListener(_onBodyChanged);
    _titleFocusNode.dispose();
    _editorFocusNode.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _saveStatusNotifier.dispose();
    _textController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _saveNote({bool fromAutoSave = false}) async {
    if (_movedToTrash) return;
    _autoSaveTimer?.cancel();
    final title = _titleController.text.trim();
    final content = _textController.text.trim();

    if (title.isEmpty && content.isEmpty) {
      if (!fromAutoSave &&
          widget.note.id != NoteModel.autoIncrementId &&
          widget.note.id > 0) {
        await _databaseService.deleteNote(widget.note.id);
      }
      return;
    }

    if (fromAutoSave && mounted) {
      _saveStatusNotifier.value = 'Speichert…';
    }

    widget.note.title = title.isEmpty ? 'Unbenannte Notiz' : title;
    widget.note.markdownText = _textController.text;
    _syncAuthorTag();
    widget.note.tags = List<String>.from(_tags);
    widget.note.createdAt = _noteDate;
    widget.note.updatedAt = DateTime.now();
    widget.note.reminderAt = _reminderAt;
    await _databaseService.saveNote(widget.note);

    if (fromAutoSave && mounted) {
      _saveStatusNotifier.value = 'Gespeichert';
    }
  }

  Future<void> _moveToTrash() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('In den Papierkorb?'),
        content: const Text(
          'Möchtest du diese Notiz in den Papierkorb verschieben?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Verschieben',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    _movedToTrash = true;
    _autoSaveTimer?.cancel();
    if (widget.note.id != NoteModel.autoIncrementId && widget.note.id > 0) {
      widget.note.isDeleted = true;
      await _databaseService.saveNote(widget.note);
    }
    if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _pickAndInsertImage() async {
    try {
      final picker = ImagePicker();
      final imgFile = await picker.pickImage(source: ImageSource.gallery);
      if (imgFile == null) return;

      String imagePath = imgFile.path;
      if (!kIsWeb) {
        final appDir = await getApplicationDocumentsDirectory();
        final fileName = '${DateTime.now().millisecondsSinceEpoch}_${imgFile.path.split(RegExp(r"[\\/]")).last}';
        final localFile = await File(imgFile.path).copy('${appDir.path}/$fileName');
        imagePath = localFile.path;
      }

      if (mounted) {
        final croppedResult = await ImageCropDialog.show(context, imagePath);
        if (croppedResult != null) {
          imagePath = croppedResult;
        }
      }

      // Base64- oder Blob-URLs (v. a. in der WebApp) im MarkdownImageStore ablegen,
      // damit im Quelltext nur ein kurzer, sauberer Verweis (`eqimg://bild_...`) steht.
      if (imagePath.startsWith('data:image/')) {
        imagePath = await MarkdownImageStore.saveDataUrl(imagePath);
      } else if (imagePath.startsWith('blob:')) {
        final res = await http.get(Uri.parse(imagePath));
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          final dataUrl =
              'data:image/jpeg;base64,${base64Encode(res.bodyBytes)}';
          imagePath = await MarkdownImageStore.saveDataUrl(dataUrl);
        }
      }

      _insertText('![Bild]($imagePath)', '');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Einfügen des Bildes: $e')),
        );
      }
    }
  }

  Future<String?> _pickCroppedStoredImage() async {
    final picker = ImagePicker();
    final imgFile = await picker.pickImage(source: ImageSource.gallery);
    if (imgFile == null) return null;

    String imagePath = imgFile.path;
    if (!kIsWeb) {
      final appDir = await getApplicationDocumentsDirectory();
      final fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${imgFile.path.split(RegExp(r"[\\/]")).last}';
      final localFile = await File(
        imgFile.path,
      ).copy('${appDir.path}/$fileName');
      imagePath = localFile.path;
    }

    if (mounted) {
      final croppedResult = await ImageCropDialog.show(context, imagePath);
      if (croppedResult != null) {
        imagePath = croppedResult;
      }
    }

    if (imagePath.startsWith('data:image/')) {
      imagePath = await MarkdownImageStore.saveDataUrl(imagePath);
    } else if (imagePath.startsWith('blob:')) {
      final res = await http.get(Uri.parse(imagePath));
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        final dataUrl = 'data:image/jpeg;base64,${base64Encode(res.bodyBytes)}';
        imagePath = await MarkdownImageStore.saveDataUrl(dataUrl);
      }
    }
    return imagePath;
  }

  List<String> _getDocumentParagraphs() {
    final text = _textController.text.trim();
    if (text.isEmpty) return const [];
    return text.split(RegExp(r'\n{2,}'));
  }

  int _getCursorParagraphIndex() {
    final text = _textController.text;
    if (text.trim().isEmpty) return 0;
    final sel = _textController.selection;
    final offset = sel.isValid ? sel.baseOffset.clamp(0, text.length) : text.length;
    final beforeCursor = text.substring(0, offset).trimLeft();
    if (beforeCursor.isEmpty) return 0;
    return RegExp(r'\n{2,}').allMatches(beforeCursor).length;
  }

  Future<void> _pickAndStartFloatingFrame() async {
    try {
      final imagePath = await _pickCroppedStoredImage();
      if (imagePath == null) return;
      if (mounted) {
        setState(() {
          _floatingImageSource = imagePath;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Laden des Bildrahmens: $e')),
        );
      }
    }
  }

  void _fixFloatingFrame({
    required ImageFloatAlign align,
    required double width,
    required int paragraphIndex,
    required String caption,
    String? secondImageSource,
    String? secondCaption,
  }) {
    final source = _floatingImageSource;
    if (source == null) return;

    final String directive;
    if (secondImageSource != null && secondImageSource.isNotEmpty) {
      directive = FloatingImageSpec.buildTwoColumnGallery(
        source1: source,
        caption1: caption,
        source2: secondImageSource,
        caption2: secondCaption ?? '',
      );
    } else {
      directive = FloatingImageSpec(
        alt: caption.isEmpty ? 'Bild' : caption,
        source: source,
        align: align,
        width: width,
      ).toMarkdown();
    }

    final current = _textController.text;
    String updated;
    if (current.trim().isEmpty) {
      updated = '$directive\n\n';
    } else {
      final paragraphs = current.trim().split(RegExp(r'\n{2,}'));
      if (paragraphIndex >= paragraphs.length) {
        paragraphs.add(directive);
      } else {
        final safeIdx = paragraphIndex.clamp(0, paragraphs.length - 1);
        if (secondImageSource != null && secondImageSource.isNotEmpty) {
          paragraphs.insert(safeIdx, directive);
        } else {
          paragraphs[safeIdx] = '$directive\n${paragraphs[safeIdx]}';
        }
      }
      updated = paragraphs.join('\n\n');
    }

    setState(() {
      _floatingImageSource = null;
      if (_currentMode == ViewMode.editor) {
        _currentMode = ViewMode.split;
      }
    });
    _textController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    _scheduleAutoSave();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            secondImageSource != null
                ? '2-Bilder-Galerie am gewählten Absatz eingefügt!'
                : 'Bildrahmen an Absatz ${paragraphIndex + 1} fixiert!',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Color(widget.note.backgroundColor).computeLuminance() < 0.5;
    final textColor = isDark ? Colors.white : Colors.black;

    return PopScope(
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) await _saveNote();
      },
      child: Scaffold(
        backgroundColor: Color(widget.note.backgroundColor),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: IconThemeData(color: textColor),
          actions: [
            IconButton(
              key: const Key('markdown_search_button'),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              tooltip: 'Im Dokument suchen',
              icon: Icon(
                Icons.search,
                color: _showSearchBar ? Colors.amber : textColor,
              ),
              onPressed: _toggleSearchBar,
            ),
            if (MediaQuery.of(context).size.width >= 520) ...[
              IconButton(
                key: const Key('markdown_toc_button'),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(34, 36),
                ),
                tooltip: 'Inhaltsverzeichnis (Kapitel)',
                icon: Icon(Icons.toc, color: textColor),
                onPressed: _showChapterTocSheet,
              ),
              IconButton(
                key: const Key('markdown_book_mode_button'),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(34, 36),
                ),
                tooltip: 'Vorlese- & Buchmodus (Vollbild)',
                icon: Icon(Icons.auto_stories_outlined, color: textColor),
                onPressed: _openStoryBookMode,
              ),
            ],
            IconButton(
              key: const Key('markdown_tts_button'),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              tooltip: 'Vorlese-Assistent',
              icon: Icon(
                _isSpeaking
                    ? Icons.volume_up
                    : Icons.record_voice_over_outlined,
                color: (_showTtsBar || _isSpeaking) ? Colors.amber : textColor,
              ),
              onPressed: () {
                setState(() => _showTtsBar = !_showTtsBar);
                if (_showTtsBar) {
                  _loadAvailableTtsVoices();
                } else if (_isSpeaking) {
                  TtsService.stop();
                  setState(() => _isSpeaking = false);
                }
              },
            ),
            IconButton(
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              tooltip: 'Erinnerung',
              icon: Icon(
                _reminderAt != null ? Icons.alarm_on : Icons.alarm_add,
                color: _reminderAt != null ? Colors.amber : textColor,
              ),
              onPressed: _pickReminder,
            ),
            IconButton(
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              tooltip: 'Hintergrund & Farbe',
              icon: Icon(Icons.palette_outlined, color: textColor),
              onPressed: _showColorPicker,
            ),
            IconButton(
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              tooltip: 'Ansicht wechseln (Split/Editor/Vorschau)',
              icon: Icon(
                _currentMode == ViewMode.split
                    ? Icons.vertical_split
                    : _currentMode == ViewMode.editor
                    ? Icons.edit
                    : Icons.visibility,
                color: textColor,
              ),
              onPressed: () => setState(() {
                if (_currentMode == ViewMode.split) {
                  _currentMode = ViewMode.editor;
                } else if (_currentMode == ViewMode.editor) {
                  _currentMode = ViewMode.preview;
                } else {
                  _currentMode = ViewMode.split;
                }
              }),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              child: VerticalDivider(
                color: textColor.withValues(alpha: 0.3),
                thickness: 1,
                width: 6,
              ),
            ),
            IconButton(
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              tooltip: 'Bild einfügen',
              onPressed: _pickAndInsertImage,
            ),
            IconButton(
              key: const Key('floating_frame_appbar_button'),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              icon: Icon(
                Icons.picture_in_picture_alt_outlined,
                color: _floatingImageSource != null ? Colors.amber : textColor,
              ),
              tooltip: 'Fliegender Bildrahmen (Textumfluss)',
              onPressed: _pickAndStartFloatingFrame,
            ),
            IconButton(
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                minimumSize: const Size(34, 36),
              ),
              icon: const Icon(Icons.delete_outline),
              tooltip: 'In den Papierkorb',
              onPressed: _moveToTrash,
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: textColor),
              tooltip: 'Weitere Optionen',
              onSelected: (value) {
                switch (value) {
                  case 'export_html':
                    _exportHtml();
                    break;
                  case 'export_pdf':
                    _exportPdf();
                    break;
                  case 'export_json':
                    _exportJson();
                    break;
                  case 'print_source':
                    _printSource();
                    break;
                  case 'print_preview':
                    _printPreview();
                    break;
                  case 'insert_image':
                    _pickAndInsertImage();
                    break;
                  case 'toggle_lint':
                    setState(() => _showLintPanel = !_showLintPanel);
                    break;
                  case 'find_replace':
                    _openFindReplaceDialog();
                    break;
                  case 'share_qr':
                    _openQrDialog();
                    break;
                  case 'book_mode':
                    _openStoryBookMode();
                    break;
                  case 'show_toc':
                    _showChapterTocSheet();
                    break;
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'book_mode',
                  child: Row(
                    children: [
                      Icon(Icons.auto_stories_outlined, size: 20),
                      SizedBox(width: 8),
                      Text('Vorlese- & Buchmodus'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'show_toc',
                  child: Row(
                    children: [
                      Icon(Icons.toc, size: 20),
                      SizedBox(width: 8),
                      Text('Inhaltsverzeichnis (Kapitel)'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'find_replace',
                  child: Row(
                    children: [
                      Icon(Icons.find_replace, size: 20),
                      SizedBox(width: 8),
                      Text('Suchen & Ersetzen'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'share_qr',
                  child: Row(
                    children: [
                      Icon(Icons.qr_code_2, size: 20),
                      SizedBox(width: 8),
                      Text('Per QR-Code übertragen'),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'toggle_lint',
                  child: Row(
                    children: [
                      Icon(
                        Icons.fact_check_outlined,
                        size: 20,
                        color: _lintIssues.isEmpty ? Colors.green : Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _showLintPanel
                            ? 'Markdown-Prüfung ausblenden'
                            : 'Markdown prüfen (${_lintIssues.length})',
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'export_html',
                  child: Text('Export als HTML'),
                ),
                const PopupMenuItem<String>(
                  value: 'export_pdf',
                  child: Text('Export als PDF'),
                ),
                const PopupMenuItem<String>(
                  value: 'export_json',
                  child: Text('Export als JSON'),
                ),
                const PopupMenuItem<String>(
                  value: 'print_source',
                  child: Text('Quellcode drucken'),
                ),
                const PopupMenuItem<String>(
                  value: 'print_preview',
                  child: Text('Formatiert (Vorschau) drucken'),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'insert_image',
                  child: Row(
                    children: [
                      Icon(Icons.image_outlined, size: 20),
                      SizedBox(width: 8),
                      Text('Bild einfügen'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            if (_showSearchBar)
              Container(
                key: const Key('markdown_search_bar'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black38
                      : Colors.black.withValues(alpha: 0.06),
                  border: Border(
                    bottom: BorderSide(
                      color: textColor.withValues(alpha: 0.14),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search,
                      size: 18,
                      color: textColor.withValues(alpha: 0.7),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('markdown_search_field'),
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        style: TextStyle(color: textColor, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Im Dokument suchen...',
                          hintStyle: TextStyle(
                            color: textColor.withValues(alpha: 0.55),
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (q) => _updateSearchMatches(q),
                        onSubmitted: (_) => _jumpSearchMatch(1),
                      ),
                    ),
                    if (_searchController.text.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          key: const Key('markdown_search_count'),
                          _searchMatches.isEmpty
                              ? '0 Treffer'
                              : '${_activeSearchMatchIndex + 1} / ${_searchMatches.length}',
                          style: TextStyle(
                            color: textColor.withValues(alpha: 0.75),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    IconButton(
                      key: const Key('markdown_search_prev'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Vorheriger Treffer',
                      icon: Icon(
                        Icons.keyboard_arrow_up,
                        color: _searchMatches.isEmpty
                            ? textColor.withValues(alpha: 0.3)
                            : textColor,
                      ),
                      onPressed: _searchMatches.isEmpty
                          ? null
                          : () => _jumpSearchMatch(-1),
                    ),
                    IconButton(
                      key: const Key('markdown_search_next'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Nächster Treffer',
                      icon: Icon(
                        Icons.keyboard_arrow_down,
                        color: _searchMatches.isEmpty
                            ? textColor.withValues(alpha: 0.3)
                            : textColor,
                      ),
                      onPressed: _searchMatches.isEmpty
                          ? null
                          : () => _jumpSearchMatch(1),
                    ),
                    IconButton(
                      key: const Key('markdown_find_replace_button'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Suchen & Ersetzen',
                      icon: Icon(Icons.find_replace, size: 18, color: textColor),
                      onPressed: _openFindReplaceDialog,
                    ),
                    IconButton(
                      key: const Key('markdown_search_close'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Suche schließen',
                      icon: Icon(Icons.close, size: 18, color: textColor),
                      onPressed: _toggleSearchBar,
                    ),
                  ],
                ),
              ),
            if (_showTtsBar)
              Container(
                key: const Key('markdown_tts_bar'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black38
                      : Colors.black.withValues(alpha: 0.05),
                  border: Border(
                    bottom: BorderSide(
                      color: textColor.withValues(alpha: 0.14),
                    ),
                  ),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      key: const Key('tts_play_stop_button'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      onPressed: _toggleTtsSpeaking,
                      icon: Icon(
                        _isSpeaking ? Icons.stop_rounded : Icons.play_arrow,
                        size: 18,
                      ),
                      label: Text(_isSpeaking ? 'Stopp' : 'Vorlesen'),
                    ),
                    for (final preset in TtsStoryPreset.values)
                      Tooltip(
                        message: preset.subtitle,
                        child: ChoiceChip(
                          key: Key('tts_preset_${preset.name}'),
                          label: Text(
                            preset.label,
                            style: const TextStyle(fontSize: 12),
                          ),
                          visualDensity: VisualDensity.compact,
                          selected: _ttsPreset == preset,
                          onSelected: (_) {
                            setState(() {
                              _ttsPreset = preset;
                              _ttsRate = preset.defaultRate;
                            });
                            TtsService.savePreferences(
                              preset: preset,
                              voiceName: _ttsVoiceName,
                            );
                            if (_isSpeaking) {
                              _toggleTtsSpeaking().then((_) {
                                if (mounted) _toggleTtsSpeaking();
                              });
                            }
                          },
                        ),
                      ),
                    for (final speed in const [0.8, 1.0, 1.25])
                      ChoiceChip(
                        key: Key('tts_speed_$speed'),
                        label: Text(
                          '${speed}x',
                          style: const TextStyle(fontSize: 12),
                        ),
                        visualDensity: VisualDensity.compact,
                        selected: (_ttsRate - speed).abs() < 0.01,
                        onSelected: (_) {
                          setState(() => _ttsRate = speed);
                          if (_isSpeaking) {
                            _toggleTtsSpeaking().then((_) {
                              if (mounted) _toggleTtsSpeaking();
                            });
                          }
                        },
                      ),
                    if (_availableTtsVoices.isNotEmpty)
                      DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          key: const Key('tts_voice_dropdown'),
                          isDense: true,
                          value: _ttsVoiceName,
                          style: TextStyle(fontSize: 12, color: textColor),
                          dropdownColor: isDark
                              ? const Color(0xFF2B2B2B)
                              : Colors.white,
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Stimme: Automatisch (de-CH)'),
                            ),
                            for (final v in _availableTtsVoices)
                              DropdownMenuItem<String?>(
                                value: v.name,
                                child: Text(
                                  '${v.name} (${v.lang})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (val) {
                            setState(() => _ttsVoiceName = val);
                            TtsService.savePreferences(
                              preset: _ttsPreset,
                              voiceName: val,
                            );
                            if (_isSpeaking) {
                              _toggleTtsSpeaking().then((_) {
                                if (mounted) _toggleTtsSpeaking();
                              });
                            }
                          },
                        ),
                      ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Vorlese-Leiste schließen',
                      icon: Icon(Icons.close, size: 18, color: textColor),
                      onPressed: () {
                        TtsService.stop();
                        setState(() {
                          _isSpeaking = false;
                          _showTtsBar = false;
                        });
                      },
                    ),
                  ],
                ),
              ),
            // Titel-Eingabefeld + rechts daneben (auf breiten Bildschirmen) Ersteller & Datum
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 420;
                final titleInput = TextField(
                  key: const Key('markdown_title_field'),
                  controller: _titleController,
                  focusNode: _titleFocusNode,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _editorFocusNode.requestFocus(),
                  onChanged: (_) => _scheduleAutoSave(),
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Titel eingeben...',
                    hintStyle: TextStyle(
                      color: textColor.withValues(alpha: 0.55),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 6.0,
                      ),
                      child: isWide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: titleInput),
                                const SizedBox(width: 12),
                                _buildTitleMetaChips(textColor),
                              ],
                            )
                          : titleInput,
                    ),
                    // Direkte Zuweisungs-Leiste für Geschichten (Zoe / Jil) + auf schmalen Handys auch Ersteller & Datum
                    Container(
                      key: const Key('markdown_story_assignment_bar'),
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Icon(
                              Icons.auto_stories_outlined,
                              size: 15,
                              color: textColor.withValues(alpha: 0.65),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              key: const Key('md_assign_story_chip'),
                              label: const Text(
                                'Geschichte',
                                style: TextStyle(fontSize: 12),
                              ),
                              visualDensity: VisualDensity.compact,
                              selected: _tags.contains('Geschichten'),
                              onSelected: (_) => _toggleStoryTag('Geschichten'),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              key: const Key('md_assign_zoe_chip'),
                              label: const Text(
                                'Zoe',
                                style: TextStyle(fontSize: 12),
                              ),
                              visualDensity: VisualDensity.compact,
                              selected: _tags.contains('Zoe'),
                              onSelected: (_) => _toggleStoryTag('Zoe'),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              key: const Key('md_assign_jil_chip'),
                              label: const Text(
                                'Jil',
                                style: TextStyle(fontSize: 12),
                              ),
                              visualDensity: VisualDensity.compact,
                              selected: _tags.contains('Jil'),
                              onSelected: (_) => _toggleStoryTag('Jil'),
                            ),
                            if (!isWide) ...[
                              const SizedBox(width: 10),
                              _buildTitleMetaChips(textColor),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            Divider(
              height: 1,
              color: textColor.withValues(alpha: 0.12),
            ),
            // Eine erweiterte Markdown-Toolbar
            if (_currentMode != ViewMode.preview)
              Container(
                color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.05),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 8, right: 4),
                        child: _buildLintToggleChip(),
                      ),
                      IconButton(
                        tooltip: 'Fett',
                        icon: Icon(Icons.format_bold, color: textColor),
                        onPressed: () => _insertText('**', '**'),
                      ),
                      IconButton(
                        tooltip: 'Kursiv',
                        icon: Icon(Icons.format_italic, color: textColor),
                        onPressed: () => _insertText('*', '*'),
                      ),
                      IconButton(
                        tooltip: 'Durchgestrichen',
                        icon: Icon(Icons.format_strikethrough, color: textColor),
                        onPressed: () => _insertText('~~', '~~'),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Überschrift 1',
                        icon: Text('H1', style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 16)),
                        onPressed: () => _insertText('# ', ''),
                      ),
                      IconButton(
                        tooltip: 'Überschrift 2',
                        icon: Text('H2', style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 16)),
                        onPressed: () => _insertText('## ', ''),
                      ),
                      IconButton(
                        tooltip: 'Überschrift 3',
                        icon: Text('H3', style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 16)),
                        onPressed: () => _insertText('### ', ''),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Aufzählungsliste',
                        icon: Icon(Icons.format_list_bulleted, color: textColor),
                        onPressed: () => _insertText('- ', ''),
                      ),
                      IconButton(
                        tooltip: 'Nummerierte Liste',
                        icon: Icon(Icons.format_list_numbered, color: textColor),
                        onPressed: () => _insertText('1. ', ''),
                      ),
                      IconButton(
                        tooltip: 'Zitatblock',
                        icon: Icon(Icons.format_quote, color: textColor),
                        onPressed: () => _insertText('> ', ''),
                      ),
                      IconButton(
                        tooltip: 'Inline-Code',
                        icon: Icon(Icons.code, color: textColor),
                        onPressed: () => _insertText('`', '`'),
                      ),
                      IconButton(
                        tooltip: 'Code-Block',
                        icon: Icon(Icons.terminal, color: textColor),
                        onPressed: () => _insertText('```\n', '\n```'),
                      ),
                      IconButton(
                        tooltip: 'Link einfügen',
                        icon: Icon(Icons.link, color: textColor),
                        onPressed: () => _insertText('[', '](url)'),
                      ),
                      IconButton(
                        tooltip: 'Tabelle einfügen',
                        icon: Icon(Icons.table_chart, color: textColor),
                        onPressed: _showTableEditorDialog,
                      ),
                      IconButton(
                        tooltip: 'Trennlinie',
                        icon: Icon(Icons.horizontal_rule, color: textColor),
                        onPressed: () => _insertText('\n---\n', ''),
                      ),
                      IconButton(
                        key: const Key('markdown_pagebreak_button'),
                        tooltip: 'Seitenumbruch einfügen',
                        icon: Icon(
                          Icons.insert_page_break_outlined,
                          color: textColor,
                        ),
                        onPressed: () =>
                            _insertText('\n<!-- pagebreak -->\n', ''),
                      ),
                      IconButton(
                        tooltip: 'Bild einfügen',
                        icon: Icon(Icons.add_photo_alternate_outlined, color: textColor),
                        onPressed: _pickAndInsertImage,
                      ),
                      IconButton(
                        tooltip: 'Fliegender Bildrahmen (Textumfluss)',
                        icon: Icon(
                          Icons.picture_in_picture_alt_outlined,
                          color: _floatingImageSource != null
                              ? Colors.amber
                              : textColor,
                        ),
                        onPressed: _pickAndStartFloatingFrame,
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: CustomPaint(
                painter: BackgroundPatternPainter(
                  isLines: widget.note.backgroundPattern == 'lines' || (widget.note.backgroundPattern == null && widget.note.tags.contains('Linien (Schule)')),
                  isGrid: widget.note.backgroundPattern == 'grid' || (widget.note.backgroundPattern == null && widget.note.tags.contains('Karos (Mathe)')),
                  isDots: widget.note.backgroundPattern == 'dots' || (widget.note.backgroundPattern == null && widget.note.tags.contains('Punkte')),
                  isMusic: widget.note.backgroundPattern == 'music' || (widget.note.backgroundPattern == null && widget.note.tags.contains('Notenlinien')),
                  isCornell: widget.note.backgroundPattern == 'cornell' || (widget.note.backgroundPattern == null && widget.note.tags.contains('Cornell-Methode')),
                  backgroundColor: Color(widget.note.backgroundColor),
                  customOpacity: widget.note.backgroundOpacity,
                  isCard: false,
                ),
                child: Stack(
                  children: [
                    Row(
                      children: [
                        if (_currentMode != ViewMode.preview)
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              focusNode: _editorFocusNode,
                              maxLines: null,
                              expands: true,
                              style: TextStyle(
                                color: textColor,
                                fontSize: 16 * widget.note.fontSizeMultiplier,
                              ),
                              decoration: const InputDecoration(
                                contentPadding: EdgeInsets.all(16),
                                border: InputBorder.none,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        if (_currentMode == ViewMode.split)
                          VerticalDivider(
                            width: 1,
                            color: textColor.withValues(alpha: 0.2),
                          ),
                        if (_currentMode != ViewMode.editor)
                          Expanded(
                            child: WrappingMarkdownPreview(
                              data: _textController.text,
                              imageBuilder: _buildMarkdownImage,
                              textColor: textColor,
                              fontSize: 15 * widget.note.fontSizeMultiplier,
                              styleSheet:
                              MarkdownStyleSheet.fromTheme(
                                Theme.of(context),
                              ).copyWith(
                                p: TextStyle(
                                  color: textColor,
                                  fontSize: 15 * widget.note.fontSizeMultiplier,
                                  height: 1.5,
                                ),
                                h1: TextStyle(
                                  color: textColor,
                                  fontSize: 26 * widget.note.fontSizeMultiplier,
                                  fontWeight: FontWeight.bold,
                                  height: 1.3,
                                ),
                                h2: TextStyle(
                                  color: textColor,
                                  fontSize: 21 * widget.note.fontSizeMultiplier,
                                  fontWeight: FontWeight.bold,
                                  height: 1.35,
                                ),
                                h3: TextStyle(
                                  color: textColor,
                                  fontSize: 18 * widget.note.fontSizeMultiplier,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                                strong: TextStyle(
                                  color: textColor,
                                  fontWeight: FontWeight.bold,
                                ),
                                em: TextStyle(
                                  color: textColor,
                                  fontStyle: FontStyle.italic,
                                ),
                                listBullet: TextStyle(
                                  color: textColor,
                                  fontSize: 15 * widget.note.fontSizeMultiplier,
                                ),
                                code: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13.5 * widget.note.fontSizeMultiplier,
                                  color: isDark
                                      ? Colors.amber.shade200
                                      : Colors.deepOrange.shade800,
                                  backgroundColor: isDark
                                      ? Colors.white.withValues(alpha: 0.1)
                                      : Colors.black.withValues(alpha: 0.06),
                                ),
                                codeblockPadding: const EdgeInsets.all(12),
                                codeblockDecoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.black.withValues(alpha: 0.35)
                                      : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: textColor.withValues(alpha: 0.15),
                                  ),
                                ),
                                blockquotePadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                blockquoteDecoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.08),
                                  border: Border(
                                    left: BorderSide(
                                      color: Theme.of(context).colorScheme.primary,
                                      width: 4,
                                    ),
                                  ),
                                  borderRadius: const BorderRadius.only(
                                    topRight: Radius.circular(6),
                                    bottomRight: Radius.circular(6),
                                  ),
                                ),
                                tableBorder: TableBorder.all(
                                  color: textColor.withValues(alpha: 0.25),
                                  width: 1,
                                ),
                                tableHead: TextStyle(
                                  color: textColor,
                                  fontWeight: FontWeight.bold,
                                ),
                                tableBody: TextStyle(color: textColor),
                                tableCellsPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                horizontalRuleDecoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(
                                      width: 1,
                                      color: textColor.withValues(alpha: 0.25),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_floatingImageSource != null)
                      FloatingImageOverlay(
                        imageSource: _floatingImageSource!,
                        paragraphs: _getDocumentParagraphs(),
                        initialParagraphIndex: _getCursorParagraphIndex(),
                        onPickSecondImage: _pickCroppedStoredImage,
                        onCancel: () =>
                            setState(() => _floatingImageSource = null),
                        onFix: _fixFloatingFrame,
                      ),
                  ],
                ),
              ),
            ),
            if (_showLintPanel)
              MarkdownLintPanel(
                issues: _lintIssues,
                selectedIssue: _selectedLintIssue,
                onSelectIssue: _selectLintIssue,
                onAcceptFix: _acceptLintFix,
                onAcceptAllFixes: _acceptAllLintFixes,
                onClose: () => setState(() {
                  _showLintPanel = false;
                  _selectedLintIssue = null;
                  _textController.selectedIssue = null;
                }),
              ),
            _buildMarkdownStatusBar(textColor),
          ],
        ),
      ),
    );
  }

  Widget _buildLintToggleChip() {
    final hasError = _lintIssues.any(
      (i) => i.severity == MarkdownIssueSeverity.error,
    );
    final hasWarning = _lintIssues.any(
      (i) => i.severity == MarkdownIssueSeverity.warning,
    );
    final Color chipColor;
    final IconData chipIcon;
    if (_lintIssues.isEmpty) {
      chipColor = Colors.green.shade600;
      chipIcon = Icons.check_circle_outline;
    } else if (hasError) {
      chipColor = Colors.red.shade600;
      chipIcon = Icons.error_outline;
    } else if (hasWarning) {
      chipColor = Colors.orange.shade700;
      chipIcon = Icons.warning_amber_rounded;
    } else {
      chipColor = Colors.blue.shade600;
      chipIcon = Icons.info_outline;
    }

    return Tooltip(
      message: _lintIssues.isEmpty
          ? 'Markdown-Prüfung: Keine Fehler'
          : 'Markdown-Prüfung: ${_lintIssues.length} Meldung(en) anzeigen',
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _showLintPanel = !_showLintPanel),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _showLintPanel
                ? chipColor
                : chipColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: chipColor.withValues(alpha: 0.6),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                chipIcon,
                size: 16,
                color: _showLintPanel ? Colors.white : chipColor,
              ),
              const SizedBox(width: 4),
              Text(
                _lintIssues.isEmpty ? 'OK' : '${_lintIssues.length}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: _showLintPanel ? Colors.white : chipColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMarkdownImage(Uri uri, String? title, String? alt) {
    final source = uri.toString();

    Widget buildError() => Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.broken_image_outlined, size: 18, color: Colors.grey),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              alt?.isNotEmpty == true
                  ? alt!
                  : 'Bild konnte nicht geladen werden',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
        ],
      ),
    );

    Widget imageWidget;
    if (source.startsWith(MarkdownImageStore.schemePrefix) ||
        source.startsWith('data:image/')) {
      final bytes = MarkdownImageStore.resolveBytesSync(source);
      if (bytes == null) return buildError();
      imageWidget = Image.memory(
        bytes,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => buildError(),
      );
    } else if (source.startsWith('http://') ||
        source.startsWith('https://') ||
        source.startsWith('blob:')) {
      imageWidget = Image.network(
        source,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => buildError(),
      );
    } else if (!kIsWeb) {
      final path = uri.scheme == 'file' ? uri.toFilePath() : source;
      imageWidget = Image.file(
        File(path),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => buildError(),
      );
    } else {
      return buildError();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: imageWidget,
      ),
    );
  }

  void _insertText(String prefix, String suffix) {
    final text = _textController.text;
    final selection = _textController.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;

    final newText = text.replaceRange(
      start,
      end,
      '$prefix${text.substring(start, end)}$suffix',
    );

    _textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: start + prefix.length,
      ),
    );
    setState(() {});
  }

  Future<void> _showTableEditorDialog() async {
    int cols = 3;
    int rows = 3;
    List<List<TextEditingController>> controllers = List.generate(
      rows,
      (r) => List.generate(cols, (c) => TextEditingController()),
    );

    void adjustControllers(int newRows, int newCols) {
      if (controllers.length < newRows) {
        for (int r = controllers.length; r < newRows; r++) {
          controllers.add(List.generate(newCols, (c) => TextEditingController()));
        }
      } else if (controllers.length > newRows) {
        for (int r = newRows; r < controllers.length; r++) {
          for (final c in controllers[r]) {
            c.dispose();
          }
        }
        controllers.removeRange(newRows, controllers.length);
      }

      for (int r = 0; r < controllers.length; r++) {
        if (controllers[r].length < newCols) {
          for (int c = controllers[r].length; c < newCols; c++) {
            controllers[r].add(TextEditingController());
          }
        } else if (controllers[r].length > newCols) {
          for (int c = newCols; c < controllers[r].length; c++) {
            controllers[r][c].dispose();
          }
          controllers[r].removeRange(newCols, controllers[r].length);
        }
      }
      
      rows = newRows;
      cols = newCols;
    }

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.table_chart, color: Colors.amber),
                  SizedBox(width: 8),
                  Text('Tabelle erstellen'),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Spalten:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove_circle_outline, size: 20),
                                  onPressed: cols > 1
                                      ? () => setDialogState(() => adjustControllers(rows, cols - 1))
                                      : null,
                                ),
                                Text('$cols', style: const TextStyle(fontWeight: FontWeight.bold)),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add_circle_outline, size: 20),
                                  onPressed: cols < 6
                                      ? () => setDialogState(() => adjustControllers(rows, cols + 1))
                                      : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Zeilen:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove_circle_outline, size: 20),
                                  onPressed: rows > 1
                                      ? () => setDialogState(() => adjustControllers(rows - 1, cols))
                                      : null,
                                ),
                                Text('$rows', style: const TextStyle(fontWeight: FontWeight.bold)),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add_circle_outline, size: 20),
                                  onPressed: rows < 10
                                      ? () => setDialogState(() => adjustControllers(rows + 1, cols))
                                      : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    const Text(
                      'Tabellen-Inhalt eingeben:',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(maxHeight: 220),
                        child: Scrollbar(
                          thumbVisibility: true,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.vertical,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: List.generate(rows, (r) {
                                  return Row(
                                    children: List.generate(cols, (c) {
                                      final isHeader = r == 0;
                                      return Container(
                                        width: 100,
                                        margin: const EdgeInsets.all(4),
                                        child: TextField(
                                          controller: controllers[r][c],
                                          decoration: InputDecoration(
                                            hintText: isHeader ? 'Kopf ${c + 1}' : 'Zelle ${r}_${c + 1}',
                                            filled: isHeader,
                                            fillColor: isHeader ? Colors.amber.withValues(alpha: 0.08) : null,
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            focusedBorder: OutlineInputBorder(
                                              borderSide: const BorderSide(color: Colors.amber, width: 1.5),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.4)),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                          ),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: isHeader ? FontWeight.bold : FontWeight.normal,
                                          ),
                                        ),
                                      );
                                    }),
                                  );
                                }),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Abbrechen'),
                ),
                TextButton(
                  onPressed: () {
                    StringBuffer sb = StringBuffer();
                    sb.write('\n|');
                    for (int c = 0; c < cols; c++) {
                      final text = controllers[0][c].text.trim();
                      sb.write(' ${text.isEmpty ? 'Spalte ${c + 1}' : text} |');
                    }
                    sb.write('\n|');
                    for (int c = 0; c < cols; c++) {
                      sb.write(' --- |');
                    }
                    sb.write('\n');
                    for (int r = 1; r < rows; r++) {
                      sb.write('|');
                      for (int c = 0; c < cols; c++) {
                        final text = controllers[r][c].text.trim();
                        sb.write(' ${text.isEmpty ? '-' : text} |');
                      }
                      sb.write('\n');
                    }
                    sb.write('\n');
                    Navigator.pop(dialogContext, sb.toString());
                  },
                  child: const Text('Einfügen', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );

    for (final row in controllers) {
      for (final c in row) {
        c.dispose();
      }
    }

    if (result != null) {
      final text = _textController.text;
      final selection = _textController.selection;
      if (!selection.isValid) return;

      final newText = text.replaceRange(
        selection.start,
        selection.end,
        result,
      );

      _textController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(
          offset: selection.start + result.length,
        ),
      );
      setState(() {});
    }
  }

  Widget _buildMarkdownStatusBar(Color textColor) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _textController,
      builder: (context, value, _) {
        final rawText = value.text;
        final cleanSpeech = TtsService.stripMarkdownForSpeech(rawText);
        final words = cleanSpeech.isEmpty
            ? 0
            : cleanSpeech.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        final chars = rawText.trim().length;
        final pageCount =
            PdfExportHelper.pageBreakLineRegex.allMatches(rawText).length + 1;

        String readingTimeLabel;
        if (words == 0) {
          readingTimeLabel = '0 Min. Vorlesezeit';
        } else if (words < 145) {
          readingTimeLabel = '< 1 Min. Vorlesezeit';
        } else {
          final minutes = (words / 145).ceil();
          readingTimeLabel = '~$minutes Min. Vorlesezeit';
        }

        return SafeArea(
          top: false,
          child: Container(
            key: const Key('markdown_stats_bar'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: textColor.withValues(alpha: 0.12)),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    key: const Key('markdown_stats_text'),
                    '$words ${words == 1 ? 'Wort' : 'Wörter'} · $chars Zeichen · $readingTimeLabel · $pageCount ${pageCount == 1 ? 'Seite' : 'Seiten'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: textColor.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder<String>(
                  valueListenable: _saveStatusNotifier,
                  builder: (context, statusText, _) {
                    if (statusText.isEmpty) return const SizedBox.shrink();
                    return Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11,
                        color: textColor.withValues(alpha: 0.65),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showColorPicker() {
    final List<int> colors = [
      0xFFFFFFFF, // Weiß
      0xFFFFEBEE, // Softes Rosa
      0xFFE8F5E9, // Softes Hellgrün
      0xFFE3F2FD, // Softes Hellblau
      0xFFFFFDE7, // Softes Pastellgelb
      0xFFF3E5F5, // Softes Lila
      0xFFFFF3E0, // Softes Orange
      0xFFECEFF1, // Softes Grau
      0xFF212121, // Dunkelgrau
      0xFF121212, // Fast Schwarz
      0xFF0D47A1, // Dunkelblau
      0xFF1B5E20, // Dunkelgrün
    ];

    const patterns = <Map<String, String?>>[
      {'label': 'Kein Muster', 'value': null},
      {'label': 'Linien', 'value': 'lines'},
      {'label': 'Karos', 'value': 'grid'},
      {'label': 'Punkte', 'value': 'dots'},
      {'label': 'Notenlinien', 'value': 'music'},
      {'label': 'Cornell', 'value': 'cornell'},
    ];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hintergrundfarbe',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: colors.map((colorVal) {
                    final selected = widget.note.backgroundColor == colorVal;
                    final darkColor = Color(colorVal).computeLuminance() < 0.5;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          widget.note.backgroundColor = colorVal;
                        });
                        setSheetState(() {});
                        _onContentChanged();
                      },
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Color(colorVal),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? Colors.amber
                                : Colors.grey.withValues(alpha: 0.4),
                            width: selected ? 3 : 1,
                          ),
                        ),
                        child: selected
                            ? Icon(
                                Icons.check,
                                size: 20,
                                color: darkColor ? Colors.white : Colors.black,
                              )
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Hintergrund-Muster',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: patterns.map((p) {
                    final selected = widget.note.backgroundPattern == p['value'];
                    return ChoiceChip(
                      label: Text(p['label']!),
                      selected: selected,
                      onSelected: (_) {
                        setState(() {
                          widget.note.backgroundPattern = p['value'];
                        });
                        setSheetState(() {});
                        _onContentChanged();
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickReminder() async {
    if (_reminderAt != null) {
      final action = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Erinnerung'),
          content: Text(
            'Aktuell gesetzt: ${_reminderAt!.day.toString().padLeft(2, '0')}.${_reminderAt!.month.toString().padLeft(2, '0')}.${_reminderAt!.year} ${_reminderAt!.hour.toString().padLeft(2, '0')}:${_reminderAt!.minute.toString().padLeft(2, '0')}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'remove'),
              child: const Text(
                'Entfernen',
                style: TextStyle(color: Colors.red),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'change'),
              child: const Text('Ändern'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Schließen'),
            ),
          ],
        ),
      );
      if (action == 'remove') {
        setState(() => _reminderAt = null);
        _onContentChanged();
        return;
      }
      if (action != 'change' || !mounted) return;
    }

    final date = await showDatePicker(
      context: context,
      initialDate: _reminderAt ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2030),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_reminderAt ?? DateTime.now()),
    );
    if (time == null || !mounted) return;
    setState(() {
      _reminderAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
    _onContentChanged();
  }

  Future<pw.ImageProvider?> _fetchPdfImage(String source) async {
    try {
      if (source.startsWith(MarkdownImageStore.schemePrefix) ||
          source.startsWith('data:image/')) {
        await MarkdownImageStore.initialize();
        final bytes = MarkdownImageStore.resolveBytesSync(source);
        if (bytes != null) {
          return pw.MemoryImage(bytes);
        }
      } else if (source.startsWith('http://') || source.startsWith('https://') || source.startsWith('blob:')) {
        final res = await http.get(Uri.parse(source));
        if (res.statusCode == 200) {
          return pw.MemoryImage(res.bodyBytes);
        }
      } else if (!kIsWeb) {
        final file = File(source);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          return pw.MemoryImage(bytes);
        }
      }
    } catch (e) {
      debugPrint('PDF Image Fetch Error: $e');
    }
    return null;
  }

  Future<Uint8List> _generateNativePdf(PdfPageFormat format) async {
    final fonts = await PdfExportHelper.loadFonts();
    final pdfDoc = pw.Document(theme: fonts.theme);
    final title = _titleController.text.trim().isEmpty
        ? 'Notiz'
        : _titleController.text.trim();

    final widgets = await PdfExportHelper.buildMarkdownWidgets(
      title: title,
      markdownText: _textController.text,
      hasUnicodeFont: fonts.hasUnicodeFont,
      hasSymbolsFont: fonts.hasSymbolsFont,
      monoFont: fonts.monoFont,
      fetchImage: _fetchPdfImage,
    );

    pdfDoc.addPage(
      pw.MultiPage(
        pageFormat: format,
        footer: (pw.Context context) => PdfExportHelper.buildPageFooter(
          context,
          title: title,
          author: _author,
          hasUnicodeFont: fonts.hasUnicodeFont,
          hasSymbolsFont: fonts.hasSymbolsFont,
        ),
        build: (pw.Context context) => widgets,
      ),
    );
    return pdfDoc.save();
  }

  Future<void> _exportPdf() async {
    final title = _titleController.text.trim().isEmpty
        ? 'Notiz'
        : _titleController.text.trim();
    final safeTitle = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    try {
      final pdfBytes = await _generateNativePdf(PdfPageFormat.a4);
      // Öffnet den System-Teilen-Dialog (Erlaubt Speichern als Datei oder direktes Teilen)
      await Printing.sharePdf(bytes: pdfBytes, filename: '$safeTitle.pdf');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fehler beim PDF-Export: $e')));
      }
    }
  }

  Future<void> _printPreview() async {
    final title = _titleController.text.trim().isEmpty
        ? 'Notiz'
        : _titleController.text.trim();
    try {
      // Öffnet den Druckdialog des Betriebssystems
      await Printing.layoutPdf(
        name: title,
        onLayout: (PdfPageFormat format) async => await _generateNativePdf(format),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fehler beim Drucken: $e')));
      }
    }
  }

  Future<void> _printSource() async {
    final title = _titleController.text.trim().isEmpty
        ? 'Notiz'
        : _titleController.text.trim();

    // Druckt ein unformatiertes Textdokument (Quellcode) mit Unicode-Font
    await Printing.layoutPdf(
      name: '$title (Quellcode)',
      onLayout: (PdfPageFormat format) async {
        final fonts = await PdfExportHelper.loadFonts();
        final doc = pw.Document(theme: fonts.theme);
        final cleanSource = PdfExportHelper.sanitizeText(
          _textController.text,
          hasUnicodeFont: fonts.hasUnicodeFont,
          hasSymbolsFont: fonts.hasSymbolsFont,
        );
        doc.addPage(
          pw.MultiPage(
            pageFormat: format,
            build: (pw.Context context) => [
              pw.Text(
                cleanSource,
                style: pw.TextStyle(
                  font: fonts.monoFont ?? pw.Font.courier(),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        );
        return doc.save();
      },
    );
  }

  Future<void> _exportHtml() async {
    await MarkdownImageStore.initialize();
    final expandedMarkdown = MarkdownImageStore.expandReferences(
      _textController.text,
    );
    final withHtmlFloats = FloatingImageSpec.replaceWithHtmlFloats(
      expandedMarkdown,
    );
    final withHtmlPageBreaks = withHtmlFloats.replaceAll(
      PdfExportHelper.pageBreakLineRegex,
      '<div style="page-break-after: always;"></div>',
    );
    final htmlContent = md.markdownToHtml(
      withHtmlPageBreaks,
      extensionSet: md.ExtensionSet.gitHubFlavored,
    );

    final title = _titleController.text.trim().isEmpty
        ? 'Notiz'
        : _titleController.text.trim();
    final escapedTitle = const HtmlEscape().convert(title);

    final styledHtml =
        '''
<!DOCTYPE html>
<html lang="de">
  <head>
    <meta charset="utf-8">
    <title>$escapedTitle</title>
    <style>
      body { font-family: sans-serif; padding: 20px; line-height: 1.5; }
      h1, h2, h3 { color: #333; }
      code { background-color: #f4f4f4; padding: 2px 4px; border-radius: 4px; }
      pre { background-color: #f4f4f4; padding: 10px; border-radius: 8px; overflow-x: auto; }
      blockquote { border-left: 4px solid #ccc; margin-left: 0; padding-left: 16px; color: #666; }
    </style>
  </head>
  <body>
    $htmlContent
  </body>
</html>
''';

    try {
      // Einen sicheren Dateinamen ohne ungültige Zeichen generieren
      final safeTitle = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      if (kIsWeb) {
        await Share.shareXFiles([
          XFile.fromData(utf8.encode(styledHtml), name: '$safeTitle.html', mimeType: 'text/html'),
        ], subject: 'HTML Export: $title');
        return;
      }
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/$safeTitle.html');
      await file.writeAsString(styledHtml);

      await Share.shareXFiles([
        XFile(file.path),
      ], subject: 'HTML Export: $title');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fehler beim HTML-Export: $e')));
      }
    }
  }
}

// --- SYNTAX HIGHLIGHTING & FEHLER-MARKIERUNG CONTROLLER ---
class _MarkdownSyntaxController extends TextEditingController {
  _MarkdownSyntaxController({super.text});

  List<MarkdownIssue> issues = const [];
  MarkdownIssue? selectedIssue;
  List<({int start, int end})> searchMatches = const [];
  int activeSearchMatchIndex = -1;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = style ?? const TextStyle();
    if (text.isEmpty) {
      return TextSpan(style: baseStyle, text: '');
    }

    // 1. Basis-Syntax-Spans berechnen
    final syntaxRanges = <({int start, int end, TextStyle style})>[];
    final pattern = RegExp(
      r'(^#+ .+$)|(\*\*.*?\*\*)|(\*.*?\*)|(~~.*?~~)|(`.*?`)|(\[.*?\]\(.*?\))|(^> .+$)|(<!--\s*pagebreak\s*-->|\\pagebreak)',
      multiLine: true,
    );

    for (final match in pattern.allMatches(text)) {
      TextStyle matchStyle = baseStyle;
      if (match[1] != null) {
        matchStyle = matchStyle.copyWith(
          color: Colors.blueAccent,
          fontWeight: FontWeight.bold,
        );
      } else if (match[2] != null) {
        matchStyle = matchStyle.copyWith(
          fontWeight: FontWeight.bold,
          color: Colors.orangeAccent,
        );
      } else if (match[3] != null) {
        matchStyle = matchStyle.copyWith(
          fontStyle: FontStyle.italic,
          color: Colors.greenAccent,
        );
      } else if (match[4] != null) {
        matchStyle = matchStyle.copyWith(
          decoration: TextDecoration.lineThrough,
          color: Colors.grey,
        );
      } else if (match[5] != null) {
        matchStyle = matchStyle.copyWith(
          fontFamily: 'monospace',
          color: Colors.redAccent,
          backgroundColor: Colors.grey.withValues(alpha: 0.2),
        );
      } else if (match[6] != null) {
        matchStyle = matchStyle.copyWith(
          color: Colors.lightBlue,
          decoration: TextDecoration.underline,
        );
      } else if (match[7] != null) {
        matchStyle = matchStyle.copyWith(
          color: Colors.teal,
          fontStyle: FontStyle.italic,
        );
      } else if (match[8] != null) {
        matchStyle = matchStyle.copyWith(
          color: Colors.deepPurpleAccent,
          fontWeight: FontWeight.bold,
          backgroundColor: Colors.deepPurpleAccent.withValues(alpha: 0.12),
        );
      }
      syntaxRanges.add((start: match.start, end: match.end, style: matchStyle));
    }

    // 2. Alle Grenzen (Syntax + erkannte Markdown-Fehler) sammeln
    final boundaries = <int>{0, text.length};
    for (final r in syntaxRanges) {
      boundaries.add(r.start.clamp(0, text.length));
      boundaries.add(r.end.clamp(0, text.length));
    }
    for (final issue in issues) {
      if (issue.startOffset < issue.endOffset) {
        boundaries.add(issue.startOffset.clamp(0, text.length));
        boundaries.add(issue.endOffset.clamp(0, text.length));
      }
    }
    for (final m in searchMatches) {
      if (m.start < m.end) {
        boundaries.add(m.start.clamp(0, text.length));
        boundaries.add(m.end.clamp(0, text.length));
      }
    }

    final sortedBounds = boundaries.toList()..sort();
    final children = <TextSpan>[];

    for (var i = 0; i < sortedBounds.length - 1; i++) {
      final segStart = sortedBounds[i];
      final segEnd = sortedBounds[i + 1];
      if (segStart >= segEnd) continue;

      TextStyle segStyle = baseStyle;
      for (final r in syntaxRanges) {
        if (r.start <= segStart && r.end >= segEnd) {
          segStyle = r.style;
          break;
        }
      }

      // Stärkstes Issue für diesen Bereich bestimmen (error > warning > info)
      MarkdownIssue? activeIssue;
      bool isSelected = false;
      for (final issue in issues) {
        if (issue.startOffset <= segStart && issue.endOffset >= segEnd) {
          if (selectedIssue != null &&
              issue.ruleId == selectedIssue!.ruleId &&
              issue.lineNumber == selectedIssue!.lineNumber &&
              issue.startOffset == selectedIssue!.startOffset) {
            isSelected = true;
          }
          if (activeIssue == null ||
              issue.severity.index < activeIssue.severity.index) {
            activeIssue = issue;
          }
        }
      }

      if (activeIssue != null) {
        final sevColor = MarkdownLintPanel.severityColor(activeIssue.severity);
        segStyle = segStyle.copyWith(
          backgroundColor: sevColor.withValues(alpha: isSelected ? 0.30 : 0.15),
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.wavy,
          decorationColor: sevColor,
          decorationThickness: isSelected ? 2.4 : 1.8,
        );
      }

      // Suchtreffer hervorheben (aktiver Treffer kräftig orange, übrige gelb)
      for (var mIdx = 0; mIdx < searchMatches.length; mIdx++) {
        final m = searchMatches[mIdx];
        if (m.start <= segStart && m.end >= segEnd) {
          final isActiveMatch = mIdx == activeSearchMatchIndex;
          segStyle = segStyle.copyWith(
            backgroundColor: isActiveMatch
                ? Colors.amber.withValues(alpha: 0.65)
                : Colors.yellow.withValues(alpha: 0.35),
          );
          break;
        }
      }

      children.add(
        TextSpan(text: text.substring(segStart, segEnd), style: segStyle),
      );
    }

    return TextSpan(style: baseStyle, children: children);
  }
}
