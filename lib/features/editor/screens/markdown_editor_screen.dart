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
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import '../widgets/image_crop_dialog.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';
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
  late TextEditingController _textController;
  late TextEditingController _titleController;
  ViewMode _currentMode = ViewMode.split;
  DateTime? _reminderAt;
  bool _movedToTrash = false;
  Timer? _autoSaveTimer;
  bool _isSaving = false;
  bool _justSaved = false;

  @override
  void initState() {
    super.initState();
    _textController = _MarkdownSyntaxController(text: widget.note.markdownText);
    _titleController = TextEditingController(text: widget.note.title);
    _reminderAt = widget.note.reminderAt;
    _titleController.addListener(_onContentChanged);
    _textController.addListener(_onContentChanged);
  }

  void _onContentChanged() {
    if (_movedToTrash) return;
    if (mounted) {
      setState(() {
        _justSaved = false;
      });
    }
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(seconds: 2), () {
      _saveNote(fromAutoSave: true);
    });
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _titleController.removeListener(_onContentChanged);
    _textController.removeListener(_onContentChanged);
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
      setState(() => _isSaving = true);
    }

    widget.note.title = title.isEmpty ? 'Unbenannte Notiz' : title;
    widget.note.markdownText = _textController.text;
    widget.note.updatedAt = DateTime.now();
    widget.note.reminderAt = _reminderAt;
    await _databaseService.saveNote(widget.note);

    if (fromAutoSave && mounted) {
      setState(() {
        _isSaving = false;
        _justSaved = true;
      });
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

      _insertText('![Bild]($imagePath)', '');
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
          title: TextField(
            controller: _titleController,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
            decoration: InputDecoration(
              hintText: 'Titel',
              hintStyle: TextStyle(color: textColor.withValues(alpha: 0.6)),
              border: InputBorder.none,
            ),
          ),
          actions: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Erinnerung',
              icon: Icon(
                _reminderAt != null ? Icons.alarm_on : Icons.alarm_add,
                color: _reminderAt != null ? Colors.amber : textColor,
              ),
              onPressed: _pickReminder,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Hintergrund & Farbe',
              icon: Icon(Icons.palette_outlined, color: textColor),
              onPressed: _showColorPicker,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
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
                width: 8,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              tooltip: 'Bild einfügen',
              onPressed: _pickAndInsertImage,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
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
                  case 'print_source':
                    _printSource();
                    break;
                  case 'print_preview':
                    _printPreview();
                    break;
                  case 'insert_image':
                    _pickAndInsertImage();
                    break;
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'export_html',
                  child: Text('Export als HTML'),
                ),
                const PopupMenuItem<String>(
                  value: 'export_pdf',
                  child: Text('Export als PDF'),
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
            // Eine erweiterte Markdown-Toolbar
            if (_currentMode != ViewMode.preview)
              Container(
                color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.05),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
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
                        tooltip: 'Bild einfügen',
                        icon: Icon(Icons.add_photo_alternate_outlined, color: textColor),
                        onPressed: _pickAndInsertImage,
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
                child: Row(
                  children: [
                    if (_currentMode != ViewMode.preview)
                      Expanded(
                        child: TextField(
                          controller: _textController,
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
                        child: Markdown(
                          data: _textController.text,
                          selectable: true,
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
              ),
            ),
            _buildMarkdownStatusBar(textColor),
          ],
        ),
      ),
    );
  }

  void _insertText(String prefix, String suffix) {
    final text = _textController.text;
    final selection = _textController.selection;
    if (!selection.isValid) return;

    final newText = text.replaceRange(
      selection.start,
      selection.end,
      '$prefix${text.substring(selection.start, selection.end)}$suffix',
    );

    _textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: selection.start + prefix.length,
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
    final text = _textController.text.trim();
    final words = text.isEmpty
        ? 0
        : text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final chars = text.length;
    final statusText = _isSaving
        ? 'Speichert…'
        : _justSaved
            ? 'Gespeichert'
            : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: textColor.withValues(alpha: 0.12)),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '$words ${words == 1 ? 'Wort' : 'Wörter'} · $chars Zeichen',
            style: TextStyle(
              fontSize: 11,
              color: textColor.withValues(alpha: 0.6),
            ),
          ),
          if (statusText.isNotEmpty)
            Text(
              statusText,
              style: TextStyle(
                fontSize: 11,
                color: textColor.withValues(alpha: 0.6),
              ),
            ),
        ],
      ),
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
    final pdfDoc = pw.Document();
    final List<pw.Widget> widgets = [];
    final title = _titleController.text.trim().isEmpty
        ? 'Notiz'
        : _titleController.text.trim();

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

    final imgRegex = RegExp(r'!\[.*?\]\((.*?)\)');
    final lines = _textController.text.split('\n');
    for (final line in lines) {
      final imgMatch = imgRegex.firstMatch(line);
      if (imgMatch != null) {
        final imageSource = imgMatch.group(1);
        if (imageSource != null && imageSource.isNotEmpty) {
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
        continue;
      }

      if (line.startsWith('# ')) {
        widgets.add(
          pw.Header(
            level: 1,
            child: pw.Text(
              line.substring(2),
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
          ),
        );
      } else if (line.startsWith('## ')) {
        widgets.add(
          pw.Header(
            level: 2,
            child: pw.Text(
              line.substring(3),
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
          ),
        );
      } else if (line.startsWith('### ')) {
        widgets.add(
          pw.Header(
            level: 3,
            child: pw.Text(
              line.substring(4),
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
          ),
        );
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        widgets.add(pw.Bullet(text: line.substring(2)));
      } else if (line.startsWith('> ')) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 10),
            child: pw.Container(
              decoration: const pw.BoxDecoration(
                border: pw.Border(left: pw.BorderSide(color: PdfColors.grey, width: 2)),
              ),
              padding: const pw.EdgeInsets.only(left: 10),
              child: pw.Text(
                line.substring(2),
                style: pw.TextStyle(
                  fontStyle: pw.FontStyle.italic,
                  color: PdfColors.grey700,
                ),
              ),
            ),
          ),
        );
      } else {
        if (line.trim().isNotEmpty) {
          widgets.add(pw.Paragraph(text: line));
        } else {
          widgets.add(pw.SizedBox(height: 5));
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

    // Druckt ein unformatiertes Textdokument (Quellcode)
    await Printing.layoutPdf(
      name: '$title (Quellcode)',
      onLayout: (PdfPageFormat format) async {
        final doc = pw.Document();
        doc.addPage(
          pw.MultiPage(
            pageFormat: format,
            build: (pw.Context context) => [pw.Text(_textController.text)],
          ),
        );
        return doc.save();
      },
    );
  }

  Future<void> _exportHtml() async {
    final htmlContent = md.markdownToHtml(
      _textController.text,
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

// --- SYNTAX HIGHLIGHTING CONTROLLER ---
class _MarkdownSyntaxController extends TextEditingController {
  _MarkdownSyntaxController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    List<TextSpan> children = [];
    // Regex-Muster für Überschriften, Fett, Kursiv, Durchgestrichen, Code, Links, Zitate
    final pattern = RegExp(
      r'(^#+ .+$)|(\*\*.*?\*\*)|(\*.*?\*)|(~~.*?~~)|(`.*?`)|(\[.*?\]\(.*?\))|(^> .+$)',
      multiLine: true,
    );

    text.splitMapJoin(
      pattern,
      onMatch: (Match match) {
        TextStyle matchStyle = style ?? const TextStyle();
        if (match[1] != null) {
          // Überschrift
          matchStyle = matchStyle.copyWith(
            color: Colors.blueAccent,
            fontWeight: FontWeight.bold,
          );
        } else if (match[2] != null) {
          // Fett
          matchStyle = matchStyle.copyWith(
            fontWeight: FontWeight.bold,
            color: Colors.orangeAccent,
          );
        } else if (match[3] != null) {
          // Kursiv
          matchStyle = matchStyle.copyWith(
            fontStyle: FontStyle.italic,
            color: Colors.greenAccent,
          );
        } else if (match[4] != null) {
          // Durchgestrichen
          matchStyle = matchStyle.copyWith(
            decoration: TextDecoration.lineThrough,
            color: Colors.grey,
          );
        } else if (match[5] != null) {
          // Code
          matchStyle = matchStyle.copyWith(
            fontFamily: 'monospace',
            color: Colors.redAccent,
            backgroundColor: Colors.grey.withValues(alpha: 0.2),
          );
        } else if (match[6] != null) {
          // Link
          matchStyle = matchStyle.copyWith(
            color: Colors.lightBlue,
            decoration: TextDecoration.underline,
          );
        } else if (match[7] != null) {
          // Zitatblock
          matchStyle = matchStyle.copyWith(
            color: Colors.teal,
            fontStyle: FontStyle.italic,
          );
        }
        children.add(TextSpan(text: match[0], style: matchStyle));
        return '';
      },
      onNonMatch: (String text) {
        children.add(TextSpan(text: text, style: style));
        return '';
      },
    );
    return TextSpan(style: style, children: children);
  }
}
