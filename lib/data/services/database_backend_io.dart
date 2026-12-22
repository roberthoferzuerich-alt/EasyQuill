import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import '../models/note_model.dart';
import 'database_backend.dart';

DatabaseBackend createDatabaseBackend() => IoDatabaseBackend();

class IoDatabaseBackend implements DatabaseBackend {
  late Isar _isar;
  StreamSubscription<void>? _isarWatcher;
  final StreamController<List<NoteModel>> _notesStreamController =
      StreamController<List<NoteModel>>.broadcast();

  @override
  Stream<List<NoteModel>> get notesStream => _notesStreamController.stream;

  void _attachIsarWatcher() {
    _isarWatcher?.cancel();
    _isarWatcher = _isar.noteModels.watchLazy().listen((_) async {
      final notes = await _isar.noteModels.where().findAll();
      if (!_notesStreamController.isClosed) {
        _notesStreamController.add(notes);
      }
    });
  }

  @override
  Future<void> initialize() async {
    final dir = await getApplicationDocumentsDirectory();
    _isar = await Isar.open([NoteModelSchema], directory: dir.path);
    _attachIsarWatcher();
  }

  @override
  Future<List<NoteModel>> getAllNotes() async {
    return await _isar.noteModels.where().findAll();
  }

  @override
  Future<void> saveNote(NoteModel note) async {
    await _isar.writeTxn(() async {
      await _isar.noteModels.put(note);
    });
  }

  @override
  Future<void> deleteNote(int id) async {
    await _isar.writeTxn(() async {
      await _isar.noteModels.delete(id);
    });
  }

  @override
  Future<void> replaceAllNotes(List<NoteModel> notes) async {
    await _isar.writeTxn(() async {
      await _isar.noteModels.clear();
      for (final note in notes) {
        await _isar.noteModels.put(note);
      }
    });
  }

  @override
  Future<String> getStoragePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}${Platform.pathSeparator}default.isar';
  }

  @override
  Future<void> createBackup(String targetPath) async {
    final file = File(targetPath);
    if (await file.exists()) {
      await file.delete();
    }
    await _isar.copyToFile(targetPath);
  }

  @override
  Future<Uint8List> getBackupBytes() async {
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

  @override
  Future<String> getBackupsDirectoryPath() async {
    final docDir = await getApplicationDocumentsDirectory();
    final backupsDir = Directory('${docDir.path}/backups');
    if (!await backupsDir.exists()) {
      await backupsDir.create(recursive: true);
    }
    return backupsDir.path;
  }

  @override
  Future<String> createLocalBackup({String prefix = 'backup'}) async {
    final backupsDirPath = await getBackupsDirectoryPath();
    final now = DateTime.now();
    final year = now.year;
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    final second = now.second.toString().padLeft(2, '0');
    final filename =
        '${prefix}_${year}_${month}_${day}_${hour}_${minute}_$second.isar';
    final backupPath = '$backupsDirPath/$filename';

    await _isar.copyToFile(backupPath);
    return backupPath;
  }

  @override
  Future<List<String>> getLocalBackupPaths() async {
    final backupsDirPath = await getBackupsDirectoryPath();
    final backupsDir = Directory(backupsDirPath);
    if (!await backupsDir.exists()) return [];

    final entities = await backupsDir.list().toList();
    final files = entities
        .whereType<File>()
        .where((f) => f.path.endsWith('.isar'))
        .toList();

    final modifiedTimes = <String, DateTime>{};
    for (final file in files) {
      modifiedTimes[file.path] = await file.lastModified();
    }

    files.sort(
      (a, b) => modifiedTimes[b.path]!.compareTo(modifiedTimes[a.path]!),
    );
    return files.map((f) => f.path).toList();
  }

  @override
  Future<void> deleteBackup(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<bool> restoreBackup(String backupPath) async {
    final backupFile = File(backupPath);
    if (!await backupFile.exists() || await backupFile.length() == 0) {
      return false;
    }

    final dir = await getApplicationDocumentsDirectory();
    final dbFile = File('${dir.path}/default.isar');
    final rollbackFile = File('${dir.path}/default.isar.rollback');

    try {
      await _isarWatcher?.cancel();
      _isarWatcher = null;
      await _isar.close();

      if (await rollbackFile.exists()) {
        await rollbackFile.delete();
      }
      if (await dbFile.exists()) {
        await dbFile.copy(rollbackFile.path);
        await dbFile.delete();
      }

      await backupFile.copy(dbFile.path);
      _isar = await Isar.open([NoteModelSchema], directory: dir.path);

      if (await rollbackFile.exists()) {
        await rollbackFile.delete();
      }
      _attachIsarWatcher();
      final notes = await _isar.noteModels.where().findAll();
      if (!_notesStreamController.isClosed) {
        _notesStreamController.add(notes);
      }
      return true;
    } catch (_) {
      try {
        if (await dbFile.exists()) {
          await dbFile.delete();
        }
        if (await rollbackFile.exists()) {
          await rollbackFile.rename(dbFile.path);
        }
        _isar = await Isar.open([NoteModelSchema], directory: dir.path);
        _attachIsarWatcher();
      } catch (_) {}
      return false;
    }
  }
}
