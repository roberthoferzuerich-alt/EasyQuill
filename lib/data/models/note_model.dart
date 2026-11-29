import 'dart:convert';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import 'note_model_io.dart' if (dart.library.js_interop) 'note_model_web.dart';
export 'note_model_io.dart' if (dart.library.js_interop) 'note_model_web.dart';

// Extension für die einfache Konvertierung zwischen NoteModel und Flutter Quill
extension NoteModelMapping on NoteModel {
  // Wandelt den gespeicherten JSON-String in ein Quill-Dokument um
  quill.Document toQuillDocument() {
    // Wenn es Markdown ist, packen wir den reinen Text als Fallback in ein Dummy-Quill-Dokument
    // (damit die Vorschau auf den Kacheln und bei der Suche weiterhin funktioniert!)
    if (isMarkdown) {
      final doc = quill.Document();
      if (markdownText.isNotEmpty) doc.insert(0, markdownText);
      return doc;
    }

    if (contentJson.isEmpty) {
      return quill.Document();
    }
    try {
      final List<dynamic> json = jsonDecode(contentJson);
      return quill.Document.fromJson(json);
    } catch (e) {
      // Falls etwas schiefgeht, leeres Dokument zurückgeben
      return quill.Document();
    }
  }

  // Aktualisiert den JSON-String basierend auf dem aktuellen Editor-Inhalt
  void updateContentFromQuill(quill.Document doc) {
    final List<dynamic> json = doc.toDelta().toJson();
    contentJson = jsonEncode(json);
    updatedAt = DateTime.now();
  }
}
