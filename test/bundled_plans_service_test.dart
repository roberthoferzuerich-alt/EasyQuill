import 'dart:async';
import 'dart:typed_data';
import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/data/services/bundled_plans_service.dart';
import 'package:easy_quill/data/services/database_backend.dart';
import 'package:easy_quill/data/services/database_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PlansTestBackend implements DatabaseBackend {
  final List<NoteModel> notes = [];
  int _nextId = 1;
  final StreamController<List<NoteModel>> _controller =
      StreamController<List<NoteModel>>.broadcast();

  @override
  Stream<List<NoteModel>> get notesStream => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<List<NoteModel>> getAllNotes() async => List.from(notes);

  @override
  Future<void> saveNote(NoteModel note) async {
    if (note.id == NoteModel.autoIncrementId || note.id <= 0) {
      note.id = _nextId++;
      notes.add(note);
    } else {
      final idx = notes.indexWhere((n) => n.id == note.id);
      if (idx >= 0) {
        notes[idx] = note;
      } else {
        notes.add(note);
      }
    }
    _controller.add(List.from(notes));
  }

  @override
  Future<void> deleteNote(int id) async {
    notes.removeWhere((n) => n.id == id);
    _controller.add(List.from(notes));
  }

  @override
  Future<void> replaceAllNotes(List<NoteModel> newNotes) async {
    notes
      ..clear()
      ..addAll(newNotes);
    _controller.add(List.from(notes));
  }

  @override
  Future<String> getStoragePath() async => '/tmp/default.isar';

  @override
  Future<void> createBackup(String targetPath) async {}

  @override
  Future<Uint8List> getBackupBytes() async => Uint8List(0);

  @override
  Future<String> getBackupsDirectoryPath() async => '/tmp/backups';

  @override
  Future<String> createLocalBackup({String prefix = 'backup'}) async =>
      '/tmp/backups/$prefix.isar';

  @override
  Future<List<String>> getLocalBackupPaths() async => [];

  @override
  Future<void> deleteBackup(String path) async {}

  @override
  Future<bool> restoreBackup(String backupPath) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'BundledPlansService seeds all 11 implementation plans once without duplicates',
    () async {
      SharedPreferences.setMockInitialValues({});
      final backend = _PlansTestBackend();
      DatabaseService.setBackendForTesting(backend);

      final createdFirst = await BundledPlansService.seedIfNeeded();
      expect(createdFirst, 11);
      expect(backend.notes, hasLength(11));
      expect(
        backend.notes.every(
          (n) =>
              n.isMarkdown &&
              n.markdownText.trim().isNotEmpty &&
              n.tags.contains('Benutzeranleitungen') &&
              n.tags.contains('Benutzeranleitungen/Implementierungspläne'),
        ),
        isTrue,
      );

      // Zweiter Aufruf darf nichts doppelt anlegen
      final createdSecond = await BundledPlansService.seedIfNeeded();
      expect(createdSecond, 0);
      expect(backend.notes, hasLength(11));

      // Auch mit force=true dürfen bestehende Titel nicht dupliziert werden
      final createdForce = await BundledPlansService.seedIfNeeded(force: true);
      expect(createdForce, 0);
      expect(backend.notes, hasLength(11));
    },
  );
}
