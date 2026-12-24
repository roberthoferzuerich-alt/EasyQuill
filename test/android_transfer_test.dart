import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/data/services/database_backend.dart';
import 'package:easy_quill/data/services/database_service.dart';
import 'package:easy_quill/data/services/pi_sync_service.dart';
import 'package:easy_quill/features/settings/screens/android_transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryBackend implements DatabaseBackend {
  final List<NoteModel> _notes = [];
  int _nextId = 1;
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
    _notes
      ..clear()
      ..addAll(notes);
    _controller.add(List.from(_notes));
  }

  @override
  Future<String> getStoragePath() async => '/tmp/default.isar';

  @override
  Future<void> createBackup(String targetPath) async {}

  @override
  Future<Uint8List> getBackupBytes() async => Uint8List(0);

  @override
  Future<String> getBackupsDirectoryPath() async => '/tmp';

  @override
  Future<String> createLocalBackup({String prefix = 'backup'}) async =>
      '/tmp/$prefix.isar';

  @override
  Future<List<String>> getLocalBackupPaths() async => [];

  @override
  Future<void> deleteBackup(String path) async {}

  @override
  Future<bool> restoreBackup(String backupPath) async => true;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    DatabaseService.setBackendForTesting(_InMemoryBackend());
    await DatabaseService.initialize();
  });

  test('exportSingleNoteToJson and parseNotesFromJson roundtrip cleanly', () {
    final note = NoteModel(
      title: 'Android Notiz',
      contentJson: '',
      createdAt: DateTime(2026, 12, 12),
      updatedAt: DateTime(2026, 12, 12),
      isMarkdown: true,
      markdownText: '# Hallo aus Android\n\n- Punkt 1',
      tags: ['Privatleben'],
      backgroundColor: 0xFFFFFDE7,
    );

    final json = DatabaseService.exportSingleNoteToJson(note);
    final parsed = DatabaseService.parseNotesFromJson(json);

    expect(parsed, hasLength(1));
    expect(parsed.first.title, 'Android Notiz');
    expect(parsed.first.isMarkdown, isTrue);
    expect(parsed.first.markdownText, '# Hallo aus Android\n\n- Punkt 1');
    expect(parsed.first.tags, ['Privatleben']);
    expect(parsed.first.backgroundColor, 0xFFFFFDE7);
  });

  testWidgets('AndroidTransferScreen parses pasted JSON and imports selected note', (
    WidgetTester tester,
  ) async {
    final sampleNote = NoteModel(
      title: 'Vom Tablet kopiert',
      contentJson: '',
      createdAt: DateTime(2026, 12, 12),
      updatedAt: DateTime(2026, 12, 12),
      isMarkdown: true,
      markdownText: 'Inhalt vom Android-Gerät',
    );
    final json = DatabaseService.exportSingleNoteToJson(sampleNote);

    await tester.pumpWidget(const MaterialApp(home: AndroidTransferScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Android ↔ WebApp kopieren'), findsOneWidget);
    expect(find.byKey(const Key('pi_sync_card')), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('transfer_paste_field')), json);
    await tester.ensureVisible(find.byKey(const Key('transfer_parse_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer_parse_button')));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(find.text('Vom Tablet kopiert'), findsOneWidget);
    expect(find.text('1 Beitrag übernehmen'), findsOneWidget);
  });

  test('PiSyncService uploads and downloads JSON with token header', () async {
    String? storedBody;
    String? receivedToken;

    final mockClient = MockClient((request) async {
      receivedToken = request.headers['X-EasyQuill-Token'];
      if (request.method == 'POST' && request.url.path == '/sync') {
        storedBody = request.body;
        return http.Response(
          jsonEncode({
            'ok': true,
            'count': 2,
            'savedTo': '/tmp/easyquill_sync.json',
          }),
          200,
        );
      }
      if (request.method == 'GET' && request.url.path == '/sync') {
        return http.Response(storedBody ?? '{}', 200);
      }
      return http.Response('Not found', 404);
    });

    final uploadRes = await PiSyncService.uploadJson(
      baseUrl: 'http://192.168.1.50:8765/',
      jsonPayload: '{"notes":[{"title":"Test"}]}',
      token: 'geheim',
      client: mockClient,
    );
    expect(uploadRes.count, 2);
    expect(uploadRes.savedTo, '/tmp/easyquill_sync.json');
    expect(receivedToken, 'geheim');

    final downloaded = await PiSyncService.downloadJson(
      baseUrl: 'http://192.168.1.50:8765',
      token: 'geheim',
      client: mockClient,
    );
    expect(downloaded, '{"notes":[{"title":"Test"}]}');
  });
}
