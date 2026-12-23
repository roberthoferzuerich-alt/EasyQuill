import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/data/services/tts_service.dart';
import 'package:easy_quill/features/editor/screens/markdown_editor_screen.dart';
import 'package:easy_quill/features/editor/widgets/note_qr_dialog.dart';
import 'package:easy_quill/features/home/widgets/manuals_filesystem_tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TtsService.stripMarkdownForSpeech', () {
    test('removes markdown syntax, images, and pagebreaks cleanly', () {
      const md = '''
# Kapitel 1: **Funkel** und *Mina*
![Einhorn](eqimg://bild_1)
Sie fanden den [Regenbogen-Stein](https://example.com) im Wald.
<!-- pagebreak -->
> *Gute Nacht Zoe!*
''';
      final clean = TtsService.stripMarkdownForSpeech(md);
      expect(clean, contains('Kapitel 1: Funkel und Mina'));
      expect(clean, contains('Regenbogen-Stein'));
      expect(clean, contains('Gute Nacht Zoe!'));
      expect(clean, isNot(contains('**')));
      expect(clean, isNot(contains('eqimg://')));
      expect(clean, isNot(contains('pagebreak')));
    });
  });

  group('NoteQrDialog', () {
    test('buildPayload keeps short notes intact and truncates oversized text', () {
      final short = NoteQrDialog.buildPayload(
        title: 'TP-Link Setup',
        bodyText: 'Stecker einstecken und Pair drücken.',
      );
      expect(short.wasTruncated, isFalse);
      expect(short.payload, contains('TP-Link Setup'));

      final huge = NoteQrDialog.buildPayload(
        title: 'Lange Geschichte',
        bodyText: 'A' * 3000,
      );
      expect(huge.wasTruncated, isTrue);
      expect(huge.payload.length, NoteQrDialog.maxQrChars);
    });

    testWidgets('renders QR canvas and copy button cleanly', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: NoteQrDialog(
              title: 'Kurznotiz',
              bodyText: 'Hallo vom PC ans Tablet!',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('note_qr_dialog')), findsOneWidget);
      expect(find.byKey(const Key('note_qr_canvas')), findsOneWidget);
      expect(find.byKey(const Key('note_qr_copy_button')), findsOneWidget);
    });
  });

  testWidgets(
    'MarkdownEditorScreen shows live stats (reading time + pages) and toggles TTS bar',
    (WidgetTester tester) async {
      final note = NoteModel(
        title: 'Gute Nacht',
        contentJson: '',
        createdAt: DateTime(2026, 12, 23),
        updatedAt: DateTime(2026, 12, 23),
        isMarkdown: true,
        markdownText: 'Seite eins Text.\n\n<!-- pagebreak -->\n\nSeite zwei Text.',
      );

      await tester.pumpWidget(
        MaterialApp(home: MarkdownEditorScreen(note: note)),
      );
      await tester.pumpAndSettle();

      final statsText = tester
          .widget<Text>(find.byKey(const Key('markdown_stats_text')))
          .data!;
      expect(statsText, contains('Wörter'));
      expect(statsText, contains('Vorlesezeit'));
      expect(statsText, contains('2 Seiten'));

      // Vorlese-Leiste einblenden
      expect(find.byKey(const Key('markdown_tts_bar')), findsNothing);
      await tester.tap(find.byKey(const Key('markdown_tts_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('markdown_tts_bar')), findsOneWidget);
      expect(find.byKey(const Key('tts_play_stop_button')), findsOneWidget);
      expect(find.byKey(const Key('tts_speed_0.8')), findsOneWidget);
    },
  );

  testWidgets(
    'ManualsFilesystemTree supports Favorites toggle and Drag & Drop between subfolders',
    (WidgetTester tester) async {
      final now = DateTime(2026, 12, 23);
      final note = NoteModel(
        title: 'TP-Link Anleitung',
        contentJson: '',
        createdAt: now,
        updatedAt: now,
        isMarkdown: true,
        markdownText: 'Powerline Setup',
        tags: [
          'Benutzeranleitungen',
          'Benutzeranleitungen/Netzwerk & Hardware',
        ],
      )..id = 10;

      String? movedToFolder;
      var favoriteToggled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              child: ManualsFilesystemTree(
                manualNotes: [note],
                initialRootPath: '',
                onOpenNote: (_) {},
                onToggleFavorite: (n) async {
                  favoriteToggled = true;
                  n.isPinned = !n.isPinned;
                },
                onMoveNoteToFolder: (n, target) async {
                  movedToFolder = target;
                },
                onOpenLocalFile: (_, __) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Favoriten-Knoten vorhanden & Stern-Button auslösbar
      expect(find.byKey(const Key('fs_favorites_root')), findsOneWidget);
      await tester.tap(find.byKey(const Key('fs_fav_toggle_10')));
      await tester.pumpAndSettle();
      expect(favoriteToggled, isTrue);

      // Drag & Drop der Anleitung in den Unterordner "Archiv"
      final sourceCenter = tester.getCenter(
        find.byKey(const Key('fs_app_note_10')),
      );
      final targetCenter = tester.getCenter(
        find.byKey(const Key('fs_subfolder_Archiv')),
      );
      final gesture = await tester.startGesture(sourceCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(targetCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(movedToFolder, 'Archiv');
    },
  );
}
