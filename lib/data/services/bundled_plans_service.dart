import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/note_model.dart';
import 'database_service.dart';

/// Importiert die mitgelieferten Implementierungspläne (`assets/md/plans/`)
/// einmalig und duplikatfrei in EasyQuill unter
/// `Benutzeranleitungen/Implementierungspläne`.
class BundledPlansService {
  static const String _seededPrefsKey = 'bundled_plans_seeded_v1';
  static const String plansAssetBase = 'assets/md/plans/';
  static const String manualsCategory = 'Benutzeranleitungen';
  static const String plansSubfolderTag =
      'Benutzeranleitungen/Implementierungspläne';

  /// Lädt die Index-Liste der gebündelten Implementierungspläne.
  static Future<List<Map<String, dynamic>>> loadIndex() async {
    final raw = await rootBundle.loadString('${plansAssetBase}index.json');
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded.whereType<Map<String, dynamic>>().toList();
  }

  /// Legt fehlende gebündelte Implementierungspläne einmalig in der Datenbank an.
  /// Gibt die Anzahl neu angelegter Einträge zurück.
  static Future<int> seedIfNeeded({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!force && (prefs.getBool(_seededPrefsKey) ?? false)) {
      return 0;
    }

    final db = DatabaseService();
    final existingNotes = await db.getAllNotes();
    final existingTitles = existingNotes
        .where((n) => !n.isDeleted)
        .map((n) => n.title.trim().toLowerCase())
        .toSet();

    final entries = await loadIndex();
    var created = 0;
    final now = DateTime.now();

    for (final entry in entries) {
      final title = (entry['title'] as String? ?? '').trim();
      final file = (entry['file'] as String? ?? '').trim();
      final project = (entry['project'] as String? ?? '').trim();
      if (title.isEmpty || file.isEmpty) continue;
      if (existingTitles.contains(title.toLowerCase())) continue;

      final content = await rootBundle.loadString('$plansAssetBase$file');
      final tags = <String>[
        manualsCategory,
        plansSubfolderTag,
        if (project.isNotEmpty) project,
      ];

      final note = NoteModel(
        title: title,
        contentJson: '',
        createdAt: now,
        updatedAt: now,
        isMarkdown: true,
        markdownText: content,
        tags: tags,
      );
      await db.saveNote(note);
      existingTitles.add(title.toLowerCase());
      created++;
    }

    await prefs.setBool(_seededPrefsKey, true);
    return created;
  }
}
