import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/models/note_model.dart';
import '../../releases/screens/release_screen.dart';
import '../services/filesystem_tree_service.dart';

/// Standard-Unterordner für den Reiter „Benutzeranleitungen“.
const List<String> kDefaultManualFolders = [
  'Implementierungspläne',
  'Netzwerk & Hardware',
  'PC & Betriebssysteme',
  'Raspberry Pi & SmartHome',
  'Apps & Software',
  'Projekte & Architektur',
  'Archiv',
];

const String kManualFolderTagPrefix = 'Benutzeranleitungen/';

/// Ermittelt den zugehörigen Unterordner einer Benutzeranleitung:
/// 1. Explizites Pfad-Tag `Benutzeranleitungen/<Ordner>` hat immer Vorrang.
/// 2. Falls noch kein Pfad-Tag gesetzt ist, ordnet eine einfache Schlüsselwort-Heuristik
///    bestehende Anleitungen automatisch sinnvoll ein.
String resolveManualSubfolder(NoteModel note) {
  for (final tag in note.tags) {
    if (tag.startsWith(kManualFolderTagPrefix) &&
        tag.length > kManualFolderTagPrefix.length) {
      return tag.substring(kManualFolderTagPrefix.length).trim();
    }
  }

  final combined =
      '${note.title} ${note.tags.join(' ')} ${note.isMarkdown ? note.markdownText.substring(0, note.markdownText.length.clamp(0, 300)) : ''}'
          .toLowerCase();

  if (combined.contains('tp-link') ||
      combined.contains('powerline') ||
      combined.contains('router') ||
      combined.contains('wlan') ||
      combined.contains('playstation') ||
      combined.contains('drucker') ||
      combined.contains('netzwerk') ||
      combined.contains('lan')) {
    return 'Netzwerk & Hardware';
  }
  if (combined.contains('windows') ||
      combined.contains('lenovo') ||
      combined.contains('linux') ||
      combined.contains('macos') ||
      combined.contains('treiber') ||
      combined.contains('bios') ||
      combined.contains('pc ')) {
    return 'PC & Betriebssysteme';
  }
  if (combined.contains('raspberry') ||
      combined.contains('passwort-tresor') ||
      combined.contains('smarthome') ||
      combined.contains('home assistant') ||
      combined.contains('heimnetz')) {
    return 'Raspberry Pi & SmartHome';
  }
  if (combined.contains('easyquill') ||
      combined.contains('photokids') ||
      combined.contains('app ') ||
      combined.contains('software') ||
      combined.contains('browser')) {
    return 'Apps & Software';
  }
  if (combined.contains('architektur') ||
      combined.contains('projekt') ||
      combined.contains('phase') ||
      combined.contains('prompt') ||
      combined.contains('dokumentation')) {
    return 'Projekte & Architektur';
  }

  return 'Allgemein';
}

/// Baumstruktur-Ansicht für den Reiter „Benutzeranleitungen“:
/// - Oben: Strukturierter Themen-Ordnerbaum (Standard- & eigene Unterordner,
///   Filterung per Klick, 1-Klick-Verschieben von Anleitungen in Ordner).
/// - Unten: Echtes lokales Dateisystem (Desktop/Android) bzw. lokale `.md`/`.txt`-Dateien (Web).
class ManualsFilesystemTree extends StatefulWidget {
  final List<NoteModel> manualNotes;
  final String? selectedSubfolder;
  final ValueChanged<String?>? onSelectSubfolder;
  final void Function(NoteModel note) onOpenNote;
  final Future<void> Function(NoteModel note)? onToggleFavorite;
  final Future<void> Function(NoteModel note, String targetFolder)?
  onMoveNoteToFolder;
  final void Function(String fileName, String content) onOpenLocalFile;
  final String? initialRootPath;
  final Future<List<FsTreeNode>> Function(
    String path, {
    bool onlyMarkdownAndText,
  })? listDirectoryOverride;

  const ManualsFilesystemTree({
    super.key,
    required this.manualNotes,
    this.selectedSubfolder,
    this.onSelectSubfolder,
    required this.onOpenNote,
    this.onToggleFavorite,
    this.onMoveNoteToFolder,
    required this.onOpenLocalFile,
    this.initialRootPath,
    this.listDirectoryOverride,
  });

