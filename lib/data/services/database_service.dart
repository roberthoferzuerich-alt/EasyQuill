import 'dart:io';
import 'dart:typed_data';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import '../models/note_model.dart';

class DatabaseService {
  // Eine einzige, geteilte Instanz der Datenbank (Singleton-Muster)
  static late Isar _isar;

  // Initialisiere die Datenbank (wird in der main.dart aufgerufen)
  static Future<void> initialize() async {
    // Holt das korrekte Dokumenten-Verzeichnis des jeweiligen Betriebssystems (iOS/Android)
    final dir = await getApplicationDocumentsDirectory();

    // Öffnet Isar mit unserem NoteModel-Schema
    _isar = await Isar.open([NoteModelSchema], directory: dir.path);
  }

  // --- CRUD OPERATIONEN ---

  // 1. Alle Notizen abrufen (sortiert nach "Angepinnt" und dann nach Aktualisierungsdatum)
  Future<List<NoteModel>> getAllNotes() async {
    return await _isar.noteModels.where().findAll();
  }

  // 2. Eine Notiz speichern oder aktualisieren (Upsert)
  Future<void> saveNote(NoteModel note) async {
    await _isar.writeTxn(() async {
      await _isar.noteModels.put(note);
    });
  }

  // 3. Eine Notiz löschen
  Future<void> deleteNote(int id) async {
    await _isar.writeTxn(() async {
      await _isar.noteModels.delete(id);
    });
  }

  // 4. Echtzeit-Stream: Benachrichtigt die UI automatisch bei Änderungen
  Stream<List<NoteModel>> listenToNotes() async* {
    // Zuerst den aktuellen Datenbestand senden (entspricht fireImmediately)
    yield await getAllNotes();
    // watchLazy() triggert bei absolut jeder Änderung der Collection zuverlässig
    await for (final _ in _isar.noteModels.watchLazy()) {
      yield await getAllNotes();
    }
  }

  // --- BACKUP & RESTORE ---

  // Backup der Isar-Datenbank erstellen
  static Future<void> createBackup(String targetPath) async {
    final file = File(targetPath);
    if (await file.exists()) {
      await file.delete();
    }
    await _isar.copyToFile(targetPath);
  }

  // Holt die Backup-Datenbank als Bytes (wichtig für Android/iOS)
  static Future<Uint8List> getBackupBytes() async {
    final tempDir = await getTemporaryDirectory();
    final tempPath = '${tempDir.path}/temp_backup.isar';
    final tempFile = File(tempPath);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
    await _isar.copyToFile(tempPath);
    final bytes = await tempFile.readAsBytes();
    await tempFile.delete();
    return bytes;
  }

  // Liefert das Verzeichnis für lokale Backups
  static Future<Directory> getBackupsDirectory() async {
    final docDir = await getApplicationDocumentsDirectory();
    final backupsDir = Directory('${docDir.path}/backups');
    if (!await backupsDir.exists()) {
      await backupsDir.create(recursive: true);
    }
    return backupsDir;
  }

  // Erstellt ein neues lokales Backup mit Zeitstempel
  static Future<File> createLocalBackup() async {
    final backupsDir = await getBackupsDirectory();
    final now = DateTime.now();
    final year = now.year;
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    final second = now.second.toString().padLeft(2, '0');
    final filename =
        'backup_${year}_${month}_${day}_${hour}_${minute}_$second.isar';
    final backupFile = File('${backupsDir.path}/$filename');

    await _isar.copyToFile(backupFile.path);
    return backupFile;
  }

  // Liefert alle lokalen Backup-Dateien (neueste zuerst)
  static Future<List<File>> getLocalBackups() async {
    final backupsDir = await getBackupsDirectory();
    if (!await backupsDir.exists()) return [];

    final List<File> files = backupsDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.isar'))
        .toList();

    // Nach Änderungsdatum sortieren (neueste zuerst)
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  // Löscht ein Backup
  static Future<void> deleteBackup(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  // Backup der Isar-Datenbank wiederherstellen
  static Future<bool> restoreBackup(String backupPath) async {
    try {
      final backupFile = File(backupPath);
      if (!await backupFile.exists()) return false;

      // 1. Isar schließen
      await _isar.close();

      // 2. Bestehende Datenbankdatei überschreiben
      final dir = await getApplicationDocumentsDirectory();
      final dbFile = File('${dir.path}/default.isar');

      if (await dbFile.exists()) {
        await dbFile.delete();
      }

      await backupFile.copy(dbFile.path);

      // 3. Isar wieder initialisieren/öffnen
      _isar = await Isar.open([NoteModelSchema], directory: dir.path);
      return true;
    } catch (e) {
      // Im Fehlerfall versuchen, Isar wieder zu öffnen
      try {
        final dir = await getApplicationDocumentsDirectory();
        _isar = await Isar.open([NoteModelSchema], directory: dir.path);
      } catch (_) {}
      return false;
    }
  }
}
