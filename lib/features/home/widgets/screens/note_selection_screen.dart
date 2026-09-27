import 'package:flutter/material.dart';
import '../../../../data/models/note_model.dart';
import '../../../../data/services/database_service.dart';

class NoteSelectionScreen extends StatefulWidget {
  final int styleId;

  const NoteSelectionScreen({super.key, required this.styleId});

  @override
  State<NoteSelectionScreen> createState() => _NoteSelectionScreenState();
}

class _NoteSelectionScreenState extends State<NoteSelectionScreen> {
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
      appBar: AppBar(title: const Text('Wähle eine Notiz')),
      body: StreamBuilder<List<NoteModel>>(
        stream: _notesStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final notes = (snapshot.data ?? [])
              .where((n) => !n.isDeleted && !n.isArchived)
              .toList();

          if (notes.isEmpty) {
            return const Center(
              child: Text(
                'Keine Notizen zum Erstellen eines Widgets verfügbar.',
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: notes.length,
            itemBuilder: (context, index) {
              final note = notes[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(note.title),
                  subtitle: Text(
                    note.toQuillDocument().toPlainText(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    // Platzhalter für die eigentliche Widget-Erstellung
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          "Widget für '${note.title}' mit Stil ${widget.styleId} erstellt (Platzhalter).",
                        ),
                      ),
                    );
                    // Zurück zum Startbildschirm navigieren
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