  @override
  State<ManualsFilesystemTree> createState() => _ManualsFilesystemTreeState();
}

class _ManualsFilesystemTreeState extends State<ManualsFilesystemTree> {
  static const String _rootPathPrefsKey = 'manuals_tree_root_path';
  static const String _customFoldersPrefsKey = 'manuals_custom_folders';

  String? _rootPath;
  bool _isLoading = false;
  bool _onlyMarkdownAndText = true;
  bool _favoritesExpanded = true;
  bool _appFolderExpanded = true;
  bool _releasesFolderExpanded = false;
  bool _localFolderExpanded = true;

  /// Future für die geladenen Releases aus `assets/md/releases.json`
  late final Future<List<Map<String, dynamic>>> _releasesFuture;

  /// Aufgeklappte Themen-Unterordner im App-Baum
  final Set<String> _expandedSubfolders = {
    'Implementierungspläne',
    'Netzwerk & Hardware',
    'PC & Betriebssysteme',
    'Raspberry Pi & SmartHome',
    'Apps & Software',
    'Projekte & Architektur',
    'Allgemein',
  };

  /// Vom Benutzer zusätzlich angelegte Unterordner
  List<String> _customFolders = [];

  /// Cache für geladene lokale Ordnerinhalte: Ordnerpfad -> Kinder
  final Map<String, List<FsTreeNode>> _loadedChildren = {};

  /// Aktuell aufgeklappte lokale Ordnerpfade
  final Set<String> _expandedDirs = {};

  /// Im Browser geladene lokale Dateien (Web-Fallback)
  final List<FsTreeNode> _webLoadedFiles = [];

  bool get _canBrowseNative =>
      widget.listDirectoryOverride != null ||
      (!kIsWeb && FilesystemTreeService.isNativeFilesystemSupported);

  @override
  void initState() {
    super.initState();
    _loadCustomFolders();
    _releasesFuture = _loadReleases();
    _initRoot();
  }

