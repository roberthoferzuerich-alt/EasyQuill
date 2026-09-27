import 'package:flutter/material.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';
import '../../editor/screens/editor_screen.dart';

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
              return Card(
                color: Color(note.backgroundColor),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    note.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    note.toQuillDocument().toPlainText(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    // Archivierte Notizen können trotzdem angesehen/bearbeitet werden
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EditorScreen(note: note),
                      ),
                    );
                  },
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.unarchive,
                          color: Colors.black87,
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
