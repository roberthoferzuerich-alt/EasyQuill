import 'dart:typed_data';
import '../models/note_model.dart';

abstract class DatabaseBackend {
  Future<void> initialize();
  Future<List<NoteModel>> getAllNotes();
  Future<void> saveNote(NoteModel note);
  Future<void> deleteNote(int id);
  Future<void> replaceAllNotes(List<NoteModel> notes);
  Stream<List<NoteModel>> get notesStream;

  Future<String> getStoragePath();
  Future<void> createBackup(String targetPath);
  Future<Uint8List> getBackupBytes();
  Future<String> getBackupsDirectoryPath();
  Future<String> createLocalBackup({String prefix = 'backup'});
  Future<List<String>> getLocalBackupPaths();
  Future<void> deleteBackup(String path);
  Future<bool> restoreBackup(String backupPath);
}
