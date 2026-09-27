import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/services/database_service.dart';

class TagsScreen extends StatefulWidget {
  const TagsScreen({super.key});

  @override
  State<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends State<TagsScreen> {
  final DatabaseService _databaseService = DatabaseService();
  List<String> _tags = [];

  @override
  void initState() {
    super.initState();
    _loadTags();
  }

  Future<void> _loadTags() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _tags =
          prefs.getStringList('user_categories') ??
          ['Privatleben', 'Einkaufen'];
    });
  }

  Future<void> _saveTags(List<String> updatedTags) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('user_categories', updatedTags);
    setState(() {
      _tags = updatedTags;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Tags verwalten',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: _tags.isEmpty
          ? const Center(
              child: Text(
                'Keine Tags vorhanden.',
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _tags.length,
              itemBuilder: (context, index) {
                final tag = _tags[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: const Icon(Icons.label, color: Colors.amber),
                    title: Text(
                      tag,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit_outlined,
                            color: Colors.blue,
                          ),
                          onPressed: () => _showEditTagDialog(tag),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          onPressed: () => _showDeleteTagDialog(tag),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddTagDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showAddTagDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Neuen Tag erstellen'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Name des Tags'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Abbrechen',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () {
              final newTag = controller.text.trim();
              if (newTag.isNotEmpty && !_tags.contains(newTag)) {
                _saveTags([..._tags, newTag]);
                Navigator.pop(context);
              }
            },
            child: const Text(
              'Hinzufügen',
              style: TextStyle(color: Colors.amber),
            ),
          ),
        ],
      ),
    );
  }

  void _showEditTagDialog(String oldTag) {
    final controller = TextEditingController(text: oldTag);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tag umbenennen'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Neuer Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Abbrechen',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () async {
              final newTag = controller.text.trim();
              if (newTag.isNotEmpty &&
                  newTag != oldTag &&
                  !_tags.contains(newTag)) {
                // 1. In den Einstellungen (SharedPreferences) umbenennen
                final updatedTags = _tags
                    .map((t) => t == oldTag ? newTag : t)
                    .toList();
                await _saveTags(updatedTags);

                // 2. In allen bestehenden Notizen umbenennen
                final allNotes = await _databaseService.getAllNotes();
                for (final note in allNotes) {
                  if (note.tags.contains(oldTag)) {
                    note.tags = List.from(note.tags)
                      ..remove(oldTag)
                      ..add(newTag);
                    await _databaseService.saveNote(note);
                  }
                }
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text(
              'Speichern',
              style: TextStyle(color: Colors.amber),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteTagDialog(String tag) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tag löschen?'),
        content: Text(
          'Möchtest du den Tag "$tag" wirklich löschen?\n\nEr wird auch aus allen bestehenden Notizen entfernt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Abbrechen',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () async {
              // 1. Aus den Einstellungen (SharedPreferences) löschen
              final updatedTags = List<String>.from(_tags)..remove(tag);
              await _saveTags(updatedTags);

              // 2. Aus allen bestehenden Notizen löschen
              final allNotes = await _databaseService.getAllNotes();
              for (final note in allNotes) {
                if (note.tags.contains(tag)) {
                  note.tags = List.from(note.tags)..remove(tag);
                  await _databaseService.saveNote(note);
                }
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Löschen', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
