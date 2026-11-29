import 'package:flutter/material.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';

class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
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
          'Papierkorb',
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

          // Hole NUR Notizen, die als gelöscht markiert sind
          final deletedNotes = (snapshot.data ?? [])
              .where((n) => n.isDeleted)
              .toList();

          if (deletedNotes.isEmpty) {
            return const Center(
              child: Text(
                'Der Papierkorb ist leer.',
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: deletedNotes.length,
            itemBuilder: (context, index) {
              final note = deletedNotes[index];
              final isDarkCard =
                  Color(note.backgroundColor).computeLuminance() < 0.5;
              final cardTextColor = isDarkCard ? Colors.white : Colors.black87;
              final cardSubColor = isDarkCard ? Colors.white70 : Colors.black54;
              return Card(
                color: Color(
                  note.backgroundColor,
                ).withValues(alpha: 0.6), // Leicht ausgegraut
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    note.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.lineThrough,
                      color: cardTextColor,
                    ),
                  ),
                  subtitle: Text(
                    note.toQuillDocument().toPlainText(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cardSubColor),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.restore, color: Colors.green),
                        tooltip: 'Wiederherstellen',
                        onPressed: () {
                          note.isDeleted = false; // Zurücksetzen
                          _databaseService.saveNote(note);
                        },
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_forever,
                          color: Colors.red,
                        ),
                        tooltip: 'Endgültig löschen',
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Endgültig löschen?'),
                              content: const Text(
                                'Diese Notiz wird unwiderruflich aus der Datenbank gelöscht.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Abbrechen'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    _databaseService.deleteNote(
                                      note.id,
                                    ); // Jetzt wird endgültig gelöscht!
                                    Navigator.pop(context);
                                  },
                                  child: const Text(
                                    'Löschen',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ),
                              ],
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
        },
      ),
    );
  }
}
