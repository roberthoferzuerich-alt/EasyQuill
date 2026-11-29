import 'package:flutter/material.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';
import '../../editor/screens/editor_screen.dart';
import '../../editor/screens/markdown_editor_screen.dart';

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  final DatabaseService _databaseService = DatabaseService();

  late Stream<List<NoteModel>> _notesStream;

  @override
  void initState() {
    super.initState();
    _notesStream = _databaseService.listenToNotes();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Archiv',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: StreamBuilder<List<NoteModel>>(
        stream: _notesStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // Hole NUR Notizen, die archiviert, aber NICHT gelöscht sind
          final archivedNotes = (snapshot.data ?? [])
              .where((n) => n.isArchived && !n.isDeleted)
              .toList();

          if (archivedNotes.isEmpty) {
            return const Center(
              child: Text(
                'Das Archiv ist leer.',
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: archivedNotes.length,
            itemBuilder: (context, index) {
              final note = archivedNotes[index];
              final isDarkCard =
                  Color(note.backgroundColor).computeLuminance() < 0.5;
              final cardTextColor = isDarkCard ? Colors.white : Colors.black87;
              final cardSubColor = isDarkCard ? Colors.white70 : Colors.black54;
              return Card(
                color: Color(note.backgroundColor),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    note.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: cardTextColor,
                    ),
                  ),
                  subtitle: Text(
                    note.toQuillDocument().toPlainText(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cardSubColor),
                  ),
                  onTap: () {
                    // Archivierte Notizen können trotzdem angesehen/bearbeitet werden
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => note.isMarkdown
                            ? MarkdownEditorScreen(note: note)
                            : EditorScreen(note: note),
                      ),
                    );
                  },
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.unarchive,
                          color: cardTextColor,
                        ),
                        tooltip: 'Aus Archiv wiederherstellen',
                        onPressed: () {
                          note.isArchived = false;
                          _databaseService.saveNote(note);
                        },
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        tooltip: 'In den Papierkorb',
                        onPressed: () {
                          note.isDeleted =
                              true; // In den Papierkorb verschieben
                          _databaseService.saveNote(note);
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
