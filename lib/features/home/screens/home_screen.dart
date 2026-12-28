import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/bundled_plans_service.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/markdown_image_store.dart';
import '../../../data/services/pdf_export_helper.dart';
import '../../../data/services/pi_sync_service.dart';
import '../../../data/services/pin_lock_service.dart';
import '../../../data/services/web_file_download.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../editor/screens/editor_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:easy_quill/features/calender/screens/calendar_screen.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import '../../trash/screens/trash_screen.dart';
import '../../archive/screens/archive_screen.dart';
import '../../tags/screens/tags_screen.dart';
import '../widgets/screens/widget_style_screen.dart';
import '../../editor/screens/markdown_editor_screen.dart';
import '../../help/screens/help_screen.dart';
import '../../help/screens/user_manual_screen.dart';
import '../../releases/screens/release_screen.dart';
import '../../about/screens/about_screen.dart';
import '../../settings/screens/android_transfer_screen.dart';
import '../../settings/screens/settings_screen.dart';
import '../../../theme/background_pattern_painter.dart';
import '../widgets/manuals_filesystem_tree.dart';
import '../widgets/note_search_delegate.dart';

enum NoteSortMode {
  updatedAtDesc, // Neueste zuerst
  updatedAtAsc, // Älteste zuerst
  createdAtDesc, // Neueste zuerst
  createdAtAsc, // Älteste zuerst
  titleAsc, // A-Z
  titleDesc, // Z-A
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _storiesCategory = 'Geschichten';
  static const String _manualsCategory = 'Benutzeranleitungen';
  static const List<String> _storyLinks = ['Zoe', 'Jil'];

  final DatabaseService _databaseService = DatabaseService();
  bool _isGridView = true; // Status für die aktuelle Ansicht

  // Speichert synchron gelöschte IDs, um den Dismissible-Error abzufangen, bis der Datenbank-Stream nachlädt
  final Set<int> _localDeletedNoteIds = {};
  bool _isSelectionMode = false;
  final Set<int> _selectedNoteIds = {};
  List<NoteModel> _latestVisibleNotes = [];
  int _selectedCategoryIndex = 0;
  String? _selectedStoryLink;
  String? _selectedManualSubfolder;
  double _manualsSidebarWidth = 260.0;
  double _manualsSidebarHeight = 190.0;
  bool _isDraggingManualsDivider = false;
  List<String> _categories = [
    'Alle',
    _storiesCategory,
    _manualsCategory,
    'Privatleben',
    'Einkaufen',
  ];
  String _storagePath = '';
  NoteSortMode _sortMode = NoteSortMode.updatedAtDesc;
  String _dateFormat = 'DD.MM.YYYY';

