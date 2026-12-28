import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/note_model.dart';
import 'database_backend.dart';
import 'database_backend_factory.dart';
import 'markdown_image_store.dart';
import 'notification_service.dart';

class DatabaseService {
  static DatabaseBackend _backend = createDatabaseBackend();

  static const String autoBackupEnabledKey = 'auto_backup_enabled';
  static const String autoBackupIntervalDaysKey = 'auto_backup_interval_days';
  static const String lastAutoBackupKey = 'last_auto_backup_iso';
  static const String autoBackupPrefix = 'auto_backup';
  static const int defaultAutoBackupIntervalDays = 7;
  static const int maxAutoBackups = 5;

  @visibleForTesting
  static void setBackendForTesting(DatabaseBackend backend) {
    _backend = backend;
  }

  // Initialisiere die Datenbank (wird in der main.dart aufgerufen)
  static Future<void> initialize() async {
    await _backend.initialize();
  }

  /// Gibt den aktuellen Speicherpfad der Notizen-Datenbank zurück.
  static Future<String> getStoragePath() async {
    return await _backend.getStoragePath();
  }

  // --- CRUD OPERATIONEN ---

  Future<List<NoteModel>> getAllNotes() async {
    return await _backend.getAllNotes();
  }

  Future<void> saveNote(NoteModel note) async {
    await _backend.saveNote(note);
    await NotificationService.syncNoteReminder(note);
  }

  Future<void> deleteNote(int id) async {
    await _backend.deleteNote(id);
    await NotificationService.cancelReminder(id);
  }

  Stream<List<NoteModel>> listenToNotes() async* {
    yield await getAllNotes();
    yield* _backend.notesStream;
  }

  // --- BACKUP & RESTORE (.isar) ---

  static Future<void> createBackup(String targetPath) async {
    if (kIsWeb) return;
    await _backend.createBackup(targetPath);
  }

  static Future<Uint8List> getBackupBytes() async {
    return await _backend.getBackupBytes();
  }

  static Future<Directory> getBackupsDirectory() async {
    final path = await _backend.getBackupsDirectoryPath();
    return Directory(path);
  }

  static Future<File> createLocalBackup({String prefix = 'backup'}) async {
    final path = await _backend.createLocalBackup(prefix: prefix);
    return File(path);
  }

  static Future<List<File>> getLocalBackups() async {
    final paths = await _backend.getLocalBackupPaths();
    return paths.map(File.new).toList();
  }

  static Future<void> deleteBackup(String path) async {
    if (kIsWeb) return;
    await _backend.deleteBackup(path);
  }

  static Future<bool> restoreBackup(String backupPath) async {
    if (kIsWeb) return false;
    final restored = await _backend.restoreBackup(backupPath);
    if (restored) {
      final notes = await _backend.getAllNotes();
      await NotificationService.rescheduleAllReminders(notes);
    }
    return restored;
  }

  // --- AUTOMATISCHE BACKUPS ---

