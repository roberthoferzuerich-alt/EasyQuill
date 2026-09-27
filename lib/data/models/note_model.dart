import 'dart:convert';
import 'package:isar/isar.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

// Diese Zeile ist essenziell für den Code-Generator (build_runner)
part 'note_model.g.dart';

@collection
class NoteModel {
  Id id = Isar.autoIncrement; // Automatische ID von Isar

  String title;

  // Hier speichern wir das Delta-Format von Quill als JSON-String
  String contentJson;

  // Farbe als Hex-Int (z.B. 0xFFFFA726 für Orange)
  int backgroundColor;

  DateTime createdAt;
  DateTime updatedAt;

  List<String> tags;
  bool isPinned;
  bool isDeleted;
  bool isArchived;
  String fontFamily;
  double fontSizeMultiplier;
  bool isMarkdown;
  String markdownText;
  DateTime? reminderAt;
  String? backgroundPattern;
  double? backgroundOpacity;

  NoteModel({
    required this.title,
    required this.contentJson,
    this.backgroundColor = 0xFFFFFFFF, // Standardmäßig weiß
    required this.createdAt,
    required this.updatedAt,
    this.tags = const [],
    this.isPinned = false,
    this.isDeleted = false,
    this.isArchived = false,
    this.fontFamily = 'Standard',
    this.fontSizeMultiplier = 1.0,
    this.isMarkdown = false,
    this.markdownText = '',
    this.reminderAt,
    this.backgroundPattern,
    this.backgroundOpacity,
  });
}

// Extension für die einfache Konvertierung zwischen Isar und Flutter Quill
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