  late Stream<List<NoteModel>> _notesStream;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _loadStoragePath();
    _seedBundledPlans();
    _notesStream = _databaseService.listenToNotes();
  }

  Future<void> _seedBundledPlans() async {
    try {
      await BundledPlansService.seedIfNeeded();
    } catch (_) {}
  }

  List<String> _buildCategoriesList(List<String>? savedCategories) {
    final base = List<String>.from(
      savedCategories ?? const ['Privatleben', 'Einkaufen'],
    );
    base.remove('Alle');
    base.remove(_storiesCategory);
    base.remove(_manualsCategory);
    return ['Alle', _storiesCategory, _manualsCategory, ...base];
  }

  bool get _isStoriesSelected =>
      _selectedCategoryIndex >= 0 &&
      _selectedCategoryIndex < _categories.length &&
      _categories[_selectedCategoryIndex] == _storiesCategory;

  bool get _isManualsSelected =>
      _selectedCategoryIndex >= 0 &&
      _selectedCategoryIndex < _categories.length &&
      _categories[_selectedCategoryIndex] == _manualsCategory;

  void _openNoteInEditor(NoteModel note) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => note.isMarkdown
            ? MarkdownEditorScreen(note: note)
            : EditorScreen(note: note),
      ),
    ).then((_) => _loadCategories());
  }

  void _openLocalManualFile(String fileName, String content) {
    final cleanTitle = fileName.replaceFirst(
      RegExp(r'\.(md|markdown|txt)$', caseSensitive: false),
      '',
    );
    final newNote = NoteModel(
      title: cleanTitle.isEmpty ? fileName : cleanTitle,
      contentJson: '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isMarkdown: true,
      markdownText: content,
      tags: _selectedManualSubfolder != null
          ? [
              _manualsCategory,
              '$kManualFolderTagPrefix$_selectedManualSubfolder',
            ]
          : [_manualsCategory],
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MarkdownEditorScreen(note: newNote),
      ),
    ).then((_) => _loadCategories());
  }

  List<String> _initialTagsForNewNote() {
    if (_selectedCategoryIndex == 0) return [];
    final selectedCat = _categories[_selectedCategoryIndex];
    if (selectedCat == _storiesCategory && _selectedStoryLink != null) {
      return [_storiesCategory, _selectedStoryLink!];
    }
    if (selectedCat == _manualsCategory && _selectedManualSubfolder != null) {
      return [
        _manualsCategory,
        '$kManualFolderTagPrefix$_selectedManualSubfolder',
      ];
    }
    return [selectedCat];
  }

  Future<void> _moveManualNoteToFolder(
    NoteModel note,
    String targetFolder,
  ) async {
    final updatedTags = note.tags
        .where((t) => !t.startsWith(kManualFolderTagPrefix))
        .toList();
    if (!updatedTags.contains(_manualsCategory)) {
      updatedTags.add(_manualsCategory);
    }
    updatedTags.add('$kManualFolderTagPrefix$targetFolder');
    note.tags = updatedTags;
    note.updatedAt = DateTime.now();
    await _databaseService.saveNote(note);
  }

  Future<void> _toggleManualFavorite(NoteModel note) async {
    note.isPinned = !note.isPinned;
    note.updatedAt = DateTime.now();
    await _databaseService.saveNote(note);
  }

  bool _noteMatchesStoryName(NoteModel note, String name) {
    final lowerName = name.toLowerCase();
    final lowerTags = note.tags.map((t) => t.toLowerCase()).toSet();

    // Wenn explizit Zoe oder Jil als Tag zugewiesen wurde, hat diese Zuweisung Vorrang
    // (damit man bestehende Geschichten sauber zwischen Zoe und Jil umhängen kann).
    final hasExplicitPersonTag = _storyLinks.any(
      (person) => lowerTags.contains(person.toLowerCase()),
    );
    if (hasExplicitPersonTag) {
      return lowerTags.contains(lowerName);
    }

    final pattern = RegExp(
      r'\b' + RegExp.escape(name) + r's?\b',
      caseSensitive: false,
    );
    if (pattern.hasMatch(note.title)) return true;
    if (note.isMarkdown && pattern.hasMatch(note.markdownText)) return true;
    if (!note.isMarkdown && pattern.hasMatch(note.contentJson)) return true;
    return false;
  }

  bool _matchesCategoryFilter(NoteModel note) {
    if (_selectedCategoryIndex == 0) return true;
    final selectedCat = _categories[_selectedCategoryIndex];
    if (selectedCat == _storiesCategory) {
      if (_selectedStoryLink != null) {
        return _noteMatchesStoryName(note, _selectedStoryLink!);
      }
      final tagsLower = note.tags.map((t) => t.toLowerCase()).toSet();
      if (tagsLower.contains(_storiesCategory.toLowerCase()) ||
          tagsLower.contains('geschichte') ||
          _storyLinks.any((name) => _noteMatchesStoryName(note, name))) {
        return true;
      }
      final titleAndSnippet =
          '${note.title} ${note.isMarkdown ? note.markdownText.substring(0, note.markdownText.length.clamp(0, 260)) : ''}'
              .toLowerCase();
      return titleAndSnippet.contains('geschichte') ||
          titleAndSnippet.contains('gute-nacht') ||
          titleAndSnippet.contains('gute nacht') ||
          titleAndSnippet.contains('abenteuer') ||
          titleAndSnippet.contains('märchen');
    }
    if (selectedCat == _manualsCategory) {
      final tagsLower = note.tags.map((t) => t.toLowerCase()).toSet();
      if (tagsLower.contains(_manualsCategory.toLowerCase()) ||
          tagsLower.contains('benutzeranleitung') ||
          tagsLower.contains('anleitung') ||
          tagsLower.contains('anleitungen') ||
          tagsLower.contains('handbuch')) {
        return true;
      }
      final titleLower = note.title.toLowerCase();
      return titleLower.contains('anleitung') ||
          titleLower.contains('handbuch') ||
          titleLower.contains('installation');
    }
    return note.tags.contains(selectedCat);
  }

  Future<void> _loadStoragePath() async {
    try {
      final path = await DatabaseService.getStoragePath();
      if (!mounted) return;
      setState(() {
        _storagePath = path;
      });
    } catch (_) {}
  }

  // Lädt alle gespeicherten Einstellungen gebündelt beim Start
  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final savedIndex = prefs.getInt('sortMode') ?? 0;
    final savedCategories = prefs.getStringList('user_categories');
    final newCategories = _buildCategoriesList(savedCategories);
    setState(() {
      _isGridView = prefs.getBool('isGridView') ?? true;
      _dateFormat = prefs.getString('dateFormat') ?? 'DD.MM.YYYY';
      _manualsSidebarWidth =
          (prefs.getDouble('manuals_sidebar_width') ?? 260.0).clamp(180.0, 520.0);
      _sortMode = savedIndex >= 0 && savedIndex < NoteSortMode.values.length
          ? NoteSortMode.values[savedIndex]
          : NoteSortMode.updatedAtDesc;
      _categories = newCategories;
      if (_selectedCategoryIndex >= _categories.length) {
        _selectedCategoryIndex = 0;
        _selectedStoryLink = null;
      }
    });
  }

  // Lädt die gespeicherte Ansicht beim Start der App
  Future<void> _loadViewPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isGridView = prefs.getBool('isGridView') ?? true; // Standard: true
    });
  }

  // Lädt das gewählte Datumsformat
  Future<void> _loadDateFormatPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _dateFormat = prefs.getString('dateFormat') ?? 'DD.MM.YYYY';
    });
  }

  String _formatCardDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final year = dt.year.toString();
    switch (_dateFormat) {
      case 'YYYY-MM-DD':
        return '$year-$month-$day';
      case 'MM/DD/YYYY':
        return '$month/$day/$year';
      case 'DD.MM.YYYY':
      default:
        return '$day.$month.$year';
    }
  }

  String _extractCardAuthor(NoteModel note) {
    for (final tag in note.tags) {
      if (tag.startsWith('author:')) {
        return tag.substring('author:'.length).trim();
      }
    }
    return '';
  }

  String _formatReminderDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final year = dt.year.toString();
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');

    switch (_dateFormat) {
      case 'YYYY-MM-DD':
        return '$year-$month-$day $hour:$minute';
      case 'MM/DD/YYYY':
        return '$month/$day/$year $hour:$minute';
      case 'DD.MM.YYYY':
      default:
        return '$day.$month.$year $hour:$minute';
    }
  }

  // Lädt die gespeicherte Sortierung
  Future<void> _loadSortPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final savedIndex = prefs.getInt('sortMode') ?? 0;
    setState(() {
      _sortMode = savedIndex >= 0 && savedIndex < NoteSortMode.values.length
          ? NoteSortMode.values[savedIndex]
          : NoteSortMode.updatedAtDesc;
    });
  }

  // Lädt die Kategorien aus dem Speicher
  Future<void> _loadCategories() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final savedCategories = prefs.getStringList('user_categories');
    final updatedCategories = _buildCategoriesList(savedCategories);
    setState(() {
      _categories = updatedCategories;
      if (_selectedCategoryIndex >= _categories.length) {
        _selectedCategoryIndex = 0;
        _selectedStoryLink = null;
      }
    });
  }

  // Speichert die Ansicht dauerhaft auf dem Gerät
  Future<void> _saveViewPreference(bool isGrid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isGridView', isGrid);
  }

  // Speichert die Sortierung dauerhaft auf dem Gerät
  Future<void> _saveSortPreference(NoteSortMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sortMode', mode.index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
              ),
              child: Text(
                'EasyQuill',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month_outlined),
              title: const Text('Kalender'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const CalendarScreen(),
                  ),
                ).then((_) => _loadCategories());
              },
            ),
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Erinnerung'),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Funktion "Erinnerung" folgt bald.'),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.label_outline),
              title: const Text('Tags'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const TagsScreen()),
                ).then(
                  (_) => _loadCategories(),
                ); // Chips auf dem HomeScreen aktualisieren
              },
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('Archivieren'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ArchiveScreen(),
                  ),
                ).then((_) => _loadCategories());
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Papierkorb'),
              onTap: () {
                Navigator.pop(context); // Drawer schließen
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const TrashScreen()),
                ).then((_) => _loadCategories());
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.sync_alt),
              title: const Text('Android ↔ WebApp kopieren'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const AndroidTransferScreen(),
                  ),
                ).then((_) => _loadCategories());
              },
            ),
            ListTile(
              leading: const Icon(Icons.widgets_outlined),
              title: const Text('Widget'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const WidgetStyleScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.help_outline),
              title: const Text('Hilfe-Center'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const HelpScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Benutzerhandbuch'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const UserManualScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.new_releases_outlined),
              title: const Text('Releases & Neuerungen'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ReleaseScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Einstellungen'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                ).then((_) {
                  _loadViewPreference();
                  _loadSortPreference();
                  _loadDateFormatPreference();
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Über mich'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AboutScreen()),
                );
              },
            ),
            if (!kIsWeb) ...[
              const Divider(),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.exit_to_app, color: Colors.redAccent),
                title: const Text(
                  'App beenden',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('App beenden?'),
                      content: const Text(
                        'Möchtest du die App wirklich schließen?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Abbrechen'),
                        ),
                        TextButton(
                          onPressed: () {
                            if (kIsWeb) {
                              Navigator.pop(context);
                            } else if (Platform.isAndroid || Platform.isIOS) {
                              SystemNavigator.pop();
                            } else {
                              exit(0);
                            }
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.red,
                          ),
                          child: const Text('Beenden'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
      appBar: _isSelectionMode
          ? _buildSelectionAppBar()
          : AppBar(
              title: const Text(
                'EasyQuill',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              elevation: 0,
              actions: [
                IconButton(
                  key: const Key('home_quick_pi_sync_button'),
                  icon: const Icon(Icons.cloud_sync_outlined),
                  tooltip: 'Raspberry-Pi-Sync',
                  onPressed: _showQuickPiSyncDialog,
                ),
                IconButton(
                  icon: const Icon(Icons.checklist_rtl),
                  tooltip: 'Mehrfachauswahl',
                  onPressed: () {
                    setState(() {
                      _isSelectionMode = true;
                      _selectedNoteIds.clear();
                    });
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.calendar_month),
                  tooltip: 'Kalender',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const CalendarScreen(),
                      ),
                    ).then((_) => _loadCategories());
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: 'Suchen',
                  onPressed: () async {
                    final allNotes = await _databaseService.getAllNotes();
                    if (context.mounted) {
                      showSearch(
                        context: context,
                        delegate: NoteSearchDelegate(
                          allNotes
                              .where((n) => !n.isDeleted && !n.isArchived)
                              .toList(),
                        ),
                      );
                    }
                  },
                ),
                PopupMenuButton<dynamic>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (value) {
                    if (value is bool) {
                      setState(() {
                        _isGridView = value;
                      });
                      _saveViewPreference(value);
                    } else if (value == 'show_sort_dialog') {
                      _showSortDialog();
                    } else if (value == 'import_files') {
                      _importFiles();
                    } else if (value == 'import_clipboard_md') {
                      _importMarkdownFromClipboard();
                    } else if (value == 'export_json') {
                      _exportAllNotesAsJson();
                    } else if (value == 'import_json') {
                      _importNotesFromJsonFile();
                    }
                  },
                  itemBuilder: (context) => <PopupMenuEntry<dynamic>>[
                    if (_isGridView)
                      const PopupMenuItem<dynamic>(
                        value: false,
                        child: Row(
                          children: [
                            Icon(Icons.view_agenda_outlined),
                            SizedBox(width: 12),
                            Text('Listenansicht'),
                          ],
                        ),
                      )
                    else
                      const PopupMenuItem<dynamic>(
                        value: true,
                        child: Row(
                          children: [
                            Icon(Icons.grid_view_outlined),
                            SizedBox(width: 12),
                            Text('Rasteransicht'),
                          ],
                        ),
                      ),
                    const PopupMenuDivider(),
                    const PopupMenuItem<dynamic>(
                      value: 'show_sort_dialog',
                      child: Row(
                        children: [
                          Icon(Icons.sort),
                          SizedBox(width: 12),
                          Text('Sortieren...'),
                        ],
                      ),
                    ),
                    const PopupMenuItem<dynamic>(
                      value: 'import_files',
                      child: Row(
                        children: [
                          Icon(Icons.file_upload_outlined),
                          SizedBox(width: 12),
                          Text('Dateien importieren (.txt/.md)'),
                        ],
                      ),
                    ),
                    const PopupMenuItem<dynamic>(
                      value: 'import_clipboard_md',
                      child: Row(
                        children: [
                          Icon(Icons.content_paste_go),
                          SizedBox(width: 12),
                          Text('Markdown aus Zwischenablage'),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem<dynamic>(
                      value: 'export_json',
                      child: Row(
                        children: [
                          Icon(Icons.download_outlined),
                          SizedBox(width: 12),
                          Text('Als JSON exportieren'),
                        ],
                      ),
                    ),
                    const PopupMenuItem<dynamic>(
                      value: 'import_json',
                      child: Row(
                        children: [
                          Icon(Icons.upload_file_outlined),
                          SizedBox(width: 12),
                          Text('Aus JSON importieren'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
      // Kategorien-Leiste und StreamBuilder
      body: Column(
        children: [
          _buildCategoryList(),
          if (_isStoriesSelected) _buildStoriesSubBar(),
          Expanded(
            child: StreamBuilder<List<NoteModel>>(
              stream: _notesStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final List<NoteModel> allNotes = (snapshot.data ?? [])
                    .where(
                      (n) =>
                          !n.isDeleted &&
                          !n.isArchived &&
                          !_localDeletedNoteIds.contains(n.id),
                    )
                    .toList();

                // 1. Notizen nach gewählter Kategorie filtern und Liste kopieren
                final baseFilteredNotes = allNotes
                    .where(_matchesCategoryFilter)
                    .toList();
                final notes =
                    (_isManualsSelected && _selectedManualSubfolder != null)
                    ? baseFilteredNotes
                          .where(
                            (n) =>
                                resolveManualSubfolder(n) ==
                                _selectedManualSubfolder,
                          )
                          .toList()
                    : baseFilteredNotes;

                // 2. Notizen sortieren
                notes.sort((a, b) {
                  // Angepinnte Notizen bleiben immer oben!
                  if (a.isPinned != b.isPinned) {
                    return a.isPinned ? -1 : 1;
                  }

                  switch (_sortMode) {
                    case NoteSortMode.updatedAtDesc:
                      return b.updatedAt.compareTo(a.updatedAt);
                    case NoteSortMode.updatedAtAsc:
                      return a.updatedAt.compareTo(b.updatedAt);
                    case NoteSortMode.createdAtDesc:
                      return b.createdAt.compareTo(a.createdAt);
                    case NoteSortMode.createdAtAsc:
                      return a.createdAt.compareTo(b.createdAt);
                    case NoteSortMode.titleAsc:
                      return a.title.toLowerCase().compareTo(
                        b.title.toLowerCase(),
                      );
                    case NoteSortMode.titleDesc:
                      return b.title.toLowerCase().compareTo(
                        a.title.toLowerCase(),
                      );
                  }
                });

                _latestVisibleNotes = notes;

                final Widget notesContent = notes.isEmpty
                    ? Center(
                        child: Text(
                          _selectedCategoryIndex == 0
                              ? 'Keine Notizen vorhanden.\nTippe auf das +, um eine zu erstellen!'
                              : _isStoriesSelected && _selectedStoryLink != null
                              ? 'Keine Geschichten für $_selectedStoryLink vorhanden.\nTippe auf +, um eine neue Geschichte zu starten!'
                              : 'Keine Notizen in dieser Kategorie.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 16,
                          ),
                        ),
                      )
                    : _isGridView
                    ? MasonryGridView.count(
                        padding: const EdgeInsets.all(12),
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        itemCount: notes.length,
                        itemBuilder: (context, index) {
                          final note = notes[index];
                          return _buildNoteCard(note);
                        },
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: notes.length,
                        itemBuilder: (context, index) {
                          final note = notes[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10.0),
                            child: Dismissible(
                              key: ValueKey(note.id),
                              direction: DismissDirection
                                  .horizontal, // Wischen in beide Richtungen
                              background: Container(
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.only(left: 20),
                                decoration: BoxDecoration(
                                  color: Colors.blue,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.edit,
                                  color: Colors.white,
                                ),
                              ),
                              secondaryBackground: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                decoration: BoxDecoration(
                                  color: Colors.red,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.delete,
                                  color: Colors.white,
                                ),
                              ),
                              confirmDismiss: (direction) async {
                                if (direction == DismissDirection.startToEnd) {
                                  _openNoteInEditor(note);
                                  return false; // Kachel schnappt zurück
                                }
                                return await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('In den Papierkorb?'),
                                    content: const Text(
                                      'Möchtest du diese Notiz in den Papierkorb verschieben?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('Abbrechen'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text(
                                          'Verschieben',
                                          style: TextStyle(color: Colors.red),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              onDismissed: (direction) {
                                setState(() {
                                  _localDeletedNoteIds.add(note.id);
                                });
                                note.isDeleted = true;
                                _databaseService.saveNote(note);
                              },
                              child: _buildNoteCard(note),
                            ),
                          );
                        },
                      );

                if (!_isManualsSelected) {
                  return notesContent;
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final treeWidget = ManualsFilesystemTree(
                      manualNotes: baseFilteredNotes,
                      selectedSubfolder: _selectedManualSubfolder,
                      onSelectSubfolder: (folder) {
                        setState(() {
                          _selectedManualSubfolder = folder;
                        });
                      },
                      onOpenNote: _openNoteInEditor,
                      onToggleFavorite: _toggleManualFavorite,
                      onMoveNoteToFolder: _moveManualNoteToFolder,
                      onOpenLocalFile: _openLocalManualFile,
                    );
                    if (constraints.maxWidth >= 600) {
                      final maxSidebarWidth =
                          (constraints.maxWidth * 0.6).clamp(220.0, 560.0);
                      final effectiveWidth = _manualsSidebarWidth.clamp(
                        180.0,
                        maxSidebarWidth,
                      );
                      final colorScheme = Theme.of(context).colorScheme;
                      return Row(
                        children: [
                          SizedBox(
                            key: const Key('manuals_sidebar_container'),
                            width: effectiveWidth,
                            child: treeWidget,
                          ),
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: GestureDetector(
                              key: const Key('manuals_sidebar_divider'),
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragStart: (_) {
                                setState(
                                  () => _isDraggingManualsDivider = true,
                                );
                              },
                              onHorizontalDragUpdate: (details) {
                                setState(() {
                                  _manualsSidebarWidth =
                                      (_manualsSidebarWidth + details.delta.dx)
                                          .clamp(180.0, maxSidebarWidth);
                                });
                              },
                              onHorizontalDragEnd: (_) async {
                                setState(
                                  () => _isDraggingManualsDivider = false,
                                );
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setDouble(
                                  'manuals_sidebar_width',
                                  _manualsSidebarWidth,
                                );
                              },
                              onDoubleTap: () async {
                                setState(() => _manualsSidebarWidth = 260.0);
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setDouble(
                                  'manuals_sidebar_width',
                                  260.0,
                                );
                              },
                              child: Tooltip(
                                message:
                                    'Ziehen zum Verstellen (Doppelklick: Standardbreite)',
                                child: Container(
                                  width: 8,
                                  color: _isDraggingManualsDivider
                                      ? colorScheme.primary.withValues(
                                          alpha: 0.12,
                                        )
                                      : Colors.transparent,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      VerticalDivider(
                                        width: 1,
                                        thickness: _isDraggingManualsDivider
                                            ? 2
                                            : 1,
                                        color: _isDraggingManualsDivider
                                            ? colorScheme.primary
                                            : Theme.of(context).dividerColor,
                                      ),
                                      Container(
                                        width: 4,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: _isDraggingManualsDivider
                                              ? colorScheme.primary
                                              : colorScheme.outlineVariant,
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(child: notesContent),
                        ],
                      );
                    }
                    final maxHeight = (constraints.maxHeight * 0.6).clamp(
                      140.0,
                      360.0,
                    );
                    final effectiveHeight = _manualsSidebarHeight.clamp(
                      120.0,
                      maxHeight,
                    );
                    final colorScheme = Theme.of(context).colorScheme;
                    return Column(
                      children: [
                        SizedBox(height: effectiveHeight, child: treeWidget),
                        MouseRegion(
                          cursor: SystemMouseCursors.resizeRow,
                          child: GestureDetector(
                            key: const Key('manuals_sidebar_divider'),
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragUpdate: (details) {
                              setState(() {
                                _manualsSidebarHeight =
                                    (_manualsSidebarHeight + details.delta.dy)
                                        .clamp(120.0, maxHeight);
                              });
                            },
                            child: Container(
                              height: 10,
                              alignment: Alignment.center,
                              child: Container(
                                width: 40,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: colorScheme.outlineVariant,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(child: notesContent),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          _buildStorageFooter(),
        ],
      ),
      // Der schwebende Plus-Button zum Erstellen einer neuen Notiz
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final prefs = await SharedPreferences.getInstance();
          final defaultEditor = prefs.getString('defaultEditor') ?? 'ask';

          if (!context.mounted) return;

          if (defaultEditor == 'quill') {
            _openQuillEditor();
          } else if (defaultEditor == 'markdown') {
            _openMarkdownEditor();
          } else {
            _showNewNoteOptions(context);
          }
        },
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }

  // Öffnet das Menü zur Auswahl des Editor-Typs
  void _showNewNoteOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text(
                  'Neue Notiz erstellen',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.edit_note,
                  color: Colors.amber,
                  size: 28,
                ),
                title: const Text('Standard Notiz (Rich-Text)'),
                subtitle: const Text('Mit Bildern, Listen und Formatierungen'),
                onTap: () {
                  Navigator.pop(context);
                  _openQuillEditor();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.code,
                  color: Colors.blueAccent,
                  size: 28,
                ),
                title: const Text('Markdown Notiz'),
                subtitle: const Text(
                  'Für Entwickler und ablenkungsfreies Schreiben',
                ),
                onTap: () {
                  Navigator.pop(context);
                  _openMarkdownEditor();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.content_paste_go,
                  color: Colors.teal,
                  size: 28,
                ),
                title: const Text('Markdown aus Zwischenablage'),
                subtitle: const Text(
                  'Kopierten Chat oder Markdown-Text direkt als Notiz öffnen',
                ),
                onTap: () {
                  Navigator.pop(context);
                  _importMarkdownFromClipboard();
                },
              ),
              const Divider(height: 16),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Aus Vorlage erstellen',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 8.0,
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.checklist, size: 18),
                      label: const Text('Checkliste'),
                      onPressed: () {
                        Navigator.pop(context);
                        _openTemplateNote(
                          title: 'Checkliste',
                          markdown:
                              '# Checkliste\n\n- [ ] Aufgabe 1\n- [ ] Aufgabe 2\n- [ ] Aufgabe 3\n',
                        );
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.groups_outlined, size: 18),
                      label: const Text('Meeting'),
                      onPressed: () {
                        Navigator.pop(context);
                        final now = DateTime.now();
                        final dateStr =
                            '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
                        _openTemplateNote(
                          title: 'Meeting $dateStr',
                          markdown:
                              '# Meeting-Protokoll ($dateStr)\n\n**Teilnehmer:** \n\n## Agenda\n- \n\n## Beschlüsse & To-Dos\n- [ ] \n',
                        );
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.book_outlined, size: 18),
                      label: const Text('Tagebuch'),
                      onPressed: () {
                        Navigator.pop(context);
                        final now = DateTime.now();
                        final dateStr =
                            '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
                        _openTemplateNote(
                          title: 'Tagebuch $dateStr',
                          markdown:
                              '# $dateStr\n\n## Highlights heute\n- \n\n## Gedanken\n\n\n## Morgen wichtig\n- \n',
                        );
                      },
                    ),
                    ActionChip(
                      key: const Key('template_chip_manual'),
                      avatar: const Icon(Icons.menu_book_outlined, size: 18),
                      label: const Text('Benutzeranleitung'),
                      onPressed: () {
                        Navigator.pop(context);
                        final now = DateTime.now();
                        final dateStr =
                            '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
                        final folderLabel =
                            _selectedManualSubfolder ?? 'Netzwerk & Hardware';
                        _openTemplateNote(
                          title: 'Benutzeranleitung – ',
                          markdown:
                              '# Gerät / Software – Kurztitel\n\n'
                              '**Bereich:** $folderLabel  \n'
                              '**Stand:** $dateStr  \n'
                              '**Modell / Version:** \n\n'
                              '## Voraussetzungen\n- \n\n'
                              '## Schritt-für-Schritt-Anleitung\n'
                              '1. \n'
                              '2. \n'
                              '3. \n\n'
                              '<!-- pagebreak -->\n\n'
                              '## Problemlösung & Tipps\n- **Problem:** \n  **Lösung:** \n',
                          extraTags: [
                            _manualsCategory,
                            '$kManualFolderTagPrefix$folderLabel',
                          ],
                        );
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.rocket_launch_outlined, size: 18),
                      label: const Text('Projekt-Notiz'),
                      onPressed: () {
                        Navigator.pop(context);
                        _openTemplateNote(
                          title: 'Projekt-Notiz',
                          markdown:
                              '# Projektname\n\n## Ziel\n\n\n## Meilensteine\n| Schritt | Status |\n| --- | --- |\n| Planung | Offen |\n| Umsetzung | Offen |\n\n## Notizen\n- \n',
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            ),
          ),
        );
      },
    );
  }

  void _openQuillEditor() {
    final initialTags = _initialTagsForNewNote();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditorScreen(
          initialCategory: initialTags.isNotEmpty ? initialTags.first : null,
          initialTags: initialTags.isNotEmpty ? initialTags : null,
        ),
      ),
    ).then((_) => _loadCategories());
  }

  void _openMarkdownEditor() {
    final newMdNote = NoteModel(
      title: '',
      contentJson: '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isMarkdown: true,
      tags: _initialTagsForNewNote(),
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MarkdownEditorScreen(note: newMdNote),
      ),
    ).then((_) => _loadCategories());
  }

  // Widget für die horizontale Kategorien-Auswahl
  Widget _buildCategoryList() {
    return SizedBox(
      height: 60,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        itemCount: _categories.length,
        itemBuilder: (context, index) {
          final isSelected = _selectedCategoryIndex == index;
          final categoryName = _categories[index];
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ChoiceChip(
              avatar: categoryName == _storiesCategory
                  ? Icon(
                      Icons.auto_stories_outlined,
                      size: 16,
                      color: isSelected
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.primary,
                    )
                  : categoryName == _manualsCategory
                  ? Icon(
                      Icons.menu_book_outlined,
                      size: 16,
                      color: isSelected
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.primary,
                    )
                  : null,
              label: Text(categoryName),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) {
                  setState(() {
                    _selectedCategoryIndex = index;
                    if (categoryName != _storiesCategory) {
                      _selectedStoryLink = null;
                    }
                    if (categoryName != _manualsCategory) {
                      _selectedManualSubfolder = null;
                    }
                  });
                }
              },
              selectedColor: Theme.of(context).colorScheme.primary,
              labelStyle: TextStyle(
                color: isSelected
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.onSurface,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          );
        },
      ),
    );
  }

  // Unter-Leiste für den Reiter "Geschichten" mit direkten Links zu Zoe & Jil
  // sowie Aktions-Buttons (mit Wrap, damit alle Buttons auch auf schmalen Handys sofort sichtbar sind)
  Widget _buildStoriesSubBar() {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('stories_sub_bar'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                Icons.menu_book_outlined,
                size: 16,
                color: colorScheme.primary,
              ),
              _buildStoryLinkPill(
                key: const Key('story_link_all'),
                label: 'Alle Geschichten',
                selected: _selectedStoryLink == null,
                onTap: () {
                  setState(() {
                    _selectedStoryLink = null;
                  });
                },
              ),
              for (final name in _storyLinks)
                _buildStoryLinkPill(
                  key: Key('story_link_$name'),
                  label: name,
                  selected: _selectedStoryLink == name,
                  onTap: () {
                    setState(() {
                      _selectedStoryLink = name;
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ActionChip(
                key: const Key('stories_json_export_button'),
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  Icons.download_outlined,
                  size: 16,
                  color: colorScheme.primary,
                ),
                label: const Text(
                  'JSON exportieren',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                onPressed: _exportStoriesAsJson,
              ),
              ActionChip(
                key: const Key('stories_json_import_button'),
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  Icons.upload_file_outlined,
                  size: 16,
                  color: colorScheme.primary,
                ),
                label: const Text(
                  'JSON importieren',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                onPressed: _importStoriesFromJsonFile,
              ),
              ActionChip(
                key: const Key('stories_ai_prompt_button'),
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  Icons.auto_awesome,
                  size: 16,
                  color: colorScheme.primary,
                ),
                label: const Text(
                  'KI-Prompt & Import',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                onPressed: _showAiStoryImportDialog,
              ),
              ActionChip(
                key: const Key('stories_book_export_button'),
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  Icons.auto_stories_outlined,
                  size: 16,
                  color: colorScheme.primary,
                ),
                label: const Text(
                  'Sammelband (PDF)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                onPressed: _showStoryBookExportDialog,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStoryLinkPill({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return ActionChip(
      key: key,
      visualDensity: VisualDensity.compact,
      avatar: Icon(
        selected ? Icons.bookmark : Icons.bookmark_border,
        size: 16,
        color: selected ? colorScheme.onSecondaryContainer : colorScheme.primary,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.bold : FontWeight.w500,
          color: selected
              ? colorScheme.onSecondaryContainer
              : colorScheme.primary,
          decoration: selected ? TextDecoration.none : TextDecoration.underline,
        ),
      ),
      backgroundColor: selected
          ? colorScheme.secondaryContainer
          : colorScheme.surfaceContainerLow,
      side: BorderSide(
        color: selected
            ? colorScheme.primary
            : colorScheme.outlineVariant,
      ),
      onPressed: onTap,
    );
  }

  // Footer am unteren Rand mit dem Speicherpfad der gespeicherten Dateien
  Widget _buildStorageFooter() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final displayPath =
        _storagePath.isNotEmpty ? _storagePath : 'Wird ermittelt...';

    return SafeArea(
      top: false,
      child: Container(
        key: const Key('storage_path_footer'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 6, 76, 6),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          border: Border(
            top: BorderSide(
              color: theme.dividerColor.withValues(alpha: 0.4),
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.folder_outlined,
              size: 16,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tooltip(
                message: displayPath,
                child: Text(
                  'Speicherort: $displayPath',
                  key: const Key('storage_path_text'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                  ),
                ),
              ),
            ),
            if (_storagePath.isNotEmpty)
              IconButton(
                key: const Key('copy_storage_path_button'),
                icon: const Icon(Icons.copy_rounded, size: 16),
                tooltip: 'Speicherpfad kopieren',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                padding: EdgeInsets.zero,
                color: colorScheme.onSurfaceVariant,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: _storagePath));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Speicherpfad in Zwischenablage kopiert'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // Hilfs-Widget für die einzelne Notiz-Karte
  Widget _buildNoteCard(NoteModel note) {
    // Dark-Mode Erkennung für die Kachel auf dem HomeScreen
    final isDark = Color(note.backgroundColor).computeLuminance() < 0.5;
    final textColor = isDark ? Colors.white : Colors.black87;
    final subtitleColor = isDark ? Colors.white70 : Colors.black54;
    final fontSizeMultiplier = note.fontSizeMultiplier;

    TextStyle getFontStyle() {
      switch (note.fontFamily) {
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

    final baseStyle = getFontStyle();
    final isSelected = _selectedNoteIds.contains(note.id);

    return GestureDetector(
      onTap: () async {
        if (_isSelectionMode) {
          _toggleNoteSelection(note.id);
          return;
        }
        await _openNoteWithLockCheck(note);
      },
      onLongPressStart: (details) {
        if (_isSelectionMode) {
          _toggleNoteSelection(note.id);
          return;
        }
        _showContextMenu(context, details.globalPosition, note);
      },
      child: Card(
        color: Color(note.backgroundColor),
        elevation: isSelected ? 5 : 2,
        clipBehavior: Clip
            .antiAlias, // Wichtig, damit die Linien nicht über die runden Ecken malen
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: isSelected
              ? BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2.5,
                )
              : BorderSide.none,
        ),
        child: CustomPaint(
          painter: BackgroundPatternPainter(
            isLines:
                note.backgroundPattern == 'lines' ||
                (note.backgroundPattern == null &&
                    note.tags.contains('Linien (Schule)')),
            isGrid:
                note.backgroundPattern == 'grid' ||
                (note.backgroundPattern == null &&
                    note.tags.contains('Karos (Mathe)')),
            isDots:
                note.backgroundPattern == 'dots' ||
                (note.backgroundPattern == null &&
                    note.tags.contains('Punkte')),
            isMusic:
                note.backgroundPattern == 'music' ||
                (note.backgroundPattern == null &&
                    note.tags.contains('Notenlinien')),
            isCornell:
                note.backgroundPattern == 'cornell' ||
                (note.backgroundPattern == null &&
                    note.tags.contains('Cornell-Methode')),
            backgroundColor: Color(note.backgroundColor),
            customOpacity: note.backgroundOpacity,
            isCard: true,
          ),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        note.title,
                        style: baseStyle.copyWith(
                          fontWeight: FontWeight
                              .bold, // Titel-Schriftgröße bleibt fix für einheitliches Layout
                          fontSize: 16,
                          color: textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 6, right: 4),
                      child: Text(
                        _extractCardAuthor(note).isNotEmpty
                            ? '${_extractCardAuthor(note)} · ${_formatCardDate(note.createdAt)}'
                            : _formatCardDate(note.createdAt),
                        style: TextStyle(
                          fontSize: 11,
                          color: subtitleColor,
                        ),
                      ),
                    ),
                    if (note.reminderAt != null)
                      Row(
                        children: [
                          const Icon(
                            Icons.alarm,
                            size: 14,
                            color: Colors.amber,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatReminderDate(note.reminderAt!),
                            style: TextStyle(
                              fontSize: 12,
                              color: subtitleColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    if (note.isLocked) ...[
                      Icon(Icons.lock, size: 15, color: subtitleColor),
                      const SizedBox(width: 4),
                    ],
                    if (note.isPinned) ...[
                      Icon(Icons.push_pin, size: 16, color: subtitleColor),
                      const SizedBox(width: 4),
                    ],
                    if (_isSelectionMode)
                      Icon(
                        isSelected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 20,
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : subtitleColor,
                      )
                    else
                      IconButton(
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: subtitleColor,
                        ),
                        tooltip: 'In den Papierkorb',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _confirmMoveToTrash(note),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  note.isLocked
                      ? '🔒 Gesperrte Notiz (PIN erforderlich)'
                      : note.toQuillDocument().toPlainText(),
                  style: baseStyle.copyWith(
                    fontSize: 14 * fontSizeMultiplier,
                    color: note.isLocked ? subtitleColor : textColor,
                    fontStyle:
                        note.isLocked ? FontStyle.italic : FontStyle.normal,
                  ),
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmMoveToTrash(NoteModel note) async {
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

    note.isDeleted = true;
    await _databaseService.saveNote(note);

    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Notiz in den Papierkorb verschoben'),
          action: SnackBarAction(
            label: 'Rückgängig',
            onPressed: () {
              note.isDeleted = false;
              _databaseService.saveNote(note);
            },
          ),
        ),
      );
  }

  // Öffnet das Kontextmenü genau an der Position des Fingerabdrucks
  void _showContextMenu(BuildContext context, Offset position, NoteModel note) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        MediaQuery.of(context).size.width - position.dx,
        MediaQuery.of(context).size.height - position.dy,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 4,
      items: [
        PopupMenuItem(
          value: 'pin',
          child: Row(
            children: [
              Icon(
                note.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(note.isPinned ? 'Loslösen' : 'Anpinnen'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'lock',
          child: Row(
            children: [
              Icon(
                note.isLocked ? Icons.lock_open_outlined : Icons.lock_outline,
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(note.isLocked ? 'Sperre entfernen' : 'Sperre hinzufügen'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'select',
          child: Row(
            children: [
              Icon(Icons.checklist_rtl, size: 20),
              SizedBox(width: 12),
              Text('Mehrfachauswahl'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'duplicate',
          child: Row(
            children: [
              Icon(Icons.copy_outlined, size: 20),
              SizedBox(width: 12),
              Text('Duplizieren'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'widget',
          child: Row(
            children: [
              Icon(Icons.widgets_outlined, size: 20),
              SizedBox(width: 12),
              Text('Widget hinzufügen'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'archive',
          child: Row(
            children: [
              Icon(Icons.archive_outlined, size: 20),
              SizedBox(width: 12),
              Text('Archivieren'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'color',
          child: Row(
            children: [
              Icon(Icons.palette_outlined, size: 20),
              SizedBox(width: 12),
              Text('Kachel einfärben'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'move',
          child: Row(
            children: [
              Icon(Icons.folder_open_outlined, size: 20),
              SizedBox(width: 12),
              Text('Verschieben'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'copy_transfer',
          child: Row(
            children: [
              Icon(Icons.sync_alt, size: 20),
              SizedBox(width: 12),
              Text('Für Android/WebApp kopieren'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'share',
          child: Row(
            children: [
              Icon(Icons.share_outlined, size: 20),
              SizedBox(width: 12),
              Text('Teilen'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, color: Colors.red, size: 20),
              SizedBox(width: 12),
              Text('Löschen', style: TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ],
    ).then((value) {
      if (value == null || !context.mounted) return;

      switch (value) {
        case 'pin':
          note.isPinned = !note.isPinned;
          _databaseService.saveNote(note);
          break;
        case 'lock':
          _toggleNoteLock(note);
          break;
        case 'select':
          setState(() {
            _isSelectionMode = true;
            _selectedNoteIds.add(note.id);
          });
          break;
        case 'color':
          _showCardColorPicker([note]);
          break;
        case 'move':
          _showMoveCategoryDialog([note]);
          break;
        case 'duplicate':
          final duplicateNote = NoteModel(
            title: '${note.title} (Kopie)',
            contentJson: note.contentJson,
            backgroundColor: note.backgroundColor,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
            tags: List.from(note.tags),
            isPinned: false, // Eine Kopie ist standardmäßig nicht angepinnt
            fontFamily: note.fontFamily,
            fontSizeMultiplier: note.fontSizeMultiplier,
            isMarkdown: note.isMarkdown,
            markdownText: note.markdownText,
            backgroundPattern: note.backgroundPattern,
            backgroundOpacity: note.backgroundOpacity,
          );
          _databaseService.saveNote(duplicateNote);
          break;
        case 'widget':
          _showWidgetStyleBottomSheet(
            context,
            note,
          ); // Öffnet das BottomSheet wie im Editor
          break;
        case 'archive':
          note.isArchived = true;
          _databaseService.saveNote(note);
          break;
        case 'delete':
          _confirmMoveToTrash(note);
          break;
        case 'copy_transfer':
          final transferJson = DatabaseService.exportSingleNoteToJson(note);
          Clipboard.setData(ClipboardData(text: transferJson)).then((_) {
            if (mounted) {
              ScaffoldMessenger.of(this.context).showSnackBar(
                SnackBar(
                  content: Text(
                    '„${note.title}“ für Android/WebApp in die Zwischenablage kopiert!',
                  ),
                ),
              );
            }
          });
          break;
        case 'share':
          final content = note.toQuillDocument().toPlainText().trim();
          final textToShare = content.isEmpty
              ? note.title
              : '${note.title}\n\n$content';
          Share.share(textToShare, subject: note.title);
          break;
        default:
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Funktion wird bald hinzugefügt.')),
          );
          break;
      }
    });
  }

  // Öffnet das BottomSheet zur Widget-Auswahl (genau wie die Motivauswahl im Editor)
  void _showWidgetStyleBottomSheet(BuildContext context, NoteModel note) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.only(
            top: 20,
            left: 16,
            right: 16,
            bottom: 20,
          ),
          height: 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Widget-Stil für "${note.title}"',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _buildBottomSheetWidgetPreview(
                      context,
                      note,
                      Colors.blue.shade900,
                      'Dunkler Header',
                    ),
                    const SizedBox(width: 16),
                    _buildBottomSheetWidgetPreview(
                      context,
                      note,
                      Colors.green.shade800,
                      'Grüner Header',
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Hilfs-Widget für die Vorschau-Karten im BottomSheet
  Widget _buildBottomSheetWidgetPreview(
    BuildContext context,
    NoteModel note,
    Color headerColor,
    String title,
  ) {
    return SizedBox(
      width: 200,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: headerColor,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.widgets, size: 40, color: Colors.black12),
                    const Spacer(),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Widget "$title" für "${note.title}" erstellt!',
                            ),
                          ),
                        );
                      },
                      child: const Text(
                        'Anwenden',
                        style: TextStyle(color: Colors.black87),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Öffnet den Datei-Picker und importiert eine Textdatei als neue Notiz
  void _importFiles() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'md'], // Erlaube Text- und Markdown-Dateien
        withData: kIsWeb,
      );

      if (result != null) {
        final platformFile = result.files.single;
        String content = '';
        if (kIsWeb || platformFile.bytes != null) {
          if (platformFile.bytes != null) {
            content = utf8.decode(platformFile.bytes!);
          }
        } else if (platformFile.path != null) {
          final file = File(platformFile.path!);
          content = await file.readAsString();
        }

        final fileName = platformFile.name;
        final title = fileName.replaceAll(
          RegExp(r'\.(txt|md)$', caseSensitive: false),
          '',
        );
        final isMd = fileName.toLowerCase().endsWith('.md');

        final newNote = NoteModel(
          title: title.isEmpty ? 'Importierte Notiz' : title,
          contentJson: '', // Wird gleich gesetzt
          isMarkdown: isMd,
          markdownText: isMd ? content : '',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        if (!newNote.isMarkdown) {
          // Erstelle ein Quill-Dokument aus dem reinen Textinhalt
          final doc = quill.Document()..insert(0, content);
          newNote.updateContentFromQuill(doc);
        }

        await _databaseService.saveNote(newNote);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Notiz "$title" wurde importiert.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fehler beim Importieren: $e')));
      }
    }
  }

  // Öffnet den Dialog für die Sortierung
  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Sortieren nach'),
          contentPadding: const EdgeInsets.only(top: 12, bottom: 12),
          content: SingleChildScrollView(
            child: RadioGroup<NoteSortMode>(
              groupValue: _sortMode,
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _sortMode = value;
                  });
                  _saveSortPreference(value);
                  Navigator.pop(context);
                }
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSortRadioItem(
                    'Bearbeitungszeit (Neueste zuerst)',
                    NoteSortMode.updatedAtDesc,
                  ),
                  _buildSortRadioItem(
                    'Bearbeitungszeit (Älteste zuerst)',
                    NoteSortMode.updatedAtAsc,
                  ),
                  _buildSortRadioItem(
                    'Erstellungszeit (Neueste zuerst)',
                    NoteSortMode.createdAtDesc,
                  ),
                  _buildSortRadioItem(
                    'Erstellungszeit (Älteste zuerst)',
                    NoteSortMode.createdAtAsc,
                  ),
                  _buildSortRadioItem('Name A-Z', NoteSortMode.titleAsc),
                  _buildSortRadioItem('Name Z-A', NoteSortMode.titleDesc),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSortRadioItem(String title, NoteSortMode mode) {
    return RadioListTile<NoteSortMode>(
      title: Text(title, style: const TextStyle(fontSize: 14)),
      value: mode,
      activeColor: Colors.amber,
    );
  }

  void _toggleNoteSelection(int noteId) {
    setState(() {
      if (_selectedNoteIds.contains(noteId)) {
        _selectedNoteIds.remove(noteId);
        if (_selectedNoteIds.isEmpty) {
          _isSelectionMode = false;
        }
      } else {
        _selectedNoteIds.add(noteId);
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedNoteIds.clear();
    });
  }

  List<NoteModel> _getSelectedNotes() {
    return _latestVisibleNotes
        .where((n) => _selectedNoteIds.contains(n.id))
        .toList();
  }

  AppBar _buildSelectionAppBar() {
    final count = _selectedNoteIds.length;
    final allSelected =
        _latestVisibleNotes.isNotEmpty &&
        _selectedNoteIds.length == _latestVisibleNotes.length;

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: 'Auswahl beenden',
        onPressed: _exitSelectionMode,
      ),
      title: Text('$count ausgewählt'),
      actions: [
        IconButton(
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          tooltip: allSelected ? 'Auswahl aufheben' : 'Alle auswählen',
          onPressed: () {
            setState(() {
              if (allSelected) {
                _selectedNoteIds.clear();
              } else {
                _selectedNoteIds
                  ..clear()
                  ..addAll(_latestVisibleNotes.map((n) => n.id));
              }
            });
          },
        ),
        IconButton(
          icon: const Icon(Icons.push_pin_outlined),
          tooltip: 'Anpinnen / Loslösen',
          onPressed: count == 0 ? null : _bulkTogglePin,
        ),
        IconButton(
          icon: const Icon(Icons.palette_outlined),
          tooltip: 'Kacheln einfärben',
          onPressed: count == 0
              ? null
              : () => _showCardColorPicker(_getSelectedNotes()),
        ),
        IconButton(
          icon: const Icon(Icons.folder_open_outlined),
          tooltip: 'Kategorie zuweisen',
          onPressed: count == 0
              ? null
              : () => _showMoveCategoryDialog(_getSelectedNotes()),
        ),
        IconButton(
          icon: const Icon(Icons.archive_outlined),
          tooltip: 'Archivieren',
          onPressed: count == 0 ? null : _bulkArchive,
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'In den Papierkorb',
          onPressed: count == 0 ? null : _bulkMoveToTrash,
        ),
      ],
    );
  }

  Future<void> _bulkTogglePin() async {
    final selected = _getSelectedNotes();
    if (selected.isEmpty) return;
    final shouldPin = selected.any((n) => !n.isPinned);
    for (final note in selected) {
      note.isPinned = shouldPin;
      await _databaseService.saveNote(note);
    }
    _exitSelectionMode();
  }

  Future<void> _bulkArchive() async {
    final selected = _getSelectedNotes();
    if (selected.isEmpty) return;
    for (final note in selected) {
      note.isArchived = true;
      await _databaseService.saveNote(note);
    }
    _exitSelectionMode();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${selected.length} Notiz(en) archiviert.')),
    );
  }

  Future<void> _bulkMoveToTrash() async {
    final selected = _getSelectedNotes();
    if (selected.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('In den Papierkorb?'),
        content: Text(
          'Möchtest du ${selected.length} ausgewählte Notiz(en) in den Papierkorb verschieben?',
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
    for (final note in selected) {
      note.isDeleted = true;
      await _databaseService.saveNote(note);
    }
    _exitSelectionMode();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${selected.length} Notiz(en) in den Papierkorb verschoben',
          ),
          action: SnackBarAction(
            label: 'Rückgängig',
            onPressed: () async {
              for (final note in selected) {
                note.isDeleted = false;
                await _databaseService.saveNote(note);
              }
            },
          ),
        ),
      );
  }

  Future<void> _openNoteWithLockCheck(NoteModel note) async {
    if (note.isLocked) {
      final verified = await PinLockService.promptAndVerifyPin(context);
      if (!verified || !mounted) return;
    }
    if (!mounted) return;
    if (note.isMarkdown) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MarkdownEditorScreen(note: note),
        ),
      ).then((_) => _loadCategories());
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => EditorScreen(note: note)),
      ).then((_) => _loadCategories());
    }
  }

  Future<void> _toggleNoteLock(NoteModel note) async {
    final verified = await PinLockService.promptAndVerifyPin(
      context,
      title: note.isLocked ? 'Sperre entfernen' : 'Notiz sperren',
    );
    if (!verified || !mounted) return;
    note.isLocked = !note.isLocked;
    await _databaseService.saveNote(note);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          note.isLocked
              ? 'Notiz wurde mit PIN gesperrt.'
              : 'Notiz-Sperre wurde entfernt.',
        ),
      ),
    );
  }

  Future<void> _showCardColorPicker(List<NoteModel> targetNotes) async {
    if (targetNotes.isEmpty) return;
    const colors = [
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

    final currentColor =
        targetNotes.length == 1 ? targetNotes.first.backgroundColor : null;

    final chosen = await showModalBottomSheet<int>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                targetNotes.length == 1
                    ? 'Kachel einfärben'
                    : '${targetNotes.length} Kacheln einfärben',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: colors.map((colorVal) {
                  final selected = currentColor == colorVal;
                  final darkColor = Color(colorVal).computeLuminance() < 0.5;
                  return GestureDetector(
                    onTap: () => Navigator.pop(sheetContext, colorVal),
                    child: Container(
                      width: 42,
                      height: 42,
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
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );

    if (chosen == null) return;
    for (final note in targetNotes) {
      note.backgroundColor = chosen;
      note.updatedAt = DateTime.now();
      await _databaseService.saveNote(note);
    }
    if (_isSelectionMode) {
      _exitSelectionMode();
    }
  }

  Future<void> _showMoveCategoryDialog(List<NoteModel> targetNotes) async {
    if (targetNotes.isEmpty) return;
    final availableCategories = <String>[
      ..._categories.where((c) => c != 'Alle'),
      for (final person in _storyLinks)
        if (!_categories.contains(person)) person,
    ];
    final selectedTags = targetNotes.length == 1
        ? Set<String>.from(targetNotes.first.tags)
        : <String>{};

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            targetNotes.length == 1
                ? 'Kategorien & Geschichten zuweisen'
                : 'Kategorien (${targetNotes.length} Notizen)',
          ),
          content: availableCategories.isEmpty
              ? const Text('Keine Kategorien vorhanden.')
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: availableCategories.map((cat) {
                      final checked = selectedTags.contains(cat);
                      return CheckboxListTile(
                        title: Text(
                          _storyLinks.contains(cat) ? 'Geschichte: $cat' : cat,
                        ),
                        value: checked,
                        onChanged: (val) {
                          setDialogState(() {
                            if (val == true) {
                              selectedTags.add(cat);
                              if (_storyLinks.contains(cat)) {
                                selectedTags.add(_storiesCategory);
                              }
                            } else {
                              selectedTags.remove(cat);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Abbrechen'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Speichern'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    for (final note in targetNotes) {
      if (targetNotes.length == 1) {
        note.tags = selectedTags.toList();
      } else {
        final merged = {...note.tags, ...selectedTags};
        note.tags = merged.toList();
      }
      await _databaseService.saveNote(note);
    }
    if (_isSelectionMode) {
      _exitSelectionMode();
    }
  }

  void _openTemplateNote({
    required String title,
    required String markdown,
    List<String>? extraTags,
  }) {
    final mergedTags = <String>{
      ..._initialTagsForNewNote(),
      ...?extraTags,
    }.toList();
    final newNote = NoteModel(
      title: title,
      contentJson: '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isMarkdown: true,
      markdownText: markdown,
      tags: mergedTags,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MarkdownEditorScreen(note: newNote),
      ),
    ).then((_) => _loadCategories());
  }

  /// Exportiert gezielt alle aktiven Geschichten (bzw. nur Zoe oder Jil,
  /// wenn der jeweilige Unter-Link gewählt ist) als portables JSON-Paket.
  Future<void> _exportStoriesAsJson() async {
    try {
      final allNotes = await _databaseService.getAllNotes();
      final stories = allNotes
          .where(
            (n) => !n.isDeleted && !n.isArchived && _matchesCategoryFilter(n),
          )
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      if (!mounted) return;
      if (stories.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Keine Geschichten zum Exportieren vorhanden.'),
          ),
        );
        return;
      }

      final jsonStr = await DatabaseService.exportNotesListToJson(stories);
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final now = DateTime.now();
      final dateStamp =
          '${now.year}_${now.month.toString().padLeft(2, '0')}_${now.day.toString().padLeft(2, '0')}';
      final scopeSlug = _selectedStoryLink == null
          ? ''
          : '_${_selectedStoryLink!.toLowerCase()}';
      final fileName = 'easy_quill_geschichten${scopeSlug}_$dateStamp.json';
      final countLabel =
          '${stories.length} ${stories.length == 1 ? 'Geschichte' : 'Geschichten'}';

      if (kIsWeb) {
        await WebFileDownload.downloadBytes(bytes: bytes, fileName: fileName);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$countLabel als „$fileName“ heruntergeladen.'),
          ),
        );
      } else if (Platform.isAndroid || Platform.isIOS) {
        final output = await FilePicker.platform.saveFile(
          dialogTitle: 'Geschichten als JSON exportieren',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: ['json'],
          bytes: bytes,
        );
        if (output != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$countLabel als JSON gespeichert.')),
          );
        }
      } else {
        final output = await FilePicker.platform.saveFile(
          dialogTitle: 'Geschichten als JSON exportieren',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
        if (output != null) {
          await File(output).writeAsBytes(bytes);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('$countLabel gespeichert: $output')),
            );
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Geschichten-Export: $e')),
      );
    }
  }

  Future<void> _exportAllNotesAsJson() async {
    try {
      final jsonStr = await DatabaseService.exportNotesToJson();
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final now = DateTime.now();
      final fileName =
          'easy_quill_export_${now.year}_${now.month.toString().padLeft(2, '0')}_${now.day.toString().padLeft(2, '0')}.json';

      if (kIsWeb) {
        await WebFileDownload.downloadBytes(bytes: bytes, fileName: fileName);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('JSON-Export „$fileName“ heruntergeladen.')),
        );
      } else if (Platform.isAndroid || Platform.isIOS) {
        final output = await FilePicker.platform.saveFile(
          dialogTitle: 'Notizen als JSON exportieren',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: ['json'],
          bytes: bytes,
        );
        if (output != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('JSON-Export gespeichert.')),
          );
        }
      } else {
        final output = await FilePicker.platform.saveFile(
          dialogTitle: 'Notizen als JSON exportieren',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
        if (output != null) {
          await File(output).writeAsBytes(bytes);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('JSON-Export gespeichert: $output')),
            );
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim JSON-Export: $e')),
      );
    }
  }

  String _buildAiStoryPrompt(Set<String> recipients) {
    final names = recipients.isEmpty ? 'Zoe' : recipients.join(' und ');
    final tagList = [
      'Geschichten',
      if (recipients.isEmpty) 'Zoe' else ...recipients,
    ].map((t) => '"$t"').join(', ');
    final now = DateTime.now();
    final isoDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}T20:00:00';

    return '''
Schreibe eine liebevolle, spannende Gute-Nacht-Geschichte für $names zum Thema: [THEMA HIER EINFÜGEN].

Gib die fertige Geschichte am Ende **ausschließlich als gültigen EasyQuill-JSON-Block** aus (damit ich sie per 1-Klick direkt in EasyQuill importieren kann):

```json
{
  "title": "Titel der Geschichte",
  "isMarkdown": true,
  "tags": [$tagList, "author:Robert"],
  "createdAt": "$isoDate",
  "markdownText": "# Titel der Geschichte\\n*Eine Gute-Nacht-Geschichte für $names*\\n\\n## Kapitel 1: ...\\n\\nText...\\n\\n<!-- pagebreak -->\\n\\n## Kapitel 2: ...\\n\\nText...\\n\\n<!-- pagebreak -->\\n\\n## Kapitel 3: ...\\n\\nText..."
}
```

Regeln:
- 3 Kapitel mit klaren Überschriften (## Kapitel 1–3) und <!-- pagebreak --> zwischen den Kapiteln für sauberen A4-Druck.
- Keine umschließenden ```markdown-Blöcke innerhalb von markdownText.
- Nur gültiges JSON (Zeilenumbrüche als \\n, Anführungszeichen im Text als \\" oder „…“).
''';
  }

  String _buildAiConvertStoryPrompt(Set<String> recipients) {
    final names = recipients.isEmpty ? 'Zoe' : recipients.join(' und ');
    final tagList = [
      'Geschichten',
      if (recipients.isEmpty) 'Zoe' else ...recipients,
    ].map((t) => '"$t"').join(', ');
    final now = DateTime.now();
    final isoDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}T20:00:00.000';

    return '''
Wandle unsere fertige Geschichte oben unverändert in einen gültigen EasyQuill-JSON-Block für den direkten Import um (ohne Text davor oder danach):

```json
{
  "title": "Titel der Geschichte",
  "isMarkdown": true,
  "tags": [$tagList, "author:Robert"],
  "createdAt": "$isoDate",
  "markdownText": "# Titel der Geschichte\\n*Eine Gute-Nacht-Geschichte für $names*\\n\\n## Kapitel 1: ...\\n\\nText...\\n\\n<!-- pagebreak -->\\n\\n## Kapitel 2: ...\\n\\nText..."
}
```

Regeln:
- Formatiere den gesamten Text in markdownText als sauberes Markdown (# Titel, ## Kapitel, **fett**, *kursiv*) mit <!-- pagebreak --> zwischen den Kapiteln.
- Keine ```markdown-Blöcke innerhalb von markdownText.
- Gültiges JSON: Zeilenumbrüche als \\n, wörtliche Rede mit „…“ statt doppelten geraden Anführungszeichen.
''';
  }

  /// Öffnet den KI-Geschichten-Dialog:
  /// 1) Spezial-Prompt für Gemini/ChatGPT/Antigravity kopieren (Neu schreiben ODER fertige umwandeln)
  /// 2) Fertige JSON-Antwort direkt aus Zwischenablage einfügen, zuweisen & sofort öffnen.
  Future<void> _showAiStoryImportDialog() async {
    final pasteController = TextEditingController();
    final selectedRecipients = <String>{
      if (_selectedStoryLink != null) _selectedStoryLink! else 'Zoe',
    };
    var convertExistingMode = false;
    String? errorText;

    final importedNote = await showDialog<NoteModel?>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.auto_awesome, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('KI-Geschichte: Prompt & Import')),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '1. Prompt-Art & Zuweisung wählen:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        key: const Key('ai_prompt_mode_new'),
                        label: const Text('Neue Geschichte'),
                        selected: !convertExistingMode,
                        onSelected: (_) => setDialogState(() {
                          convertExistingMode = false;
                        }),
                      ),
                      ChoiceChip(
                        key: const Key('ai_prompt_mode_convert'),
                        label: const Text('Fertige umwandeln'),
                        selected: convertExistingMode,
                        onSelected: (_) => setDialogState(() {
                          convertExistingMode = true;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final name in _storyLinks)
                        FilterChip(
                          key: Key('ai_import_assign_$name'),
                          label: Text(name),
                          selected: selectedRecipients.contains(name),
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) {
                                selectedRecipients.add(name);
                              } else {
                                selectedRecipients.remove(name);
                              }
                            });
                          },
                        ),
                      FilledButton.tonalIcon(
                        key: const Key('ai_copy_prompt_button'),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(
                          convertExistingMode
                              ? 'Umwandlungs-Prompt kopieren'
                              : 'Import-Prompt kopieren',
                        ),
                        onPressed: () async {
                          final prompt = convertExistingMode
                              ? _buildAiConvertStoryPrompt(selectedRecipients)
                              : _buildAiStoryPrompt(selectedRecipients);
                          await Clipboard.setData(ClipboardData(text: prompt));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                convertExistingMode
                                    ? 'Umwandlungs-Prompt kopiert! Jetzt unter deiner fertigen Geschichte einfügen.'
                                    : 'Spezial-Prompt kopiert! Jetzt in Gemini/ChatGPT einfügen.',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '2. Fertiges JSON hier einfügen:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('ai_paste_clipboard_button'),
                        icon: const Icon(Icons.content_paste_go, size: 16),
                        label: const Text('Einfügen'),
                        onPressed: () async {
                          final data = await Clipboard.getData(
                            Clipboard.kTextPlain,
                          );
                          if (data?.text != null) {
                            setDialogState(() {
                              pasteController.text = data!.text!;
                              errorText = null;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    key: const Key('ai_import_json_field'),
                    controller: pasteController,
                    maxLines: 6,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                    decoration: const InputDecoration(
                      hintText:
                          'JSON-Antwort der KI hier einfügen (auch inkl. ```json ... ```)...',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      if (errorText != null) {
                        setDialogState(() => errorText = null);
                      }
                    },
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Abbrechen'),
            ),
            FilledButton.icon(
              key: const Key('ai_import_confirm_button'),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Importieren & öffnen'),
              onPressed: () async {
                final raw = pasteController.text.trim();
                if (raw.isEmpty) {
                  setDialogState(() {
                    errorText = 'Bitte zuerst die JSON-Antwort einfügen.';
                  });
                  return;
                }
                try {
                  final parsed = DatabaseService.parseNotesFromJson(
                    raw,
                  ).where((n) => !n.isDeleted).toList();
                  if (parsed.isEmpty) {
                    setDialogState(() {
                      errorText = 'Keine Geschichte im JSON gefunden.';
                    });
                    return;
                  }
                  for (final note in parsed) {
                    final tags = note.tags
                        .where(
                          (t) =>
                              selectedRecipients.isEmpty ||
                              !_storyLinks.any(
                                (p) => p.toLowerCase() == t.toLowerCase(),
                              ),
                        )
                        .toSet();
                    tags.add(_storiesCategory);
                    tags.addAll(selectedRecipients);
                    note.tags = tags.toList();
                    note.isMarkdown = true;
                  }
                  await DatabaseService.importSelectedNotes(parsed);
                  if (!dialogContext.mounted) return;
                  Navigator.pop(dialogContext, parsed.first);
                } catch (e) {
                  setDialogState(() {
                    errorText =
                        'Ungültiges JSON-Format. Bitte den kompletten JSON-Block einfügen.';
                  });
                }
              },
            ),
          ],
        ),
      ),
    );

    if (importedNote == null || !mounted) return;
    final all = await _databaseService.getAllNotes();
    final saved = all.lastWhere(
      (n) => n.title == importedNote.title,
      orElse: () => importedNote,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Geschichte „${saved.title}“ importiert!'),
      ),
    );
    _openNoteInEditor(saved);
  }

  /// Direkter JSON-Import im Reiter „Geschichten“ mit 1-Klick-Zuweisung für Zoe und/oder Jil.
  Future<void> _importStoriesFromJsonFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.single;
      String? jsonContent;
      if (picked.bytes != null) {
        jsonContent = utf8.decode(picked.bytes!, allowMalformed: true);
      } else if (picked.path != null && !kIsWeb) {
        jsonContent = await File(picked.path!).readAsString();
      }
      if (jsonContent == null || jsonContent.trim().isEmpty) return;

      final parsed = DatabaseService.parseNotesFromJson(
        jsonContent,
      ).where((n) => !n.isDeleted).toList();
      if (!mounted) return;

      if (parsed.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Keine aktiven Geschichten in der JSON-Datei gefunden.'),
          ),
        );
        return;
      }

      // Vorauswahl: aktueller Unter-Link (Zoe oder Jil), sonst Zoe
      final selectedRecipients = <String>{
        if (_selectedStoryLink != null) _selectedStoryLink!,
      };

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Geschichten aus JSON importieren'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${parsed.length} ${parsed.length == 1 ? 'Geschichte' : 'Geschichten'} gefunden. Wem möchtest du sie zuweisen?',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final name in _storyLinks)
                      FilterChip(
                        key: Key('stories_import_assign_$name'),
                        label: Text(name),
                        selected: selectedRecipients.contains(name),
                        onSelected: (val) {
                          setDialogState(() {
                            if (val) {
                              selectedRecipients.add(name);
                            } else {
                              selectedRecipients.remove(name);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Abbrechen'),
              ),
              FilledButton(
                key: const Key('stories_json_import_confirm'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Importieren & zuweisen'),
              ),
            ],
          ),
        ),
      );

      if (confirmed != true) return;

      for (final note in parsed) {
        final tags = note.tags
            .where(
              (t) =>
                  selectedRecipients.isEmpty ||
                  !_storyLinks.any(
                    (p) => p.toLowerCase() == t.toLowerCase(),
                  ),
            )
            .toSet();
        tags.add(_storiesCategory);
        tags.addAll(selectedRecipients);
        note.tags = tags.toList();
      }

      final count = await DatabaseService.importSelectedNotes(parsed);
      if (!mounted) return;
      final targetLabel = selectedRecipients.isEmpty
          ? 'Geschichten'
          : selectedRecipients.join(' & ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count ${count == 1 ? 'Geschichte' : 'Geschichten'} für $targetLabel importiert!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Geschichten-Import: $e')),
      );
    }
  }

  Future<void> _importNotesFromJsonFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.single;
      String? jsonContent;
      if (picked.bytes != null) {
        jsonContent = utf8.decode(picked.bytes!, allowMalformed: true);
      } else if (picked.path != null && !kIsWeb) {
        jsonContent = await File(picked.path!).readAsString();
      }
      if (jsonContent == null || jsonContent.trim().isEmpty) return;

      final previewNotes = DatabaseService.parseNotesFromJson(jsonContent);
      if (!mounted) return;

      final mode = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('JSON importieren'),
          content: Text(
            '${previewNotes.length} ${previewNotes.length == 1 ? 'Beitrag' : 'Beiträge'} gefunden.\n\n'
            'Möchtest du die Beiträge zu deinen vorhandenen hinzufügen oder alle bestehenden ersetzen?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Abbrechen'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogContext, 'replace'),
              child: const Text(
                'Alle ersetzen',
                style: TextStyle(color: Colors.red),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'append'),
              child: const Text('Hinzufügen'),
            ),
          ],
        ),
      );

      if (mode == null) return;
      final count = await DatabaseService.importNotesFromJson(
        jsonContent,
        replaceExisting: mode == 'replace',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count ${count == 1 ? 'Beitrag' : 'Beiträge'} erfolgreich aus JSON importiert!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim JSON-Import: $e')),
      );
    }
  }

  Future<void> _importMarkdownFromClipboard() async {
    try {
      final clipData = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clipData?.text?.trim() ?? '';
      if (text.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Die Zwischenablage enthält keinen Text.'),
          ),
        );
        return;
      }

      // Erste Markdown-Überschrift oder erste Zeile als Titel nutzen
      final firstLine = text
          .split('\n')
          .map((l) => l.trim())
          .firstWhere((l) => l.isNotEmpty, orElse: () => 'Importierter Chat');
      final cleanTitle = firstLine
          .replaceFirst(RegExp(r'^#+\s*'), '')
          .replaceAll(RegExp(r'[*_`]+'), '')
          .trim();
      final title = cleanTitle.length > 50
          ? '${cleanTitle.substring(0, 47)}...'
          : (cleanTitle.isEmpty ? 'Importierter Chat' : cleanTitle);

      final newNote = NoteModel(
        title: title,
        contentJson: '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        isMarkdown: true,
        markdownText: text,
        tags: _initialTagsForNewNote(),
      );
      await _databaseService.saveNote(newNote);

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MarkdownEditorScreen(note: newNote),
        ),
      ).then((_) => _loadCategories());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Einfügen aus Zwischenablage: $e')),
      );
    }
  }

  Future<pw.MemoryImage?> _fetchStoryBookPdfImage(String url) async {
    try {
      final trimmed = url.trim();
      final embeddedBytes = MarkdownImageStore.resolveBytesSync(trimmed);
      if (embeddedBytes != null) {
        return pw.MemoryImage(embeddedBytes);
      }
      if (!kIsWeb && File(trimmed).existsSync()) {
        return pw.MemoryImage(await File(trimmed).readAsBytes());
      }
    } catch (_) {}
    return null;
  }

  /// Exportiert mehrere ausgewählte Geschichten als ein PDF-Geschichtenbuch
  /// mit Deckblatt, Inhaltsverzeichnis und fortlaufenden Seitenzahlen.
  Future<void> _showStoryBookExportDialog() async {
    final allNotes = await _databaseService.getAllNotes();
    final stories = allNotes
        .where((n) => !n.isDeleted && !n.isArchived && _matchesCategoryFilter(n))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    if (!mounted) return;
    if (stories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Keine Geschichten für den Sammelband vorhanden.'),
        ),
      );
      return;
    }

    final defaultBookTitle = _selectedStoryLink != null
        ? '${_selectedStoryLink!}s Geschichtenbuch'
        : 'EasyQuill Geschichtenbuch';
    var bookTitle = defaultBookTitle;
    final selectedIds = stories.map((s) => s.id).toSet();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.auto_stories_outlined, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('Geschichten-Sammelband (PDF)')),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('storybook_title_field'),
                  initialValue: bookTitle,
                  decoration: const InputDecoration(
                    labelText: 'Buchtitel (Deckblatt)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (val) => bookTitle = val,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Geschichten auswählen (${selectedIds.length}/${stories.length}):',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setDialogState(() {
                          if (selectedIds.length == stories.length) {
                            selectedIds.clear();
                          } else {
                            selectedIds
                              ..clear()
                              ..addAll(stories.map((s) => s.id));
                          }
                        });
                      },
                      child: Text(
                        selectedIds.length == stories.length
                            ? 'Keine'
                            : 'Alle',
                      ),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: stories.length,
                    itemBuilder: (context, index) {
                      final story = stories[index];
                      final checked = selectedIds.contains(story.id);
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: checked,
                        title: Text(
                          story.title.trim().isEmpty
                              ? 'Unbenannte Geschichte'
                              : story.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          _formatCardDate(story.createdAt),
                          style: const TextStyle(fontSize: 11),
                        ),
                        onChanged: (val) {
                          setDialogState(() {
                            if (val == true) {
                              selectedIds.add(story.id);
                            } else {
                              selectedIds.remove(story.id);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton.icon(
              key: const Key('storybook_export_confirm'),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('PDF-Buch erstellen'),
              onPressed: selectedIds.isEmpty
                  ? null
                  : () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final chosenStories = stories
        .where((s) => selectedIds.contains(s.id))
        .map((s) {
          final text = s.isMarkdown
              ? s.markdownText
              : s.toQuillDocument().toPlainText().trim();
          return (
            title: s.title.trim().isEmpty ? 'Unbenannte Geschichte' : s.title,
            markdownText: text,
            author: _extractCardAuthor(s),
          );
        })
        .toList();

    final finalTitle = bookTitle.trim().isEmpty
        ? defaultBookTitle
        : bookTitle.trim();
    final todayLabel = _formatCardDate(DateTime.now());
    final firstAuthor = chosenStories
        .map((s) => s.author)
        .firstWhere((a) => a.isNotEmpty, orElse: () => '');

    try {
      await Printing.layoutPdf(
        name: finalTitle,
        onLayout: (PdfPageFormat format) => PdfExportHelper.buildStoryBookPdf(
          bookTitle: finalTitle,
          subtitle: 'Zusammengestellt am $todayLabel',
          author: firstAuthor,
          stories: chosenStories,
          pageFormat: format,
          fetchImage: _fetchStoryBookPdfImage,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Sammelband-Export: $e')),
      );
    }
  }

  /// 1-Klick Raspberry-Pi-Sync-Dialog direkt aus der Startleisten-AppBar.
  Future<void> _showQuickPiSyncDialog() async {
    final config = await PiSyncService.loadConfig();
    var lastSync = await PiSyncService.loadLastSyncAt();
    if (!mounted) return;

    var isBusy = false;
    String? statusMsg;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final hasUrl = config.url.trim().isNotEmpty;
          final lastSyncText = lastSync == null
              ? 'Noch nicht synchronisiert'
              : 'Zuletzt synchronisiert: ${_formatReminderDate(lastSync!)}';

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.cloud_sync_outlined, size: 22),
                SizedBox(width: 8),
                Expanded(child: Text('Raspberry-Pi-Sync')),
              ],
            ),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasUrl
                        ? 'Server: ${config.url}'
                        : 'Noch kein Raspberry Pi eingerichtet.',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    lastSyncText,
                    key: const Key('quick_pi_sync_last_time'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.65),
                    ),
                  ),
                  if (statusMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      statusMsg!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: statusMsg!.startsWith('Fehler')
                            ? Colors.red
                            : Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                  if (isBusy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                  const SizedBox(height: 14),
                  if (hasUrl)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const Key('quick_pi_sync_upload'),
                          icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                          label: const Text('An Pi senden'),
                          onPressed: isBusy
                              ? null
                              : () async {
                                  setDialogState(() {
                                    isBusy = true;
                                    statusMsg = null;
                                  });
                                  try {
                                    final json =
                                        await DatabaseService.exportNotesToJson();
                                    final res = await PiSyncService.uploadJson(
                                      baseUrl: config.url,
                                      jsonPayload: json,
                                      token: config.token,
                                    );
                                    lastSync =
                                        await PiSyncService.loadLastSyncAt();
                                    setDialogState(() {
                                      isBusy = false;
                                      statusMsg =
                                          '${res.count} Beiträge erfolgreich an den Pi gesendet.';
                                    });
                                  } catch (e) {
                                    setDialogState(() {
                                      isBusy = false;
                                      statusMsg = 'Fehler beim Senden: $e';
                                    });
                                  }
                                },
                        ),
                        OutlinedButton.icon(
                          key: const Key('quick_pi_sync_download'),
                          icon: const Icon(
                            Icons.cloud_download_outlined,
                            size: 18,
                          ),
                          label: const Text('Vom Pi laden'),
                          onPressed: isBusy
                              ? null
                              : () async {
                                  setDialogState(() {
                                    isBusy = true;
                                    statusMsg = null;
                                  });
                                  try {
                                    final raw =
                                        await PiSyncService.downloadJson(
                                      baseUrl: config.url,
                                      token: config.token,
                                    );
                                    final parsed =
                                        DatabaseService.parseNotesFromJson(raw)
                                            .where((n) => !n.isDeleted)
                                            .toList();
                                    final imported =
                                        await DatabaseService.importSelectedNotes(
                                      parsed,
                                    );
                                    lastSync =
                                        await PiSyncService.loadLastSyncAt();
                                    setDialogState(() {
                                      isBusy = false;
                                      statusMsg =
                                          '$imported Beiträge vom Pi übernommen.';
                                    });
                                  } catch (e) {
                                    setDialogState(() {
                                      isBusy = false;
                                      statusMsg = 'Fehler beim Laden: $e';
                                    });
                                  }
                                },
                        ),
                      ],
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AndroidTransferScreen(),
                    ),
                  ).then((_) => _loadCategories());
                },
                child: Text(hasUrl ? 'Einstellungen' : 'Einrichten'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Schließen'),
              ),
            ],
          );
        },
      ),
    );
  }
}