  static Future<bool> isAutoBackupEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(autoBackupEnabledKey) ?? true;
  }

  static Future<void> setAutoBackupEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(autoBackupEnabledKey, enabled);
  }

  static Future<int> getAutoBackupIntervalDays() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(autoBackupIntervalDaysKey) ??
        defaultAutoBackupIntervalDays;
  }

  static Future<void> setAutoBackupIntervalDays(int days) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(autoBackupIntervalDaysKey, days.clamp(1, 30));
  }

  static Future<DateTime?> getLastAutoBackupTime() async {
    final prefs = await SharedPreferences.getInstance();
    final iso = prefs.getString(lastAutoBackupKey);
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  /// Erstellt automatisch ein lokales Backup, wenn das Intervall abgelaufen ist,
  /// und behält maximal [maxAutoBackups] automatische Sicherungen.
  static Future<File?> runAutoBackupIfDue({DateTime? now}) async {
    if (kIsWeb) return null;
    final enabled = await isAutoBackupEnabled();
    if (!enabled) return null;

    final current = now ?? DateTime.now();
    final intervalDays = await getAutoBackupIntervalDays();
    final lastBackup = await getLastAutoBackupTime();

    if (lastBackup != null &&
        current.difference(lastBackup) < Duration(days: intervalDays)) {
      return null;
    }

    final notes = await _backend.getAllNotes();
    if (notes.isEmpty) return null;

    final createdPath =
        await _backend.createLocalBackup(prefix: autoBackupPrefix);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lastAutoBackupKey, current.toIso8601String());

    await _pruneOldAutoBackups();
    return File(createdPath);
  }

  static Future<void> _pruneOldAutoBackups() async {
    final allPaths = await _backend.getLocalBackupPaths();
    final autoPaths = allPaths.where((p) {
      final name = p.split('/').last.split('\\').last;
      return name.startsWith('${autoBackupPrefix}_') && name.endsWith('.isar');
    }).toList();

    if (autoPaths.length <= maxAutoBackups) return;
    for (final oldPath in autoPaths.skip(maxAutoBackups)) {
      await _backend.deleteBackup(oldPath);
    }
  }

  // --- DATENBANK-UNABHÄNGIGER JSON EXPORT / IMPORT ---

  static Map<String, dynamic> _noteToPortableJson(NoteModel note) {
    final map = note.toJson();
    if (note.isMarkdown && note.markdownText.contains(MarkdownImageStore.schemePrefix)) {
      map['markdownText'] = MarkdownImageStore.expandReferences(note.markdownText);
    }
    return map;
  }

  static Future<String> exportNotesToJson() async {
    await MarkdownImageStore.initialize();
    final notes = await _backend.getAllNotes();
    return exportNotesListToJson(notes);
  }

  /// Exportiert eine gezielte Auswahl von Notizen (z. B. nur Geschichten für Zoe/Jil)
  /// inkl. eingebetteter Bilder (`eqimg://` -> `data:image/...`) als portables JSON-Paket.
  static Future<String> exportNotesListToJson(List<NoteModel> notes) async {
    await MarkdownImageStore.initialize();
    final payload = {
      'format': 'easy_quill_backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'count': notes.length,
      'notes': notes.map(_noteToPortableJson).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Exportiert eine einzelne Notiz als kompatibles JSON-Paket (z. B. für Android → WebApp).
  static String exportSingleNoteToJson(NoteModel note) {
    final payload = {
      'format': 'easy_quill_backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'count': 1,
      'notes': [_noteToPortableJson(note)],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parst Notizen aus einem EasyQuill-JSON-Export (Backup-Datei, Transfer-Paket,
  /// Einzelnotiz oder direkt aus einem KI-Chat kopierter ```json ... ```-Block),
  /// ohne sie direkt zu speichern – ideal für Vorschau & Einzelauswahl.
  static List<NoteModel> parseNotesFromJson(String jsonContent) {
    var cleaned = jsonContent.trim();
    // Optionalen Markdown-Code-Fence (```json ... ```) aus KI-Chats entfernen
    final fenceMatch = RegExp(
      r'^```(?:json)?\s*\r?\n([\s\S]*?)\r?\n```\s*$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (fenceMatch != null) {
      cleaned = fenceMatch.group(1)!.trim();
    } else if (!cleaned.startsWith('{') && !cleaned.startsWith('[')) {
      // Falls vor/nach dem JSON-Block noch erklärender Chat-Text steht, den JSON-Block extrahieren
      final embeddedFence = RegExp(
        r'```json\s*\r?\n([\s\S]*?)\r?\n```',
        caseSensitive: false,
      ).firstMatch(cleaned);
      if (embeddedFence != null) {
        cleaned = embeddedFence.group(1)!.trim();
      }
    }

    final decoded = jsonDecode(cleaned);
    List<dynamic> rawNotes;
    if (decoded is Map<String, dynamic> && decoded['notes'] is List) {
      rawNotes = decoded['notes'] as List<dynamic>;
    } else if (decoded is List) {
      rawNotes = decoded;
    } else if (decoded is Map<String, dynamic> &&
        (decoded.containsKey('title') ||
            decoded.containsKey('contentJson') ||
            decoded.containsKey('markdownText'))) {
      rawNotes = [decoded];
    } else {
      throw const FormatException('Ungültiges EasyQuill-JSON-Format.');
    }

    final parsedNotes = <NoteModel>[];
    for (final item in rawNotes) {
      if (item is Map<String, dynamic>) {
        parsedNotes.add(NoteModel.fromJson(item));
      }
    }
    return parsedNotes;
  }

  /// Speichert eine ausgewählte Liste von Notizen als neue Einträge.
  static Future<int> importSelectedNotes(List<NoteModel> notes) async {
    for (final note in notes) {
      final copy = NoteModel.fromJson(note.toJson())
        ..id = NoteModel.autoIncrementId;
      if (copy.isMarkdown && copy.markdownText.contains('data:image/')) {
        copy.markdownText = await MarkdownImageStore.compactInlineDataUrls(
          copy.markdownText,
        );
      }
      await _backend.saveNote(copy);
    }
    final allNotes = await _backend.getAllNotes();
    await NotificationService.rescheduleAllReminders(allNotes);
    return notes.length;
  }

  /// Importiert Notizen aus einer JSON-Exportdatei.
  /// Bei [replaceExisting] = true werden alle bestehenden Notizen ersetzt,
  /// andernfalls werden die importierten Notizen als neue Einträge hinzugefügt.
  static Future<int> importNotesFromJson(
    String jsonContent, {
    bool replaceExisting = false,
  }) async {
    final parsedNotes = parseNotesFromJson(jsonContent);
    for (final note in parsedNotes) {
      if (!replaceExisting) {
        note.id = NoteModel.autoIncrementId;
      }
      if (note.isMarkdown && note.markdownText.contains('data:image/')) {
        note.markdownText = await MarkdownImageStore.compactInlineDataUrls(
          note.markdownText,
        );
      }
    }

    if (replaceExisting) {
      await _backend.replaceAllNotes(parsedNotes);
    } else {
      for (final note in parsedNotes) {
        await _backend.saveNote(note);
      }
    }

    final allNotes = await _backend.getAllNotes();
    await NotificationService.rescheduleAllReminders(allNotes);
    return parsedNotes.length;
  }
}
