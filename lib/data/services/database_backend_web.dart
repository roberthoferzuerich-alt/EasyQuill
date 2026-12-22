import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/note_model.dart';
import 'database_backend.dart';

DatabaseBackend createDatabaseBackend() => WebDatabaseBackend();

class WebDatabaseBackend implements DatabaseBackend {
  static const String _prefsKey = 'easy_quill_web_notes';

  final List<NoteModel> _notes = [];
  int _nextId = 1;
  final StreamController<List<NoteModel>> _notesStreamController =
      StreamController<List<NoteModel>>.broadcast();

  @override
  Stream<List<NoteModel>> get notesStream => _notesStreamController.stream;

  @override
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_prefsKey);
    _notes.clear();
    _nextId = 1;
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(jsonStr);
        for (final item in list) {
          final note = NoteModel.fromJson(item as Map<String, dynamic>);
          _notes.add(note);
          if (note.id >= _nextId) {
            _nextId = note.id + 1;
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = _notes.map((n) => n.toJson()).toList();
    await prefs.setString(_prefsKey, jsonEncode(jsonList));
    if (!_notesStreamController.isClosed) {
      _notesStreamController.add(List.from(_notes));
    }
  }

  @override
  Future<List<NoteModel>> getAllNotes() async => List.from(_notes);

  @override
  Future<void> saveNote(NoteModel note) async {
    if (note.id == NoteModel.autoIncrementId || note.id <= 0) {
      note.id = _nextId++;
      _notes.add(note);
    } else {
      final index = _notes.indexWhere((n) => n.id == note.id);
      if (index >= 0) {
        _notes[index] = note;
      } else {
        _notes.add(note);
        if (note.id >= _nextId) {
          _nextId = note.id + 1;
        }
      }
    }
    await _persist();
  }

  @override
  Future<void> deleteNote(int id) async {
    _notes.removeWhere((n) => n.id == id);
    await _persist();
  }

  @override
  Future<void> replaceAllNotes(List<NoteModel> notes) async {
    _notes.clear();
    _nextId = 1;
    for (final note in notes) {
      if (note.id == NoteModel.autoIncrementId || note.id <= 0) {
        note.id = _nextId++;
      } else if (note.id >= _nextId) {
        _nextId = note.id + 1;
      }
      _notes.add(note);
    }
    await _persist();
  }

  @override
  Future<String> getStoragePath() async {
    return 'Browser-Speicher (LocalStorage → $_prefsKey)';
  }

  @override
  Future<void> createBackup(String targetPath) async {}

  @override
  Future<Uint8List> getBackupBytes() async => Uint8List(0);

  @override
  Future<String> getBackupsDirectoryPath() async {
    throw UnsupportedError('Local backup directory not supported on web.');
  }

  @override
  Future<String> createLocalBackup({String prefix = 'backup'}) async {
    throw UnsupportedError('Local backup creation not supported on web.');
  }

  @override
  Future<List<String>> getLocalBackupPaths() async => [];

  @override
  Future<void> deleteBackup(String path) async {}

  @override
  Future<bool> restoreBackup(String backupPath) async => false;
}
