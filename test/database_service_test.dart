import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/data/services/database_backend.dart';
import 'package:easy_quill/data/services/database_service.dart';
import 'package:easy_quill/data/services/notification_service.dart';
import 'package:easy_quill/data/services/pin_lock_service.dart';

class FakeDatabaseBackend implements DatabaseBackend {
  final List<NoteModel> _notes = [];
  final List<String> backupPaths = [];
  int _nextId = 1;
  int _backupCounter = 0;
  final StreamController<List<NoteModel>> _controller =
      StreamController<List<NoteModel>>.broadcast();

  @override
  Stream<List<NoteModel>> get notesStream => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<List<NoteModel>> getAllNotes() async => List.from(_notes);

  @override
  Future<void> saveNote(NoteModel note) async {
    if (note.id == NoteModel.autoIncrementId || note.id <= 0) {
      note.id = _nextId++;
      _notes.add(note);
    } else {
      final idx = _notes.indexWhere((n) => n.id == note.id);
      if (idx >= 0) {
        _notes[idx] = note;
      } else {
        _notes.add(note);
        if (note.id >= _nextId) _nextId = note.id + 1;
      }
    }
    _controller.add(List.from(_notes));
  }

  @override
  Future<void> deleteNote(int id) async {
    _notes.removeWhere((n) => n.id == id);
    _controller.add(List.from(_notes));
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
    _controller.add(List.from(_notes));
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
  Future<String> createLocalBackup({String prefix = 'backup'}) async {
    _backupCounter++;
    final path = '/tmp/backups/${prefix}_$_backupCounter.isar';
    // Neueste zuerst (analog zu IoDatabaseBackend)
    backupPaths.insert(0, path);
    return path;
  }

  @override
  Future<List<String>> getLocalBackupPaths() async => List.from(backupPaths);

  @override
  Future<void> deleteBackup(String path) async {
    backupPaths.remove(path);
  }

  @override
  Future<bool> restoreBackup(String backupPath) async =>
      backupPaths.contains(backupPath);
}

NoteModel _sampleNote(String title) => NoteModel(
      title: title,
      contentJson: '',
      createdAt: DateTime(2026, 6, 1),
      updatedAt: DateTime(2026, 6, 1),
    );

void main() {
  late FakeDatabaseBackend fakeBackend;
  late DatabaseService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeBackend = FakeDatabaseBackend();
    DatabaseService.setBackendForTesting(fakeBackend);
    service = DatabaseService();
  });

  group('DatabaseService CRUD', () {
    test('saves, retrieves, and deletes notes', () async {
      final note = _sampleNote('Erste Notiz');
      await service.saveNote(note);

      var all = await service.getAllNotes();
      expect(all, hasLength(1));
      expect(all.first.title, 'Erste Notiz');
      expect(all.first.id, greaterThan(0));

      await service.deleteNote(all.first.id);
      all = await service.getAllNotes();
      expect(all, isEmpty);
    });
  });

  group('JSON Export & Import', () {
    test('exports notes to structured JSON and imports (append & replace)',
        () async {
      await service.saveNote(_sampleNote('Notiz A'));
      await service.saveNote(_sampleNote('Notiz B'));

      final exported = await DatabaseService.exportNotesToJson();
      final decoded = jsonDecode(exported) as Map<String, dynamic>;
      expect(decoded['format'], 'easy_quill_backup');
      expect(decoded['version'], 1);
      expect(decoded['count'], 2);

      // Append import adds 2 more notes -> total 4
      final appendedCount = await DatabaseService.importNotesFromJson(
        exported,
        replaceExisting: false,
      );
      expect(appendedCount, 2);
      expect(await service.getAllNotes(), hasLength(4));

      // Replace import restores exact 2 notes
      final replacedCount = await DatabaseService.importNotesFromJson(
        exported,
        replaceExisting: true,
      );
      expect(replacedCount, 2);
      final finalNotes = await service.getAllNotes();
      expect(finalNotes, hasLength(2));
      expect(finalNotes.map((n) => n.title), ['Notiz A', 'Notiz B']);
    });

    test('throws FormatException for invalid JSON structure', () async {
      expect(
        () => DatabaseService.importNotesFromJson('{"invalid": true}'),
        throwsFormatException,
      );
    });
  });

  group('Automatic Backups', () {
    test('skips when disabled or when no notes exist', () async {
      // No notes yet -> returns null
      expect(await DatabaseService.runAutoBackupIfDue(), isNull);

      await service.saveNote(_sampleNote('Notiz'));
      await DatabaseService.setAutoBackupEnabled(false);
      expect(await DatabaseService.runAutoBackupIfDue(), isNull);
    });

    test('creates backup when due, respects interval, and prunes to max 5',
        () async {
      await service.saveNote(_sampleNote('Wichtige Notiz'));
      await DatabaseService.setAutoBackupEnabled(true);
      await DatabaseService.setAutoBackupIntervalDays(7);

      // Manual backup should never be pruned by auto-backup rotation
      await DatabaseService.createLocalBackup(prefix: 'backup');

      final start = DateTime(2026, 1, 1, 10, 0);
      final first = await DatabaseService.runAutoBackupIfDue(now: start);
      expect(first, isNotNull);

      // 3 days later (< 7 days interval) -> skipped
      final tooEarly = await DatabaseService.runAutoBackupIfDue(
        now: start.add(const Duration(days: 3)),
      );
      expect(tooEarly, isNull);

      // Trigger 6 more auto-backups (total 7) -> only 5 auto + 1 manual remain
      for (var i = 1; i <= 6; i++) {
        final created = await DatabaseService.runAutoBackupIfDue(
          now: start.add(Duration(days: 7 * i)),
        );
        expect(created, isNotNull);
      }

      final autoBackups = fakeBackend.backupPaths
          .where((p) => p.contains('auto_backup_'))
          .toList();
      final manualBackups = fakeBackend.backupPaths
          .where((p) => !p.contains('auto_backup_'))
          .toList();

      expect(autoBackups, hasLength(DatabaseService.maxAutoBackups));
      expect(manualBackups, hasLength(1));
    });
  });

  group('NotificationService helpers', () {
    test('notificationIdForNote produces valid positive 32-bit int', () {
      expect(NotificationService.notificationIdForNote(1), 1);
      final largeId = 1 << 40 | 12345;
      final notifId = NotificationService.notificationIdForNote(largeId);
      expect(notifId, greaterThanOrEqualTo(0));
      expect(notifId, lessThanOrEqualTo(0x7FFFFFFF));
    });
  });

  group('PinLockService', () {
    test('sets and verifies PIN hash securely', () async {
      expect(await PinLockService.hasPin(), isFalse);
      await PinLockService.setPin('1234');
      expect(await PinLockService.hasPin(), isTrue);
      expect(await PinLockService.verifyPin('1234'), isTrue);
      expect(await PinLockService.verifyPin('9999'), isFalse);
    });
  });
}
