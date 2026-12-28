import 'dart:async';
import 'dart:typed_data';
import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/data/services/database_backend.dart';
import 'package:easy_quill/data/services/database_service.dart';
import 'package:easy_quill/features/editor/screens/markdown_editor_screen.dart';
import 'package:easy_quill/features/home/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StoryTestBackend implements DatabaseBackend {
  final List<NoteModel> _notes;
  int _nextId = 10;
  final StreamController<List<NoteModel>> _controller =
      StreamController<List<NoteModel>>.broadcast();

  _StoryTestBackend(List<NoteModel> initial)
    : _notes = List<NoteModel>.from(initial);

  @override
  Stream<List<NoteModel>> get notesStream => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<List<NoteModel>> getAllNotes() async => List<NoteModel>.from(_notes);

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
    _controller.add(List<NoteModel>.from(_notes));
  }

  @override
  Future<void> deleteNote(int id) async {
    _notes.removeWhere((n) => n.id == id);
    _controller.add(List<NoteModel>.from(_notes));
  }

  @override
  Future<void> replaceAllNotes(List<NoteModel> notes) async {
    _notes
      ..clear()
      ..addAll(notes);
    _controller.add(List<NoteModel>.from(_notes));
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
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'bundled_plans_seeded_v1': true,
      'manuals_tree_root_path': '',
    });
  });

  testWidgets(
    'MarkdownEditorScreen allows assigning and reassigning Zoe & Jil on new and existing stories',
    (WidgetTester tester) async {
      final now = DateTime(2026, 12, 27);
      final note = NoteModel(
        title: 'Die Sternenbrücke',
        contentJson: '',
        createdAt: now,
        updatedAt: now,
        isMarkdown: true,
        markdownText: 'Eine neue Geschichte.',
        tags: [],
      );
      DatabaseService.setBackendForTesting(_StoryTestBackend([]));

      await tester.pumpWidget(
        MaterialApp(home: MarkdownEditorScreen(note: note)),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('markdown_story_assignment_bar')),
        findsOneWidget,
      );

      // Zoe zuweisen -> setzt automatisch "Zoe" und "Geschichten"
      await tester.tap(find.byKey(const Key('md_assign_zoe_chip')));
      await tester.pumpAndSettle();
      expect(note.tags, containsAll(['Geschichten', 'Zoe']));

      // Umhängen auf Jil (Zoe abwählen, Jil anwählen)
      await tester.tap(find.byKey(const Key('md_assign_zoe_chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('md_assign_jil_chip')));
      await tester.pumpAndSettle();
      expect(note.tags, containsAll(['Geschichten', 'Jil']));
      expect(note.tags, isNot(contains('Zoe')));

      // Ersteller & Datum rechts vom Titel prüfen und Ersteller zuweisen
      expect(find.byKey(const Key('markdown_author_chip')), findsOneWidget);
      expect(find.byKey(const Key('markdown_date_chip')), findsOneWidget);
      expect(find.text('27.12.2026'), findsOneWidget);

      await tester.tap(find.byKey(const Key('markdown_author_chip')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('markdown_author_dialog_field')),
        'Robert',
      );
      await tester.tap(find.byKey(const Key('markdown_author_dialog_save')));
      await tester.pumpAndSettle();

      expect(find.text('Robert'), findsOneWidget);
      expect(note.tags, contains('author:Robert'));
    },
  );

  testWidgets(
    'HomeScreen respects explicit Jil reassignment even if text mentions Zoe',
    (WidgetTester tester) async {
      final now = DateTime(2026, 12, 27);
      final reassignedStory = NoteModel(
        title: 'Zauberwald für Zoe',
        contentJson: '',
        createdAt: now,
        updatedAt: now,
        isMarkdown: true,
        markdownText: 'Ursprünglich für Zoe, jetzt explizit Jil zugewiesen.',
        tags: ['Geschichten', 'Jil'],
      )..id = 1;

      DatabaseService.setBackendForTesting(
        _StoryTestBackend([reassignedStory]),
      );

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Geschichten'));
      await tester.pumpAndSettle();

      // Direkte JSON-Export- und JSON-Import-Buttons im Geschichten-Reiter sind sichtbar
      expect(
        find.byKey(const Key('stories_json_export_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('stories_json_import_button')),
        findsOneWidget,
      );

      // Unter Zoe darf die explizit auf Jil umgehängte Geschichte NICHT mehr stehen
      await tester.tap(find.byKey(const Key('story_link_Zoe')));
      await tester.pumpAndSettle();
      expect(find.text('Zauberwald für Zoe'), findsNothing);

      // Unter Jil erscheint sie sofort
      await tester.tap(find.byKey(const Key('story_link_Jil')));
      await tester.pumpAndSettle();
      expect(find.text('Zauberwald für Zoe'), findsOneWidget);
    },
  );

  test(
    'DatabaseService.parseNotesFromJson extracts JSON from AI chat ```json ... ``` blocks',
    () {
      const aiReply = '''
Hier ist deine fertige Gute-Nacht-Geschichte für Jil:

```json
{
  "title": "Jil und der Sternenkompass",
  "isMarkdown": true,
  "tags": ["Geschichten", "Jil", "author:Robert"],
  "markdownText": "# Jil und der Sternenkompass\\n\\nEs war einmal..."
}
```

Viel Spaß beim Vorlesen!
''';
      final parsed = DatabaseService.parseNotesFromJson(aiReply);
      expect(parsed, hasLength(1));
      expect(parsed.first.title, 'Jil und der Sternenkompass');
      expect(parsed.first.tags, containsAll(['Geschichten', 'Jil', 'author:Robert']));
      expect(parsed.first.markdownText, contains('Es war einmal...'));
    },
  );

  test(
    'DatabaseService.exportNotesListToJson exports only the provided story list',
    () async {
      final now = DateTime(2026, 12, 28);
      final story = NoteModel(
        title: 'Nur diese Geschichte',
        contentJson: '',
        createdAt: now,
        updatedAt: now,
        isMarkdown: true,
        markdownText: '# Kapitel 1\n\nHallo Zoe!',
        tags: ['Geschichten', 'Zoe', 'author:Robert'],
      );
      final json = await DatabaseService.exportNotesListToJson([story]);
      final reparsed = DatabaseService.parseNotesFromJson(json);
      expect(reparsed, hasLength(1));
      expect(reparsed.first.title, 'Nur diese Geschichte');
      expect(reparsed.first.tags, containsAll(['Geschichten', 'Zoe']));
    },
  );
}