  Future<List<Map<String, dynamic>>> _loadReleases() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/md/releases.json',
        cache: false,
      );
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (e) {
      debugPrint('ManualsFilesystemTree: Releases load error: $e');
      return const [];
    }
  }

  String _formatIsoDate(String iso) {
    final parts = iso.split('-');
    if (parts.length == 3) {
      return '${parts[2]}.${parts[1]}.${parts[0]}';
    }
    return iso;
  }

  void _showReleaseDetails(Map<String, dynamic> release, bool isLatest) {
    final version = release['version']?.toString() ?? '';
    final date = _formatIsoDate(release['date']?.toString() ?? '');
    final title = release['title']?.toString() ?? '';
    final summary = release['summary']?.toString() ?? '';
    final changes = (release['changes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.new_releases_outlined, color: colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Version $version',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (isLatest)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Aktuell',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (date.isNotEmpty)
                    Text(
                      'Stand: $date',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (title.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(summary, style: const TextStyle(fontSize: 13.5)),
                  ],
                  if (changes.isNotEmpty) ...[
                    const Divider(height: 20),
                    for (final change in changes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildChangeBadge(
                              change['type']?.toString() ?? 'improvement',
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                change['text']?.toString() ?? '',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ReleaseScreen(),
                  ),
                );
              },
              child: const Text('Alle Releases öffnen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Schließen'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildChangeBadge(String type) {
    final (label, color) = switch (type) {
      'feature' => ('Neu', Colors.green),
      'fix' => ('Behoben', Colors.orange),
      _ => ('Verbessert', Colors.blue),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: color.shade700,
        ),
      ),
    );
  }

  Future<void> _loadCustomFolders() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final saved = prefs.getStringList(_customFoldersPrefsKey) ?? const [];
    setState(() {
      _customFolders = List<String>.from(saved);
      _expandedSubfolders.addAll(_customFolders);
    });
  }

  Future<void> _createCustomSubfolder() async {
    final controller = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Neuer Unterordner'),
        content: TextField(
          key: const Key('new_manual_folder_field'),
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Ordnername',
            hintText: 'z. B. Haushalt & Geräte',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (val) => Navigator.pop(dialogContext, val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            key: const Key('confirm_new_manual_folder_button'),
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Anlegen'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (created == null || created.isEmpty) return;
    final cleanName = created.replaceAll('/', '-').trim();
    if (cleanName.isEmpty) return;

    final allExisting = _allOrderedFolders().map((f) => f.toLowerCase()).toSet();
    if (!allExisting.contains(cleanName.toLowerCase())) {
      final prefs = await SharedPreferences.getInstance();
      final updated = [..._customFolders, cleanName];
      await prefs.setStringList(_customFoldersPrefsKey, updated);
      if (!mounted) return;
      setState(() {
        _customFolders = updated;
        _expandedSubfolders.add(cleanName);
      });
    }
    widget.onSelectSubfolder?.call(cleanName);
  }

  Future<void> _showMoveNoteDialog(NoteModel note) async {
    if (widget.onMoveNoteToFolder == null) return;
    final folders = _allOrderedFolders();
    final currentFolder = resolveManualSubfolder(note);

    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Anleitung in Ordner verschieben'),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final folder in folders)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      folder == currentFolder
                          ? Icons.folder_open
                          : Icons.folder_outlined,
                      color: folder == currentFolder
                          ? Theme.of(dialogContext).colorScheme.primary
                          : null,
                    ),
                    title: Text(folder),
                    trailing: folder == currentFolder
                        ? const Icon(Icons.check, size: 18)
                        : null,
                    onTap: () => Navigator.pop(dialogContext, folder),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Abbrechen'),
          ),
        ],
      ),
    );

    if (chosen == null || chosen.isEmpty) return;
    await widget.onMoveNoteToFolder!(note, chosen);
    if (mounted) {
      setState(() {
        _expandedSubfolders.add(chosen);
      });
    }
  }

  List<String> _allOrderedFolders() {
    final result = <String>[...kDefaultManualFolders];
    for (final custom in _customFolders) {
      if (!result.contains(custom)) {
        result.add(custom);
      }
    }
    // Auch Ordner aus bestehenden Notiz-Tags berücksichtigen
    for (final note in widget.manualNotes) {
      final folder = resolveManualSubfolder(note);
      if (folder != 'Allgemein' && !result.contains(folder)) {
        result.add(folder);
      }
    }
    return result;
  }

  Map<String, List<NoteModel>> _groupNotesByFolder() {
    final grouped = <String, List<NoteModel>>{};
    for (final folder in _allOrderedFolders()) {
      grouped[folder] = [];
    }
    for (final note in widget.manualNotes) {
      final folder = resolveManualSubfolder(note);
      grouped.putIfAbsent(folder, () => []).add(note);
    }
    return grouped;
  }

  Future<void> _initRoot() async {
    if (!_canBrowseNative) return;
    setState(() => _isLoading = true);
    try {
      String? root = widget.initialRootPath;
      if (root == null) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.containsKey(_rootPathPrefsKey)) {
          root = prefs.getString(_rootPathPrefsKey);
        } else {
          root = await FilesystemTreeService.getDefaultRootPath();
        }
      }
      if (!mounted) return;
      _rootPath = root;
      if (root != null && root.isNotEmpty) {
        _expandedDirs.add(root);
        await _loadDirectory(root);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadDirectory(String path) async {
    final loader =
        widget.listDirectoryOverride ?? FilesystemTreeService.listDirectory;
    final items = await loader(
      path,
      onlyMarkdownAndText: _onlyMarkdownAndText,
    );
    if (!mounted) return;
    setState(() {
      _loadedChildren[path] = items;
    });
  }

  Future<void> _toggleDirectory(String path) async {
    if (_expandedDirs.contains(path)) {
      setState(() {
        _expandedDirs.remove(path);
      });
    } else {
      setState(() {
        _expandedDirs.add(path);
      });
      if (!_loadedChildren.containsKey(path)) {
        await _loadDirectory(path);
      }
    }
  }

  Future<void> _pickFolderOrFiles() async {
    if (_canBrowseNative) {
      final selectedDir = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Ordner für Benutzeranleitungen wählen',
      );
      if (selectedDir == null || selectedDir.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_rootPathPrefsKey, selectedDir);
      if (!mounted) return;
      setState(() {
        _rootPath = selectedDir;
        _loadedChildren.clear();
        _expandedDirs
          ..clear()
          ..add(selectedDir);
        _localFolderExpanded = true;
      });
      await _loadDirectory(selectedDir);
    } else {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: ['md', 'markdown', 'txt'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final added = <FsTreeNode>[];
      for (final f in result.files) {
        if (f.bytes == null) continue;
        final content = utf8.decode(f.bytes!, allowMalformed: true);
        added.add(
          FsTreeNode(
            name: f.name,
            path: 'web://${f.name}',
            isDirectory: false,
            cachedContent: content,
          ),
        );
      }
      if (!mounted || added.isEmpty) return;
      setState(() {
        for (final node in added) {
          _webLoadedFiles.removeWhere((existing) => existing.name == node.name);
          _webLoadedFiles.add(node);
        }
        _localFolderExpanded = true;
      });
    }
  }

  Future<void> _refresh() async {
    if (_rootPath == null) return;
    setState(() {
      _isLoading = true;
      _loadedChildren.clear();
    });
    try {
      await _loadDirectory(_rootPath!);
      for (final dir in List<String>.from(_expandedDirs)) {
        if (dir != _rootPath) {
          await _loadDirectory(dir);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleFileTap(FsTreeNode node) async {
    if (node.cachedContent != null) {
      widget.onOpenLocalFile(node.name, node.cachedContent!);
      return;
    }
    final content = await FilesystemTreeService.readTextFile(node.path);
    if (!mounted) return;
    if (content == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Datei "${node.name}" konnte nicht als Text gelesen werden.',
          ),
        ),
      );
      return;
    }
    widget.onOpenLocalFile(node.name, content);
  }

  String _basename(String path) {
    final parts = path.split(RegExp(r'[/\\]')).where((p) => p.isNotEmpty);
    return parts.isEmpty ? path : parts.last;
  }

  IconData _iconForFile(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.md') || lower.endsWith('.markdown')) {
      return Icons.description_outlined;
    }
    if (lower.endsWith('.txt')) {
      return Icons.article_outlined;
    }
    if (lower.endsWith('.pdf')) {
      return Icons.picture_as_pdf_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }

  List<Widget> _buildNativeTreeWidgets(String dirPath, int depth) {
    final children = _loadedChildren[dirPath];
    if (children == null) {
      return [
        Padding(
          padding: EdgeInsets.only(
            left: 16.0 + depth * 14.0,
            top: 4,
            bottom: 4,
          ),
          child: const Text(
            'Lade…',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
      ];
    }
    if (children.isEmpty) {
      return [
        Padding(
          padding: EdgeInsets.only(
            left: 16.0 + depth * 14.0,
            top: 4,
            bottom: 4,
          ),
          child: Text(
            _onlyMarkdownAndText
                ? 'Keine .md/.txt-Dateien'
                : 'Leerer Ordner',
            style: const TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: Colors.grey,
            ),
          ),
        ),
      ];
    }

    final colorScheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (final node in children) {
      final isExpanded = _expandedDirs.contains(node.path);
      rows.add(
        InkWell(
          key: Key('fs_node_${node.path}'),
          onTap: node.isDirectory
              ? () => _toggleDirectory(node.path)
              : () => _handleFileTap(node),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              8.0 + depth * 14.0,
              5,
              8,
              5,
            ),
            child: Row(
              children: [
                if (node.isDirectory)
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  )
                else
                  const SizedBox(width: 16),
                const SizedBox(width: 2),
                Icon(
                  node.isDirectory
                      ? (isExpanded ? Icons.folder_open : Icons.folder)
                      : _iconForFile(node.name),
                  size: 16,
                  color: node.isDirectory
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    node.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          node.isDirectory ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (node.isDirectory && isExpanded) {
        rows.addAll(_buildNativeTreeWidgets(node.path, depth + 1));
      }
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final groupedManuals = _groupNotesByFolder();

    return Container(
      key: const Key('manuals_filesystem_tree'),
      color: colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Kopfzeile der Dateisystem-Baumansicht
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.4),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.account_tree_outlined,
                  size: 17,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Dateisystem',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  key: const Key('fs_tree_add_folder_button'),
                  tooltip: 'Neuer Unterordner',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.create_new_folder_outlined,
                    size: 17,
                    color: colorScheme.primary,
                  ),
                  onPressed: _createCustomSubfolder,
                ),
                if (_canBrowseNative)
                  IconButton(
                    key: const Key('fs_tree_filter_button'),
                    tooltip: _onlyMarkdownAndText
                        ? 'Alle Dateien anzeigen'
                        : 'Nur .md / .txt anzeigen',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      _onlyMarkdownAndText
                          ? Icons.filter_alt
                          : Icons.filter_alt_outlined,
                      size: 16,
                      color: _onlyMarkdownAndText
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      setState(() {
                        _onlyMarkdownAndText = !_onlyMarkdownAndText;
                      });
                      _refresh();
                    },
                  ),
                IconButton(
                  key: const Key('fs_tree_pick_button'),
                  tooltip: _canBrowseNative
                      ? 'Lokalen Ordner wählen'
                      : 'Lokale Dateien (.md/.txt) laden',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    _canBrowseNative
                        ? Icons.folder_open_outlined
                        : Icons.file_open_outlined,
                    size: 17,
                    color: colorScheme.primary,
                  ),
                  onPressed: _pickFolderOrFiles,
                ),
                if (_canBrowseNative)
                  IconButton(
                    key: const Key('fs_tree_refresh_button'),
                    tooltip: 'Aktualisieren',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.refresh,
                      size: 17,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    onPressed: _refresh,
                  ),
              ],
            ),
          ),

          // Baumstruktur-Inhalt
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              children: [
                // 0. Favoriten / Schnellzugriff ganz oben im Baum
                Builder(
                  builder: (context) {
                    final favorites = widget.manualNotes
                        .where((n) => n.isPinned)
                        .toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          key: const Key('fs_favorites_root'),
                          onTap: () => setState(
                            () => _favoritesExpanded = !_favoritesExpanded,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _favoritesExpanded
                                      ? Icons.keyboard_arrow_down
                                      : Icons.keyboard_arrow_right,
                                  size: 16,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.star_rounded,
                                  size: 16,
                                  color: Colors.amber,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Favoriten (${favorites.length})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_favoritesExpanded)
                          if (favorites.isEmpty)
                            const Padding(
                              padding: EdgeInsets.fromLTRB(28, 2, 8, 4),
                              child: Text(
                                'Stern anklicken für Schnellzugriff',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontStyle: FontStyle.italic,
                                  color: Colors.grey,
                                ),
                              ),
                            )
                          else
                            for (final fav in favorites)
                              InkWell(
                                key: Key('fs_fav_note_${fav.id}'),
                                onTap: () => widget.onOpenNote(fav),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    26,
                                    3,
                                    4,
                                    3,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 14,
                                        color: Colors.amber,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          fav.title.isEmpty
                                              ? 'Unbenannte Notiz'
                                              : fav.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      if (widget.onToggleFavorite != null)
                                        IconButton(
                                          tooltip: 'Aus Favoriten entfernen',
                                          visualDensity: VisualDensity.compact,
                                          constraints: const BoxConstraints(
                                            minWidth: 24,
                                            minHeight: 24,
                                          ),
                                          padding: EdgeInsets.zero,
                                          icon: const Icon(
                                            Icons.close,
                                            size: 13,
                                          ),
                                          onPressed: () =>
                                              widget.onToggleFavorite!(fav),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                      ],
                    );
                  },
                ),

                const Divider(height: 14, indent: 8, endIndent: 8),

                // 1. Wurzelordner "Benutzeranleitungen" mit thematischen Unterordnern
                InkWell(
                  key: const Key('fs_app_manuals_root'),
                  onTap: () {
                    if (widget.selectedSubfolder != null) {
                      widget.onSelectSubfolder?.call(null);
                    } else {
                      setState(() => _appFolderExpanded = !_appFolderExpanded);
                    }
                  },
                  child: Container(
                    color: widget.selectedSubfolder == null
                        ? colorScheme.primaryContainer.withValues(alpha: 0.35)
                        : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => setState(
                            () => _appFolderExpanded = !_appFolderExpanded,
                          ),
                          child: Icon(
                            _appFolderExpanded
                                ? Icons.keyboard_arrow_down
                                : Icons.keyboard_arrow_right,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _appFolderExpanded ? Icons.folder_open : Icons.folder,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Benutzeranleitungen (${widget.manualNotes.length})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (_appFolderExpanded)
                  for (final entry in groupedManuals.entries) ...[
                    _buildSubfolderRow(
                      folderName: entry.key,
                      notes: entry.value,
                      colorScheme: colorScheme,
                    ),
                    if (_expandedSubfolders.contains(entry.key))
                      for (final note in entry.value)
                        _buildAppNoteRow(note, colorScheme),
                  ],

                const Divider(height: 14, indent: 8, endIndent: 8),

                // 2. Releases-Knoten mit allen Versionen aus assets/md/releases.json
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _releasesFuture,
                  builder: (context, snapshot) {
                    final releases = snapshot.data ?? const [];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          key: const Key('fs_releases_root'),
                          onTap: () => setState(
                            () => _releasesFolderExpanded =
                                !_releasesFolderExpanded,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _releasesFolderExpanded
                                      ? Icons.keyboard_arrow_down
                                      : Icons.keyboard_arrow_right,
                                  size: 16,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.new_releases_outlined,
                                  size: 16,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Releases (${releases.length})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_releasesFolderExpanded)
                          for (var idx = 0; idx < releases.length; idx++)
                            _buildReleaseRow(
                              release: releases[idx],
                              isLatest: idx == 0,
                              colorScheme: colorScheme,
                            ),
                      ],
                    );
                  },
                ),

                const Divider(height: 14, indent: 8, endIndent: 8),

                // 2. Lokales Dateisystem (Native: echter Ordnerbaum | Web: geladene Dateien)
                if (_canBrowseNative) ...[
                  InkWell(
                    key: const Key('fs_local_root'),
                    onTap: () => setState(
                      () => _localFolderExpanded = !_localFolderExpanded,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _localFolderExpanded
                                ? Icons.keyboard_arrow_down
                                : Icons.keyboard_arrow_right,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.storage_outlined,
                            size: 16,
                            color: colorScheme.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Tooltip(
                              message: _rootPath ?? '',
                              child: Text(
                                _rootPath != null && _rootPath!.isNotEmpty
                                    ? _basename(_rootPath!)
                                    : 'Lokaler Ordner',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (_localFolderExpanded &&
                      _rootPath != null &&
                      _rootPath!.isNotEmpty)
                    ..._buildNativeTreeWidgets(_rootPath!, 1),
                ] else ...[
                  InkWell(
                    key: const Key('fs_web_local_root'),
                    onTap: () => setState(
                      () => _localFolderExpanded = !_localFolderExpanded,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _localFolderExpanded
                                ? Icons.keyboard_arrow_down
                                : Icons.keyboard_arrow_right,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.computer_outlined,
                            size: 16,
                            color: colorScheme.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Lokale Dateien (${_webLoadedFiles.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_localFolderExpanded) ...[
                    for (final node in _webLoadedFiles)
                      InkWell(
                        key: Key('fs_web_file_${node.name}'),
                        onTap: () => _handleFileTap(node),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(26, 4, 8, 4),
                          child: Row(
                            children: [
                              Icon(
                                _iconForFile(node.name),
                                size: 15,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  node.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 6, 12, 4),
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          textStyle: const TextStyle(fontSize: 12),
                        ),
                        onPressed: _pickFolderOrFiles,
                        icon: const Icon(Icons.file_open_outlined, size: 15),
                        label: const Text('Dateien laden'),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubfolderRow({
    required String folderName,
    required List<NoteModel> notes,
    required ColorScheme colorScheme,
  }) {
    final isExpanded = _expandedSubfolders.contains(folderName);
    final isSelected = widget.selectedSubfolder == folderName;
    return DragTarget<NoteModel>(
      onWillAcceptWithDetails: (details) =>
          widget.onMoveNoteToFolder != null &&
          resolveManualSubfolder(details.data) != folderName,
      onAcceptWithDetails: (details) async {
        if (widget.onMoveNoteToFolder == null) return;
        await widget.onMoveNoteToFolder!(details.data, folderName);
        if (mounted) {
          setState(() {
            _expandedSubfolders.add(folderName);
          });
        }
      },
      builder: (context, candidateData, rejectedData) {
        final isDropHover = candidateData.isNotEmpty;
        return InkWell(
          key: Key('fs_subfolder_$folderName'),
          onTap: () {
            setState(() {
              if (!isExpanded) {
                _expandedSubfolders.add(folderName);
              }
            });
            widget.onSelectSubfolder?.call(isSelected ? null : folderName);
          },
          child: Container(
            decoration: BoxDecoration(
              color: isDropHover
                  ? colorScheme.primaryContainer.withValues(alpha: 0.75)
                  : isSelected
                  ? colorScheme.secondaryContainer.withValues(alpha: 0.65)
                  : null,
              border: isDropHover
                  ? Border.all(color: colorScheme.primary, width: 1.5)
                  : null,
              borderRadius: isDropHover ? BorderRadius.circular(6) : null,
            ),
            padding: const EdgeInsets.fromLTRB(18, 4, 8, 4),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () {
                    setState(() {
                      if (isExpanded) {
                        _expandedSubfolders.remove(folderName);
                      } else {
                        _expandedSubfolders.add(folderName);
                      }
                    });
                  },
                  child: Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    size: 15,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  isDropHover || isExpanded
                      ? Icons.folder_open
                      : Icons.folder_outlined,
                  size: 15,
                  color: isDropHover || isSelected
                      ? colorScheme.primary
                      : colorScheme.secondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    folderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.2,
                      fontWeight: isDropHover || isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (notes.isNotEmpty)
                  Text(
                    '${notes.length}',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildReleaseRow({
    required Map<String, dynamic> release,
    required bool isLatest,
    required ColorScheme colorScheme,
  }) {
    final version = release['version']?.toString() ?? '';
    final title = release['title']?.toString() ?? '';
    return InkWell(
      key: Key('fs_release_$version'),
      onTap: () => _showReleaseDetails(release, isLatest),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 4, 8, 4),
        child: Row(
          children: [
            Icon(
              isLatest ? Icons.star_rounded : Icons.label_outline,
              size: 14,
              color: isLatest
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Tooltip(
                message: 'v$version – $title',
                child: Text(
                  'v$version – $title',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isLatest ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppNoteRow(NoteModel note, ColorScheme colorScheme) {
    final title = note.title.isEmpty ? 'Unbenannte Notiz' : note.title;
    final rowContent = InkWell(
      key: Key('fs_app_note_${note.id}'),
      onTap: () => widget.onOpenNote(note),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(34, 3, 4, 3),
        child: Row(
          children: [
            Icon(
              note.isMarkdown
                  ? Icons.description_outlined
                  : Icons.article_outlined,
              size: 14,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            if (widget.onToggleFavorite != null)
              IconButton(
                key: Key('fs_fav_toggle_${note.id}'),
                tooltip: note.isPinned
                    ? 'Aus Favoriten entfernen'
                    : 'Als Favorit anpinnen',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                padding: EdgeInsets.zero,
                icon: Icon(
                  note.isPinned ? Icons.star_rounded : Icons.star_border,
                  size: 14,
                  color: note.isPinned
                      ? Colors.amber
                      : colorScheme.onSurfaceVariant,
                ),
                onPressed: () => widget.onToggleFavorite!(note),
              ),
            if (widget.onMoveNoteToFolder != null)
              IconButton(
                key: Key('fs_move_note_${note.id}'),
                tooltip: 'In Ordner verschieben (oder per Drag & Drop ziehen)',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.drive_file_move_outline,
                  size: 14,
                  color: colorScheme.onSurfaceVariant,
                ),
                onPressed: () => _showMoveNoteDialog(note),
              ),
          ],
        ),
      ),
    );

    if (widget.onMoveNoteToFolder == null) {
      return rowContent;
    }

    return Draggable<NoteModel>(
      data: note,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(8),
        color: colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.description_outlined,
                size: 14,
                color: colorScheme.onPrimaryContainer,
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 190),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: rowContent),
      child: rowContent,
    );
  }
}
