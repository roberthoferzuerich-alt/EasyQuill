import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vsc_quill_delta_to_html/vsc_quill_delta_to_html.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/pdf_export_helper.dart';
import 'package:flutter_quill_extensions/flutter_quill_extensions.dart';
import 'package:flutter_quill_extensions/src/editor/image/widgets/image.dart' show ImageTapWrapper;
import 'package:flutter_quill_extensions/src/editor/image/image_load_utils.dart';
import 'package:flutter_quill/internal.dart' as quill_internal;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import '../widgets/find_replace_dialog.dart';
import '../widgets/image_crop_dialog.dart';
import '../widgets/note_qr_dialog.dart';
import '../../../theme/background_pattern_painter.dart';

class EditorScreen extends StatefulWidget {
  final NoteModel? note; // Wenn null, erstellen wir eine neue Notiz
  final String? initialCategory; // Falls vom HomeScreen übergeben
  final List<String>? initialTags; // Optionale Start-Tags (z. B. ['Geschichten', 'Zoe'])

  const EditorScreen({
    super.key,
    this.note,
    this.initialCategory,
    this.initialTags,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final DatabaseService _databaseService = DatabaseService();

  late TextEditingController _titleController;
  late quill.QuillController _quillController;
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _editorFocusNode = FocusNode();
  final ScrollController _editorScrollController = ScrollController();
  StreamSubscription<quill.DocChange>? _docChangeSubscription;
  final ValueNotifier<String> _saveStatusNotifier = ValueNotifier<String>('');
  final ValueNotifier<int> _statsRevisionNotifier = ValueNotifier<int>(0);
  static const String _authorTagPrefix = 'author:';
  static const String _defaultAuthorPrefsKey = 'default_note_author';

  late int _backgroundColor;
  late bool _isPinned;
  late List<String> _tags;
  late DateTime _noteDate;
  String _author = '';
  late String _fontFamily;
  late double _fontSizeMultiplier;
  DateTime? _reminderAt;
  List<String> _availableCategories = [];
  List<dynamic> _customBackgrounds = [];
  String? _backgroundPattern;
  double? _backgroundOpacity;
  bool _movedToTrash = false;
  NoteModel? _currentNote;
  Timer? _autoSaveTimer;
  bool _showSearchBar = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<({int start, int end})> _searchMatches = const [];
  int _activeSearchMatchIndex = -1;

  @override
  void initState() {
    super.initState();

    _currentNote = widget.note;
    _loadAvailableCategories();
    _loadCustomBackgrounds();
    _loadDefaultFontSettings();

    // 1. Titel initialisieren
    _titleController = TextEditingController(text: widget.note?.title ?? '');

    // 2. Quill-Editor Inhalt laden (entweder bestehendes Delta oder leer)
    if (widget.note != null) {
      _quillController = quill.QuillController(
        document: widget.note!.toQuillDocument(),
        selection: const TextSelection.collapsed(offset: 0),
      );
      _backgroundColor = widget.note!.backgroundColor;
      _isPinned = widget.note!.isPinned;
      _tags = List.from(widget.note!.tags);
      _fontFamily = widget.note!.fontFamily;
      _fontSizeMultiplier = widget.note!.fontSizeMultiplier;
      _reminderAt = widget.note!.reminderAt;
      _backgroundPattern = widget.note!.backgroundPattern;
      _backgroundOpacity = widget.note!.backgroundOpacity;
      _noteDate = widget.note!.createdAt;
    } else {
      _quillController = quill.QuillController.basic();
      _backgroundColor = 0xFFFFFFFF; // Standard: Weiß
      _isPinned = false;
      _tags = (widget.initialTags != null && widget.initialTags!.isNotEmpty)
          ? List<String>.from(widget.initialTags!)
          : (widget.initialCategory != null ? [widget.initialCategory!] : []);
      _fontFamily = 'Standard';
      _fontSizeMultiplier = 1.0;
      _reminderAt = null;
      _backgroundPattern = null;
      _backgroundOpacity = null;
      _noteDate = DateTime.now();
    }
    _author = _extractAuthorFromTags(_tags);
    _loadDefaultAuthorIfEmpty();

    _docChangeSubscription = _quillController.document.changes.listen((_) {
      _onContentChanged();
    });
  }

  void _onContentChanged() {
    if (_movedToTrash) return;
    _saveStatusNotifier.value = '';
    _statsRevisionNotifier.value++;
    if (_showSearchBar && _searchController.text.isNotEmpty) {
      _updateSearchMatches(_searchController.text, jumpToActive: false);
    }
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(seconds: 2), () {
      _saveNote(fromAutoSave: true);
    });
  }

  void _toggleSearchBar() {
    setState(() {
      _showSearchBar = !_showSearchBar;
      if (_showSearchBar) {
        _updateSearchMatches(_searchController.text, jumpToActive: false);
      } else {
        _searchMatches = const [];
        _activeSearchMatchIndex = -1;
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
      });
      return;
    }

    final plainText = _quillController.document.toPlainText();
    final pattern = RegExp(RegExp.escape(trimmed), caseSensitive: false);
    final matches = pattern
        .allMatches(plainText)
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
    });
    _selectSearchMatch(wrappedIndex);
  }

  void _selectSearchMatch(int index) {
    if (index < 0 || index >= _searchMatches.length) return;
    final match = _searchMatches[index];
    final maxLen = _quillController.document.length;
    final start = match.start.clamp(0, maxLen);
    final end = match.end.clamp(start, maxLen);
    _quillController.updateSelection(
      TextSelection(baseOffset: start, extentOffset: end),
      quill.ChangeSource.local,
    );
  }

  Future<void> _openFindReplaceDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => FindReplaceDialog(
        initialQuery: _searchController.text,
        getText: () => _quillController.document.toPlainText(),
        applyEdit: (start, length, replacement) {
          final maxLen = _quillController.document.length;
          final safeStart = start.clamp(0, maxLen);
          final safeLen = length.clamp(0, maxLen - safeStart);
          _quillController.replaceText(
            safeStart,
            safeLen,
            replacement,
            TextSelection.collapsed(
              offset: (safeStart + replacement.length).clamp(
                0,
                _quillController.document.length + replacement.length,
              ),
            ),
          );
          _onContentChanged();
        },
        onSelectMatch: (start, end) {
          final maxLen = _quillController.document.length;
          final s = start.clamp(0, maxLen);
          final e = end.clamp(s, maxLen);
          _quillController.updateSelection(
            TextSelection(baseOffset: s, extentOffset: e),
            quill.ChangeSource.local,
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
    _onContentChanged();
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
    });
    _onContentChanged();
  }

  Widget _buildTitleMetaChips(Color textColor) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ActionChip(
          key: const Key('editor_author_chip'),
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
        ActionChip(
          key: const Key('editor_date_chip'),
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

  Future<void> _openQrDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => NoteQrDialog(
        title: _titleController.text,
        bodyText: _quillController.document.toPlainText(),
      ),
    );
  }

  Future<void> _loadDefaultFontSettings() async {
    if (widget.note == null) {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _fontFamily = prefs.getString('defaultFontFamily') ?? 'Standard';
      });
    }
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _docChangeSubscription?.cancel();
    _titleController.dispose();
    _quillController.dispose();
    _titleFocusNode.dispose();
    _editorFocusNode.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _editorScrollController.dispose();
    _saveStatusNotifier.dispose();
    _statsRevisionNotifier.dispose();
    super.dispose();
  }

  // Lädt die verfügbaren Kategorien aus dem Speicher
  Future<void> _loadAvailableCategories() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final savedCategories = prefs.getStringList('user_categories');
    setState(() {
      _availableCategories = savedCategories ?? ['Privatleben', 'Einkaufen'];
      if (savedCategories == null) {
        prefs.setStringList('user_categories', _availableCategories);
      }
    });
  }

  Future<void> _loadCustomBackgrounds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final String? jsonStr = prefs.getString('custom_widget_backgrounds');
      if (jsonStr != null) {
        final List<dynamic> decoded = jsonDecode(jsonStr);
        setState(() {
          _customBackgrounds = decoded;
        });
      }
    } catch (e) {
      debugPrint('Fehler beim Laden der Hintergrund-Widgets: $e');
    }
  }

  // Methode zum Speichern der Notiz
  Future<void> _saveNote({bool fromAutoSave = false}) async {
    if (_movedToTrash) return;
    _autoSaveTimer?.cancel();
    final title = _titleController.text.trim();
    final isEditorEmpty = _quillController.document.isEmpty();

    if (title.isEmpty && isEditorEmpty) {
      if (!fromAutoSave && _currentNote != null) {
        await _databaseService.deleteNote(_currentNote!.id);
      }
      return;
    }

    if (fromAutoSave && mounted) {
      _saveStatusNotifier.value = 'Speichert…';
    }

    _syncAuthorTag();
    final noteToSave =
        _currentNote ??
        NoteModel(
          title: title.isEmpty ? 'Unbenannte Notiz' : title,
          contentJson: '',
          createdAt: _noteDate,
          updatedAt: DateTime.now(),
          backgroundColor: _backgroundColor,
          isPinned: _isPinned,
          tags: _tags,
          fontFamily: _fontFamily,
          fontSizeMultiplier: _fontSizeMultiplier,
          reminderAt: _reminderAt,
          backgroundPattern: _backgroundPattern,
          backgroundOpacity: _backgroundOpacity,
        );

    noteToSave.title = title.isEmpty ? 'Unbenannte Notiz' : title;
    noteToSave.createdAt = _noteDate;
    noteToSave.backgroundColor = _backgroundColor;
    noteToSave.isPinned = _isPinned;
    noteToSave.tags = _tags;
    noteToSave.fontFamily = _fontFamily;
    noteToSave.fontSizeMultiplier = _fontSizeMultiplier;
    noteToSave.reminderAt = _reminderAt;
    noteToSave.backgroundPattern = _backgroundPattern;
    noteToSave.backgroundOpacity = _backgroundOpacity;
    noteToSave.updateContentFromQuill(_quillController.document);

    await _databaseService.saveNote(noteToSave);
    _currentNote = noteToSave;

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
    if (_currentNote != null) {
      _currentNote!.isDeleted = true;
      await _databaseService.saveNote(_currentNote!);
    }
    if (mounted) {
      Navigator.pop(context);
    }
  }

  // Hilfsfunktion: Gibt den passenden Text-Style für die gewählte Schriftart zurück
  TextStyle _getFontStyle() {
    switch (_fontFamily) {
      case 'Schreibmaschine':
        return const TextStyle(fontFamily: 'monospace');
      case 'Handschrift':
        return const TextStyle(fontFamily: 'cursive');
      case 'Serif':
        return const TextStyle(fontFamily: 'serif');
      default:
        return const TextStyle(); // Standard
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
        final cropped = await ImageCropDialog.show(context, imagePath);
        if (cropped != null && cropped.isNotEmpty) {
          imagePath = cropped;
        }
      }

      final index = _quillController.selection.baseOffset < 0
          ? _quillController.document.length
          : _quillController.selection.baseOffset;
      final length = _quillController.selection.extentOffset < 0
          ? 0
          : _quillController.selection.extentOffset - index;

      _quillController.replaceText(
        index,
        length,
        quill.BlockEmbed.image(imagePath),
        null,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Einfügen des Bildes: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Automatische Anpassung von Text- und Icon-Farben, falls ein dunkler Hintergrund gewählt wurde
    final isDark = Color(_backgroundColor).computeLuminance() < 0.5;
    final textColor = isDark ? Colors.white : Colors.black;
    final baseStyle = _getFontStyle();
    const baseFontSize = 16.0;

    return PopScope(
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          await _saveNote();
        }
      },
      child: Scaffold(
        backgroundColor: Color(_backgroundColor),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: IconThemeData(color: textColor), // Icons anpassen
          actions: [
            // Such-Button im Dokument
            IconButton(
              key: const Key('editor_search_button'),
              visualDensity: VisualDensity.compact,
              tooltip: 'Im Dokument suchen',
              icon: Icon(
                Icons.search,
                color: _showSearchBar ? Colors.amber : textColor,
              ),
              onPressed: _toggleSearchBar,
            ),
            // Erinnerungs-Button
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Erinnerung',
              icon: Icon(
                _reminderAt != null ? Icons.alarm_on : Icons.alarm_add,
                color: _reminderAt != null ? Colors.amber : textColor,
              ),
              onPressed: _pickReminder,
            ),
            // Anheften-Button (Pin)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: _isPinned ? 'Loslösen' : 'Anpinnen',
              icon: Icon(_isPinned ? Icons.push_pin : Icons.push_pin_outlined),
              onPressed: () {
                setState(() {
                  _isPinned = !_isPinned;
                });
              },
            ),
            // Kategorie-Auswahl-Button (Etikett)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Kategorien',
              icon: Icon(_tags.isEmpty ? Icons.label_outline : Icons.label),
              onPressed: _showCategoryPicker,
            ),
            // Farb- & Motiv-Auswahl-Button
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Hintergrund & Farbe',
              icon: const Icon(Icons.palette_outlined),
              onPressed: _showColorPicker,
            ),
            // Trennlinie
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              child: VerticalDivider(
                color: textColor.withValues(alpha: 0.3),
                thickness: 1,
                width: 8,
              ),
            ),
            // Bild einfügen Button
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              tooltip: 'Bild einfügen',
              onPressed: _pickAndInsertImage,
            ),
            // In den Papierkorb verschieben Button
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline),
              tooltip: 'In den Papierkorb',
              onPressed: _moveToTrash,
            ),
            // Export-Menü
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: textColor),
              tooltip: 'Weitere Optionen',
              onSelected: (value) {
                switch (value) {
                  case 'find_replace':
                    _openFindReplaceDialog();
                    break;
                  case 'share_qr':
                    _openQrDialog();
                    break;
                  case 'export_html':
                    _exportHtml();
                    break;
                  case 'export_pdf':
                    _exportPdf();
                    break;
                  case 'insert_image':
                    _pickAndInsertImage();
                    break;
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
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
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'export_html',
                  child: Text('Export als HTML'),
                ),
                const PopupMenuItem<String>(
                  value: 'export_pdf',
                  child: Text('Export als PDF'),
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
        // CustomPaint legt das gewählte Schul-Muster über den farbigen Hintergrund
        body: CustomPaint(
          painter: BackgroundPatternPainter(
            isLines: _backgroundPattern == 'lines' || (_backgroundPattern == null && _tags.contains('Linien (Schule)')),
            isGrid: _backgroundPattern == 'grid' || (_backgroundPattern == null && _tags.contains('Karos (Mathe)')),
            isDots: _backgroundPattern == 'dots' || (_backgroundPattern == null && _tags.contains('Punkte')),
            isMusic: _backgroundPattern == 'music' || (_backgroundPattern == null && _tags.contains('Notenlinien')),
            isCornell: _backgroundPattern == 'cornell' || (_backgroundPattern == null && _tags.contains('Cornell-Methode')),
            backgroundColor: Color(_backgroundColor),
            customOpacity: _backgroundOpacity,
            isCard: false,
          ),
          child: Column(
            children: [
              if (_showSearchBar)
                Container(
                  key: const Key('editor_search_bar'),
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
                          key: const Key('editor_search_field'),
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
                            key: const Key('editor_search_count'),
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
                        key: const Key('editor_search_prev'),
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
                        key: const Key('editor_search_next'),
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
                        key: const Key('editor_find_replace_button'),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Suchen & Ersetzen',
                        icon: Icon(
                          Icons.find_replace,
                          size: 18,
                          color: textColor,
                        ),
                        onPressed: _openFindReplaceDialog,
                      ),
                      IconButton(
                        key: const Key('editor_search_close'),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Suche schließen',
                        icon: Icon(Icons.close, size: 18, color: textColor),
                        onPressed: _toggleSearchBar,
                      ),
                    ],
                  ),
                ),
              // Titel-Eingabefeld + rechts daneben Ersteller & Datum
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 420;
                  final titleField = TextField(
                    key: const Key('editor_title_field'),
                    controller: _titleController,
                    focusNode: _titleFocusNode,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _editorFocusNode.requestFocus(),
                    onChanged: (_) => _onContentChanged(),
                    style: baseStyle.copyWith(
                      // Die Schriftgröße des Titels bleibt fix
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: textColor, // Titel-Farbe anpassen
                    ),
                    decoration: InputDecoration(
                      hintText: 'Titel eingeben...',
                      hintStyle: baseStyle.copyWith(
                        color: textColor.withValues(alpha: 0.55),
                      ), // Placeholder anpassen
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    ),
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 6.0,
                    ),
                    child: isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(child: titleField),
                              const SizedBox(width: 12),
                              _buildTitleMetaChips(textColor),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              titleField,
                              const SizedBox(height: 4),
                              _buildTitleMetaChips(textColor),
                            ],
                          ),
                  );
                },
              ),
              Divider(
                height: 1,
                color: textColor.withValues(alpha: 0.12),
              ),

              // Der eigentliche Texteditor (nimmt den restlichen Platz ein)
              Expanded(
                child: quill.QuillEditor.basic(
                  controller: _quillController,
                  focusNode: _editorFocusNode,
                  scrollController: _editorScrollController,
                  config: quill.QuillEditorConfig(
                    placeholder: 'Notiz schreiben...',
                    expands: true,
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    embedBuilders: [
                      CustomImageEmbedBuilder(
                        config: QuillEditorImageEmbedConfig(
                          onImageClicked: (imageSource) {
                            _showCustomImageMenu(imageSource);
                          },
                        ),
                      ),
                      ...FlutterQuillEmbeds.editorBuilders(),
                    ],
                    customStyles: quill.DefaultStyles(
                      paragraph: quill.DefaultTextBlockStyle(
                        baseStyle.copyWith(
                          color: textColor,
                          fontSize: baseFontSize * _fontSizeMultiplier,
                        ),
                        const quill.HorizontalSpacing(0, 0),
                        const quill.VerticalSpacing(0, 0),
                        const quill.VerticalSpacing(0, 0),
                        null,
                      ),
                      h1: quill.DefaultTextBlockStyle(
                        baseStyle.copyWith(
                          color: textColor,
                          fontSize: 34 * _fontSizeMultiplier,
                          fontWeight: FontWeight.bold,
                        ),
                        const quill.HorizontalSpacing(0, 0),
                        const quill.VerticalSpacing(16, 0),
                        const quill.VerticalSpacing(0, 0),
                        null,
                      ),
                      h2: quill.DefaultTextBlockStyle(
                        baseStyle.copyWith(
                          color: textColor,
                          fontSize: 24 * _fontSizeMultiplier,
                          fontWeight: FontWeight.bold,
                        ),
                        const quill.HorizontalSpacing(0, 0),
                        const quill.VerticalSpacing(8, 0),
                        const quill.VerticalSpacing(0, 0),
                        null,
                      ),
                      h3: quill.DefaultTextBlockStyle(
                        baseStyle.copyWith(
                          color: textColor,
                          fontSize: 20 * _fontSizeMultiplier,
                          fontWeight: FontWeight.bold,
                        ),
                        const quill.HorizontalSpacing(0, 0),
                        const quill.VerticalSpacing(8, 0),
                        const quill.VerticalSpacing(0, 0),
                        null,
                      ),
                      lists: quill.DefaultListBlockStyle(
                        baseStyle.copyWith(
                          color: textColor,
                          fontSize: baseFontSize * _fontSizeMultiplier,
                        ),
                        const quill.HorizontalSpacing(0, 0),
                        const quill.VerticalSpacing(
                          8,
                          8,
                        ), // Abstand vor und nach der Liste
                        const quill.VerticalSpacing(
                          6,
                          6,
                        ), // Erhöhter Zeilenabstand zwischen den Listenpunkten
                        null,
                        // Baut eine benutzerdefinierte Checkbox, die stufenlos mitskaliert
                        _CustomCheckboxBuilder(
                          fontSizeMultiplier: _fontSizeMultiplier,
                          textColor: textColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Wort- & Zeichenzähler + Auto-Save Status
              _buildEditorStatusBar(textColor),

              // Der neue Footer mit dem Schieberegler
              _buildFontSizeSlider(),

              // Die Formatierungsleiste (Toolbar) über der Tastatur
              quill.QuillSimpleToolbar(
                controller: _quillController,
                config: quill.QuillSimpleToolbarConfig(
                  multiRowsDisplay: false,
                  showFontFamily: false,
                  showFontSize: false,
                  showSubscript: false,
                  showSuperscript: false,
                  showListCheck: true,
                  showListBullets: true,
                  showListNumbers: true,
                  showLink: true,
                  embedButtons: FlutterQuillEmbeds.toolbarButtons(
                    imageButtonOptions: QuillToolbarImageButtonOptions(
                      imageButtonConfig: QuillToolbarImageConfig(
                        onRequestPickImage: (context) async {
                          final picker = ImagePicker();
                          final imgFile = await picker.pickImage(
                            source: ImageSource.gallery,
                          );
                          if (imgFile == null) return null;

                          if (kIsWeb) {
                            return imgFile.path;
                          }

                          // Lokales Verzeichnis holen und das Bild dorthin kopieren
                          final appDir = await getApplicationDocumentsDirectory();
                          final fileName = '${DateTime.now().millisecondsSinceEpoch}_${imgFile.path.split(RegExp(r"[\\/]")).last}';
                          final localFile = await File(imgFile.path).copy('${appDir.path}/$fileName');
                          return localFile.path;
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Baut den neuen Footer mit dem Schieberegler für die Schriftgröße
  Widget _buildFontSizeSlider() {
    final isDark = Color(_backgroundColor).computeLuminance() < 0.5;
    final activeColor = Colors.amber;
    final inactiveColor = isDark ? Colors.white30 : Colors.black26;

    return Container(
      color: isDark
          ? Colors.black.withValues(alpha: 0.1)
          : Colors.white.withValues(alpha: 0.3),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      child: Row(
        children: [
          Icon(Icons.format_size, color: inactiveColor),
          Expanded(
            child: Slider(
              value: _fontSizeMultiplier,
              min: 0.8,
              max: 1.6,
              divisions: 8,
              label: '${(_fontSizeMultiplier * 100).toStringAsFixed(0)}%',
              activeColor: activeColor,
              inactiveColor: inactiveColor,
              onChanged: (value) {
                setState(() => _fontSizeMultiplier = value);
              },
            ),
          ),
        ],
      ),
    );
  }

  // Das neue, zweigeteilte Auswahlmenü für Farben und Schul-Motive
  void _showColorPicker() {
    // Erneute Berechnung für das BottomSheet, damit die Tab-Schriftfarbe passt
    final isDark = Color(_backgroundColor).computeLuminance() < 0.5;
    final menuTextColor = isDark ? Colors.white : Colors.black;

    final colors = [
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
      0xFF1B5E20, // Dunkelgren
    ];

    final subjects = [
      {'name': 'Kein Motiv', 'icon': Icons.blur_off},
      {'name': 'Linien (Schule)', 'icon': Icons.view_headline},
      {'name': 'Karos (Mathe)', 'icon': Icons.grid_on},
      {'name': 'Punkte', 'icon': Icons.grain},
      {'name': 'Notenlinien', 'icon': Icons.music_note},
      {'name': 'Cornell-Methode', 'icon': Icons.space_dashboard_outlined},
    ];

    final fonts = [
      {'name': 'Standard', 'icon': Icons.font_download_outlined},
      {'name': 'Handschrift', 'icon': Icons.draw},
      {'name': 'Schreibmaschine', 'icon': Icons.keyboard},
      {'name': 'Serif', 'icon': Icons.text_format},
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Color(
        _backgroundColor,
      ), // Hintergrundfarbe des Editors spiegeln
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DefaultTabController(
          length: 3,
          child: Container(
            padding: const EdgeInsets.only(top: 8),
            height: 220,
            child: Column(
              children: [
                TabBar(
                  labelColor: menuTextColor,
                  unselectedLabelColor: menuTextColor.withValues(alpha: 0.5),
                  indicatorColor: Colors.amber,
                  tabs: const [
                    Tab(icon: Icon(Icons.color_lens), text: 'Farben'),
                    Tab(icon: Icon(Icons.wallpaper), text: 'Motive'),
                    Tab(icon: Icon(Icons.font_download), text: 'Schrift'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      // --- TAB 1: FARBEN ---
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: colors.length,
                          itemBuilder: (context, index) {
                            final colorVal = colors[index];
                            final isSelected = _backgroundColor == colorVal;

                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  _backgroundColor = colorVal;
                                });
                                Navigator.pop(context);
                              },
                              child: Container(
                                width: 55,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Color(colorVal),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isSelected
                                        ? (isDark ? Colors.white : Colors.black)
                                        : Colors.grey.shade400,
                                    width: isSelected ? 3 : 1,
                                  ),
                                ),
                                child: isSelected
                                    ? Icon(
                                        Icons.check,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black,
                                      )
                                    : null,
                              ),
                            );
                          },
                        ),
                      ),

                      // --- TAB 2: MOTIVE (SUBJEKTE) ---
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 8.0),
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            ...subjects.map((sub) {
                              final subName = sub['name'] as String;
                              final subIcon = sub['icon'] as IconData;

                              final isSelected = _backgroundPattern == null && (
                                  _tags.contains(subName) ||
                                  (subName == 'Kein Motiv' &&
                                      !_tags.any(
                                        (t) =>
                                            t.contains('Linien') ||
                                            t.contains('Karos') ||
                                            t.contains('Punkte') ||
                                            t.contains('Notenlinien') ||
                                            t.contains('Cornell'),
                                      )));

                              return GestureDetector(
                                onTap: () {
                                  setState(() {
                                    // Alle Motive radikal bereinigen, damit es keine Konflikte gibt
                                    _tags.remove('Linien (Schule)');
                                    _tags.remove('Karos (Mathe)');
                                    _tags.remove('Punkte');
                                    _tags.remove('Notenlinien');
                                    _tags.remove('Cornell-Methode');

                                    _backgroundPattern = null;
                                    _backgroundOpacity = null;

                                    if (subName != 'Kein Motiv') {
                                      _tags.add(subName);
                                    }
                                  });
                                  Navigator.pop(context);
                                },
                                child: Container(
                                  width: 100,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    // Leicht transparenter Container, damit der Hintergrund etwas durchschimmert
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.15)
                                        : Colors.white.withValues(alpha: 0.8),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? Colors.amber.shade800
                                          : Colors.grey.shade400,
                                      width: isSelected ? 2 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        subIcon,
                                        color: isSelected
                                            ? Colors.amber.shade800
                                            : menuTextColor.withValues(alpha: 0.6),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        subName,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: menuTextColor,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),

                            if (_customBackgrounds.isNotEmpty) ...[
                              Container(
                                width: 1,
                                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                color: menuTextColor.withValues(alpha: 0.2),
                              ),
                              ..._customBackgrounds.map((bgJson) {
                                final name = bgJson['name'] as String;
                                final colorVal = bgJson['colorValue'] as int;
                                final pattern = bgJson['pattern'] as String;
                                final opacity = (bgJson['opacity'] as num).toDouble();

                                final isSelected = _backgroundPattern == pattern &&
                                    _backgroundOpacity == opacity &&
                                    _backgroundColor == colorVal;

                                final bgIsDark = Color(colorVal).computeLuminance() < 0.5;

                                return GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _tags.remove('Linien (Schule)');
                                      _tags.remove('Karos (Mathe)');
                                      _tags.remove('Punkte');
                                      _tags.remove('Notenlinien');
                                      _tags.remove('Cornell-Methode');

                                      _backgroundColor = colorVal;
                                      _backgroundPattern = pattern;
                                      _backgroundOpacity = opacity;
                                    });
                                    Navigator.pop(context);
                                  },
                                  child: Container(
                                    width: 100,
                                    margin: const EdgeInsets.symmetric(horizontal: 6),
                                    decoration: BoxDecoration(
                                      color: Color(colorVal),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isSelected
                                            ? Colors.amber.shade800
                                            : Colors.grey.shade400,
                                        width: isSelected ? 2.5 : 1,
                                      ),
                                    ),
                                    child: CustomPaint(
                                      painter: BackgroundPatternPainter(
                                        isLines: pattern == 'lines',
                                        isGrid: pattern == 'grid',
                                        isDots: pattern == 'dots',
                                        isMusic: pattern == 'music',
                                        isCornell: pattern == 'cornell',
                                        backgroundColor: Color(colorVal),
                                        customOpacity: opacity,
                                        isCard: true,
                                      ),
                                      child: Container(
                                        alignment: Alignment.center,
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.05),
                                          borderRadius: BorderRadius.circular(11),
                                        ),
                                        child: Text(
                                          name,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: bgIsDark ? Colors.white : Colors.black87,
                                            fontWeight: FontWeight.bold,
                                            shadows: [
                                              Shadow(
                                                color: bgIsDark ? Colors.black54 : Colors.white70,
                                                blurRadius: 2,
                                              )
                                            ]
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),

                      // --- TAB 3: SCHRIFTARTEN ---
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: fonts.length,
                          itemBuilder: (context, index) {
                            final font = fonts[index];
                            final fontName = font['name'] as String;
                            final fontIcon = font['icon'] as IconData;
                            final isSelected = _fontFamily == fontName;

                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  _fontFamily = fontName;
                                });
                                Navigator.pop(context);
                              },
                              child: Container(
                                width: 100,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.15)
                                      : Colors.white.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected
                                        ? Colors.amber.shade800
                                        : Colors.grey.shade400,
                                    width: isSelected ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      fontIcon,
                                      color: isSelected
                                          ? Colors.amber.shade800
                                          : menuTextColor.withValues(alpha: 0.6),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      fontName,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: menuTextColor,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Dialog zur Auswahl von Kategorien (Tags)
  void _showCategoryPicker() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text('Kategorien wählen'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ..._availableCategories.map((cat) {
                    final isSelected = _tags.contains(cat);
                    return CheckboxListTile(
                      title: Text(cat),
                      value: isSelected,
                      activeColor: Colors.amber,
                      onChanged: (val) {
                        setDialogState(() {
                          if (val == true) {
                            _tags.add(cat);
                          } else {
                            _tags.remove(cat);
                          }
                        });
                        setState(() {});
                      },
                    );
                  }),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.add, color: Colors.amber),
                    title: const Text('Neue Kategorie erstellen'),
                    onTap: () {
                      Navigator.pop(context);
                      _showAddNewCategoryDialog();
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Fertig',
                    style: TextStyle(color: Colors.amber),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Dialog zum Hinzufügen einer neuen Kategorie
  void _showAddNewCategoryDialog() {
    final textController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Neue Kategorie'),
          content: TextField(
            controller: textController,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Name der Kategorie'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () async {
                final newCategory = textController.text.trim();
                if (newCategory.isNotEmpty &&
                    !_availableCategories.contains(newCategory)) {
                  final prefs = await SharedPreferences.getInstance();
                  final updatedCategories = [
                    ..._availableCategories,
                    newCategory,
                  ];
                  await prefs.setStringList(
                    'user_categories',
                    updatedCategories,
                  );

                  if (!mounted) return;
                  setState(() {
                    _availableCategories = updatedCategories;
                  });
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  _showCategoryPicker();
                }
              },
              child: const Text(
                'Speichern',
                style: TextStyle(color: Colors.amber),
              ),
            ),
          ],
        );
      },
    ).then((_) => textController.dispose());
  }

  Widget _buildEditorStatusBar(Color textColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ValueListenableBuilder<int>(
            valueListenable: _statsRevisionNotifier,
            builder: (context, _, _) {
              final plain = _quillController.document.toPlainText().trim();
              final words = plain.isEmpty
                  ? 0
                  : plain.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
              final chars = plain.length;
              return Text(
                '$words ${words == 1 ? 'Wort' : 'Wörter'} · $chars Zeichen',
                style: TextStyle(
                  fontSize: 11,
                  color: textColor.withValues(alpha: 0.6),
                ),
              );
            },
          ),
          ValueListenableBuilder<String>(
            valueListenable: _saveStatusNotifier,
            builder: (context, statusText, _) {
              if (statusText.isEmpty) return const SizedBox.shrink();
              return Text(
                statusText,
                style: TextStyle(
                  fontSize: 11,
                  color: textColor.withValues(alpha: 0.6),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // Öffnet den Dialog für Datum & Uhrzeit (mit Option zum Entfernen)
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

  // --- BILD-OPTIONEN & PROPORTIONALER RESIZER ---

  Map<String, String> _parseCssString(String cssString) {
    final result = <String, String>{};
    final declarations = cssString.split(';');
    for (final declaration in declarations) {
      final parts = declaration.split(':');
      if (parts.length == 2) {
        final property = parts[0].trim();
        final value = parts[1].trim();
        result[property] = value;
      }
    }
    return result;
  }

  String _getImageStyleString(quill.Node node) {
    final style = node.style.attributes['style'];
    return style?.value?.toString() ?? '';
  }

  String _replaceStyleStringWithWidth(String styleString, double width) {
    final styles = _parseCssString(styleString);
    styles['width'] = '${width.toStringAsFixed(0)}px';
    styles.remove('height'); // Remove height so it scales proportionally!
    return styles.entries.map((e) => '${e.key}: ${e.value}').join('; ');
  }

  String _replaceStyleStringWithAlignment(String styleString, String alignment) {
    final styles = _parseCssString(styleString);
    styles['alignment'] = alignment;
    return styles.entries.map((e) => '${e.key}: ${e.value}').join('; ');
  }

  ImageProvider _getImageProvider(String source) {
    if (source.startsWith('http://') || source.startsWith('https://') || source.startsWith('blob:') || source.startsWith('data:')) {
      if (source.startsWith('data:')) {
        final cleanSource = source.contains('base64,') ? source.split('base64,')[1] : source;
        return MemoryImage(base64.decode(cleanSource));
      }
      return NetworkImage(source);
    } else if (!kIsWeb && (source.startsWith('/') || source.contains(':\\') || source.contains(':/'))) {
      return FileImage(File(source));
    } else {
      try {
        final cleanSource = source.contains('base64,') ? source.split('base64,')[1] : source;
        return MemoryImage(base64.decode(cleanSource));
      } catch (e) {
        if (kIsWeb) return NetworkImage(source);
        return FileImage(File(source));
      }
    }
  }

  quill.Embed? _findImageEmbed(dynamic container, String imageSource) {
    for (final child in container.children) {
      if (child is quill.Embed && child.value.type == 'image') {
        if (child.value.data == imageSource) {
          return child;
        }
      } else if (child is! quill.Leaf) {
        final found = _findImageEmbed(child, imageSource);
        if (found != null) return found;
      }
    }
    return null;
  }

  Widget _buildAlignmentButton({
    required IconData icon,
    required String alignment,
    required bool isSelected,
    required VoidCallback onTap,
    required Color textColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.amber : Colors.transparent,
          border: Border.all(
            color: isSelected ? Colors.amber : textColor.withValues(alpha: 0.3),
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          color: isSelected ? Colors.black : textColor,
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: textColor),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: textColor.withValues(alpha: 0.8), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomImageMenu(String imageSource) {
    final imageEmbed = _findImageEmbed(_quillController.document.root, imageSource);
    if (imageEmbed == null) return;
    final embedOffset = imageEmbed.documentOffset;

    final styleAttr = _getImageStyleString(imageEmbed);
    final styles = _parseCssString(styleAttr);
    
    // Parse current width
    final widthVal = styles['width'] ?? '';
    final cleanWidth = widthVal.replaceAll('px', '').trim();
    double currentWidth = double.tryParse(cleanWidth) ?? (MediaQuery.sizeOf(context).width - 32);
    
    // Parse current alignment
    String currentAlignment = styles['alignment'] ?? 'center';
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Color(_backgroundColor),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final isDark = Color(_backgroundColor).computeLuminance() < 0.5;
        final textColor = isDark ? Colors.white : Colors.black;
        
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Bild-Optionen',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, color: textColor),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  
                  Text(
                    'Breite anpassen',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textColor.withValues(alpha: 0.8),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(Icons.photo_size_select_large, color: textColor.withValues(alpha: 0.6)),
                      Expanded(
                        child: Slider(
                          value: currentWidth.clamp(50.0, MediaQuery.sizeOf(context).width - 32),
                          min: 50.0,
                          max: MediaQuery.sizeOf(context).width - 32,
                          divisions: 100,
                          label: '${currentWidth.toStringAsFixed(0)} px',
                          activeColor: Colors.amber,
                          inactiveColor: isDark ? Colors.white24 : Colors.black12,
                          onChanged: (val) {
                            setModalState(() {
                              currentWidth = val;
                            });
                            final currentStyles = _getImageStyleString(imageEmbed);
                            final updatedStyle = _replaceStyleStringWithWidth(currentStyles, val);
                            
                            _quillController
                              ..skipRequestKeyboard = true
                              ..formatText(
                                embedOffset,
                                1,
                                quill.StyleAttribute(updatedStyle),
                              );
                          },
                        ),
                      ),
                      Text(
                        '${currentWidth.toStringAsFixed(0)} px',
                        style: TextStyle(color: textColor, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  
                  Text(
                    'Ausrichtung',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textColor.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      _buildAlignmentButton(
                        icon: Icons.format_align_left,
                        alignment: 'topLeft',
                        isSelected: currentAlignment == 'topLeft',
                        onTap: () {
                          setModalState(() {
                            currentAlignment = 'topLeft';
                          });
                          final currentStyles = _getImageStyleString(imageEmbed);
                          final updatedStyle = _replaceStyleStringWithAlignment(currentStyles, 'topLeft');
                          _quillController
                            ..skipRequestKeyboard = true
                            ..formatText(
                              embedOffset,
                              1,
                              quill.StyleAttribute(updatedStyle),
                            );
                        },
                        textColor: textColor,
                      ),
                      const SizedBox(width: 8),
                      _buildAlignmentButton(
                        icon: Icons.format_align_center,
                        alignment: 'center',
                        isSelected: currentAlignment == 'center',
                        onTap: () {
                          setModalState(() {
                            currentAlignment = 'center';
                          });
                          final currentStyles = _getImageStyleString(imageEmbed);
                          final updatedStyle = _replaceStyleStringWithAlignment(currentStyles, 'center');
                          _quillController
                            ..skipRequestKeyboard = true
                            ..formatText(
                              embedOffset,
                              1,
                              quill.StyleAttribute(updatedStyle),
                            );
                        },
                        textColor: textColor,
                      ),
                      const SizedBox(width: 8),
                      _buildAlignmentButton(
                        icon: Icons.format_align_right,
                        alignment: 'topRight',
                        isSelected: currentAlignment == 'topRight',
                        onTap: () {
                          setModalState(() {
                            currentAlignment = 'topRight';
                          });
                          final currentStyles = _getImageStyleString(imageEmbed);
                          final updatedStyle = _replaceStyleStringWithAlignment(currentStyles, 'topRight');
                          _quillController
                            ..skipRequestKeyboard = true
                            ..formatText(
                              embedOffset,
                              1,
                              quill.StyleAttribute(updatedStyle),
                            );
                        },
                        textColor: textColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Divider(),
                  const SizedBox(height: 10),
                  
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildActionButton(
                        icon: Icons.zoom_in,
                        label: 'Zoom',
                        textColor: textColor,
                        onTap: () {
                          Navigator.pop(context);
                          final imageConfig = QuillEditorImageEmbedConfig(
                            onImageClicked: (source) => _showCustomImageMenu(source),
                          );
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ImageTapWrapper(
                                imageUrl: imageSource,
                                config: imageConfig,
                              ),
                            ),
                          );
                        },
                      ),
                      _buildActionButton(
                        icon: Icons.crop,
                        label: 'Zuschneiden',
                        textColor: textColor,
                        onTap: () async {
                          Navigator.pop(context);
                          final croppedDataUrl = await ImageCropDialog.show(context, imageSource);
                          if (croppedDataUrl != null && croppedDataUrl.isNotEmpty && mounted) {
                            _quillController
                              ..skipRequestKeyboard = true
                              ..replaceText(
                                embedOffset,
                                1,
                                quill.BlockEmbed.image(croppedDataUrl),
                                null,
                              );
                          }
                        },
                      ),
                      _buildActionButton(
                        icon: Icons.copy,
                        label: 'Kopieren',
                        textColor: textColor,
                        onTap: () async {
                          Navigator.pop(context);
                          try {
                            final imageBytes = await ImageLoader.instance
                                .loadImageBytesFromImageProvider(
                                    imageProvider: _getImageProvider(imageSource));
                            if (imageBytes != null) {
                              await quill_internal.ClipboardServiceProvider.instance.copyImage(imageBytes);
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(content: Text('Bild in Zwischenablage kopiert!')),
                                );
                              }
                            } else {
                              throw Exception('Konnte Bilddaten nicht lesen');
                            }
                          } catch (e) {
                            await Clipboard.setData(ClipboardData(text: imageSource));
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(content: Text('Bildpfad kopiert!')),
                              );
                            }
                          }
                        },
                      ),
                      _buildActionButton(
                        icon: Icons.share,
                        label: 'Teilen',
                        textColor: textColor,
                        onTap: () async {
                          Navigator.pop(context);
                          try {
                            if (imageSource.startsWith('data:')) {
                              final cleanSource = imageSource.contains('base64,')
                                  ? imageSource.split('base64,')[1]
                                  : imageSource;
                              final bytes = base64.decode(cleanSource);
                              if (kIsWeb) {
                                await Share.shareXFiles(
                                  [XFile.fromData(bytes, name: 'bild.png', mimeType: 'image/png')],
                                  subject: 'Bild teilen',
                                );
                              } else {
                                final tempDir = await getTemporaryDirectory();
                                final tempFile = File('${tempDir.path}/shared_image_${DateTime.now().millisecondsSinceEpoch}.png');
                                await tempFile.writeAsBytes(bytes);
                                await Share.shareXFiles([XFile(tempFile.path)], subject: 'Bild teilen');
                              }
                            } else {
                              await Share.shareXFiles([XFile(imageSource)], subject: 'Bild teilen');
                            }
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(content: Text('Fehler beim Teilen des Bildes: $e')),
                              );
                            }
                          }
                        },
                      ),
                      _buildActionButton(
                        icon: Icons.delete,
                        label: 'Löschen',
                        textColor: Colors.red,
                        onTap: () {
                          Navigator.pop(context);
                          _quillController.replaceText(
                            embedOffset,
                            1,
                            '',
                            TextSelection.collapsed(offset: embedOffset),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // --- EXPORT FUNKTIONEN ---

  Future<String> _getQuillHtml() async {
    final deltaJson = _quillController.document.toDelta().toJson();
    // Konvertiert das Quill-Delta-Format in HTML
    final converter = QuillDeltaToHtmlConverter(List.castFrom(deltaJson));
    return converter.convert();
  }

  Future<void> _exportHtml() async {
    final htmlContent = await _getQuillHtml();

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

  Future<pw.ImageProvider?> _fetchPdfImage(String source) async {
    try {
      if (source.startsWith('data:image/')) {
        final cleanSource = source.contains('base64,') ? source.split('base64,')[1] : source;
        final bytes = base64.decode(cleanSource);
        return pw.MemoryImage(bytes);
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
    final List<pw.Widget> widgets = [];
    final title = PdfExportHelper.sanitizeText(
      _titleController.text.trim().isEmpty
          ? 'Notiz'
          : _titleController.text.trim(),
      hasUnicodeFont: fonts.hasUnicodeFont,
      hasSymbolsFont: fonts.hasSymbolsFont,
    );

    widgets.add(
      pw.Header(
        level: 0,
        child: pw.Text(
          title,
          style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold),
        ),
      ),
    );
    widgets.add(pw.SizedBox(height: 10));

    final doc = _quillController.document;
    for (final node in doc.root.children) {
      if (node is quill.Line) {
        final List<pw.InlineSpan> spans = [];
        for (final child in node.children) {
          if (child is quill.Embed) {
            if (child.value.type == 'image') {
              final imageSource = child.value.data.toString();
              final pdfImage = await _fetchPdfImage(imageSource);
              if (pdfImage != null) {
                widgets.add(
                  pw.Container(
                    alignment: pw.Alignment.center,
                    margin: const pw.EdgeInsets.symmetric(vertical: 8),
                    child: pw.Image(pdfImage, height: 300),
                  ),
                );
              }
            }
          } else if (child is quill.Leaf) {
            final leafText = PdfExportHelper.sanitizeText(
              child.toPlainText(),
              hasUnicodeFont: fonts.hasUnicodeFont,
              hasSymbolsFont: fonts.hasSymbolsFont,
            );
            final leafStyle = child.style;
            final isBold = leafStyle.containsKey('bold');
            final isItalic = leafStyle.containsKey('italic');
            final isUnderline = leafStyle.containsKey('underline');

            spans.add(
              pw.TextSpan(
                text: leafText,
                style: pw.TextStyle(
                  fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  fontStyle: isItalic ? pw.FontStyle.italic : pw.FontStyle.normal,
                  decoration: isUnderline ? pw.TextDecoration.underline : pw.TextDecoration.none,
                ),
              ),
            );
          }
        }

        final text = PdfExportHelper.sanitizeText(
          node.toPlainText().trim(),
          hasUnicodeFont: fonts.hasUnicodeFont,
          hasSymbolsFont: fonts.hasSymbolsFont,
        );
        if (text.isEmpty && spans.isEmpty) {
          widgets.add(pw.SizedBox(height: 5));
          continue;
        }

        final style = node.style;
        final isHeader1 = style.containsKey('header') && style.attributes['header']?.value == 1;
        final isHeader2 = style.containsKey('header') && style.attributes['header']?.value == 2;
        final isList = style.containsKey('list');
        final isBlockquote = style.containsKey('blockquote');

        if (isHeader1) {
          widgets.add(
            pw.Header(
              level: 1,
              child: pw.Text(text, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            ),
          );
        } else if (isHeader2) {
          widgets.add(
            pw.Header(
              level: 2,
              child: pw.Text(text, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            ),
          );
        } else if (isList) {
          widgets.add(pw.Bullet(text: text));
        } else if (isBlockquote) {
          widgets.add(
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 10),
              child: pw.Container(
                decoration: const pw.BoxDecoration(
                  border: pw.Border(left: pw.BorderSide(color: PdfColors.grey, width: 2)),
                ),
                padding: const pw.EdgeInsets.only(left: 10),
                child: pw.Text(
                  text,
                  style: pw.TextStyle(
                    fontStyle: pw.FontStyle.italic,
                    color: PdfColors.grey700,
                  ),
                ),
              ),
            ),
          );
        } else if (spans.isNotEmpty) {
          widgets.add(pw.RichText(text: pw.TextSpan(children: spans)));
        }
      } else if (node is quill.Block) {
        for (final line in node.children) {
          if (line is quill.Line) {
            for (final child in line.children) {
              if (child is quill.Embed && child.value.type == 'image') {
                final imageSource = child.value.data.toString();
                final pdfImage = await _fetchPdfImage(imageSource);
                if (pdfImage != null) {
                  widgets.add(
                    pw.Container(
                      alignment: pw.Alignment.center,
                      margin: const pw.EdgeInsets.symmetric(vertical: 8),
                      child: pw.Image(pdfImage, height: 300),
                    ),
                  );
                }
              }
            }
          }
        }
      }
    }

    pdfDoc.addPage(
      pw.MultiPage(
        pageFormat: format,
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
      await Printing.sharePdf(bytes: pdfBytes, filename: '$safeTitle.pdf');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fehler beim PDF-Export: $e')));
      }
    }
  }
}

// --- EIGENE CHECKBOX FÜR DEN EDITOR ---
class _CustomCheckboxBuilder extends quill.QuillCheckboxBuilder {
  final double fontSizeMultiplier;
  final Color textColor;

  _CustomCheckboxBuilder({
    required this.fontSizeMultiplier,
    required this.textColor,
  });

  @override
  Widget build({
    required BuildContext context,
    required bool isChecked,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 4.0,
      ), // Schafft physischen Platz für die vergrößerte Checkbox
      child: Transform.scale(
        scale:
            fontSizeMultiplier *
            1.2, // Macht die Checkbox von Haus aus etwas größer
        child: Checkbox(
          value: isChecked,
          onChanged: (val) {
            if (val != null) onChanged(val);
          },
          shape: const CircleBorder(),
          activeColor: Colors.amber,
          side: BorderSide(color: textColor.withValues(alpha: 0.5), width: 1.5),
        ),
      ),
    );
  }
}

// --- EIGENER IMAGE EMBED BUILDER FÜR DEN EDITOR ---
class CustomImageEmbedBuilder extends quill.EmbedBuilder {
  final QuillEditorImageEmbedConfig config;

  CustomImageEmbedBuilder({required this.config});

  @override
  String get key => quill.BlockEmbed.imageType;

  @override
  bool get expanded => false;

  Map<String, String> _parseCssString(String cssString) {
    final result = <String, String>{};
    final declarations = cssString.split(';');
    for (final declaration in declarations) {
      final parts = declaration.split(':');
      if (parts.length == 2) {
        final property = parts[0].trim();
        final value = parts[1].trim();
        result[property] = value;
      }
    }
    return result;
  }

  Alignment _getAlignment(String alignmentStr) {
    switch (alignmentStr) {
      case 'topLeft':
        return Alignment.topLeft;
      case 'topRight':
        return Alignment.topRight;
      case 'center':
      default:
        return Alignment.center;
    }
  }

  ImageProvider _getImageProvider(String source) {
    if (source.startsWith('http://') || source.startsWith('https://') || source.startsWith('blob:') || source.startsWith('data:')) {
      if (source.startsWith('data:')) {
        final cleanSource = source.contains('base64,') ? source.split('base64,')[1] : source;
        return MemoryImage(base64.decode(cleanSource));
      }
      return NetworkImage(source);
    } else if (!kIsWeb && (source.startsWith('/') || source.contains(':\\') || source.contains(':/'))) {
      return FileImage(File(source));
    } else {
      try {
        final cleanSource = source.contains('base64,') ? source.split('base64,')[1] : source;
        return MemoryImage(base64.decode(cleanSource));
      } catch (e) {
        if (kIsWeb) return NetworkImage(source);
        return FileImage(File(source));
      }
    }
  }

  @override
  Widget build(
    BuildContext context,
    quill.EmbedContext embedContext,
  ) {
    final imageSource = embedContext.node.value.data.toString();
    final styleAttr = embedContext.node.style.attributes['style']?.value?.toString() ?? '';
    final styles = _parseCssString(styleAttr);
    
    final widthVal = styles['width'] ?? embedContext.node.style.attributes['width']?.value?.toString() ?? '';
    final cleanWidth = widthVal.replaceAll('px', '').trim();
    final double? width = double.tryParse(cleanWidth);
    
    final alignmentStr = styles['alignment'] ?? 'center';
    final alignment = _getAlignment(alignmentStr);

    final imageWidget = Image(
      image: _getImageProvider(imageSource),
      width: width,
      fit: BoxFit.contain,
    );

    return Container(
      width: double.infinity,
      alignment: alignment,
      child: GestureDetector(
        onTap: () {
          final onImageClicked = config.onImageClicked;
          if (onImageClicked != null) {
            onImageClicked(imageSource);
          }
        },
        child: imageWidget,
      ),
    );
  }
}

