import 'package:flutter/material.dart';
import '../../../data/models/note_model.dart';
import '../../editor/screens/editor_screen.dart';
import '../../editor/screens/markdown_editor_screen.dart';

class NoteSearchDelegate extends SearchDelegate<NoteModel?> {
  final List<NoteModel> notes;

  NoteSearchDelegate(this.notes);

  @override
  String get searchFieldLabel => 'Notizen durchsuchen...';

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () => query = '', // Leert die Sucheingabe
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null), // Schließt die Suche
    );
  }

  @override
  Widget buildResults(BuildContext context) => _buildSearchResults(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildSearchResults(context);

  Widget _buildSearchResults(BuildContext context) {
    // Filtere die Liste anhand des Titels und des reinen Text-Inhalts
    final filteredNotes = notes.where((note) {
      final titleMatch = note.title.toLowerCase().contains(query.toLowerCase());
      final contentMatch = note
          .toQuillDocument()
          .toPlainText()
          .toLowerCase()
          .contains(query.toLowerCase());
      return titleMatch || contentMatch;
    }).toList();

    if (filteredNotes.isEmpty) {
      return const Center(child: Text('Keine Notizen gefunden.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: filteredNotes.length,
      itemBuilder: (context, index) {
        final note = filteredNotes[index];
        final isDarkCard = Color(note.backgroundColor).computeLuminance() < 0.5;
        final cardTextColor = isDarkCard ? Colors.white : Colors.black87;
        final cardSubColor = isDarkCard ? Colors.white70 : Colors.black54;
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          color: Color(note.backgroundColor),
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
              close(context, null); // Suche verlassen
              if (note.isMarkdown) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MarkdownEditorScreen(note: note),
                  ),
                );
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => EditorScreen(note: note),
                  ),
                );
              }
            },
          ),
        );
      },
    );
  }
}
