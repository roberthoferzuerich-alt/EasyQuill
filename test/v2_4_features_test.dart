import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/data/services/pdf_export_helper.dart';
import 'package:easy_quill/data/services/pi_sync_service.dart';
import 'package:easy_quill/data/services/tts_service.dart';
import 'package:easy_quill/features/editor/screens/markdown_editor_screen.dart';
import 'package:easy_quill/features/editor/screens/story_book_mode_screen.dart';
import 'package:easy_quill/features/home/screens/home_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('v2.4.0 PDF-Buch & Fußzeile', () {
    test('buildStoryBookPdf creates valid PDF with cover, TOC and stories', () async {
      final bytes = await PdfExportHelper.buildStoryBookPdf(
        bookTitle: 'Zoes Geschichtenbuch',
        subtitle: 'Zusammengestellt am 27.12.2026',
        author: 'Robert',
        stories: const [
          (
            title: 'Der kleine Wolken-Wal',
            markdownText: '# Kapitel 1\n\nText eins.\n\n<!-- pagebreak -->\n\n# Kapitel 2\n\nText zwei.',
            author: 'Robert',
          ),
          (
            title: 'Sternen-Fuchs',
            markdownText: '# Kapitel 1\n\nLeiser Schnee.',
            author: 'Robert',
          ),
        ],
        fontBundle: const PdfFontBundle(
          theme: null,
          monoFont: null,
          hasUnicodeFont: false,
        ),
      );

      expect(bytes.length, greaterThan(500));
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('v2.4.0 StoryBookModeScreen (Vorlese- & Buchmodus)', () {
    test('splitIntoPages splits cleanly at pagebreak markers', () {
      final pages = StoryBookModeScreen.splitIntoPages(
        '# Kapitel 1\n\nSeite eins.\n\n<!-- pagebreak -->\n\n# Kapitel 2\n\nSeite zwei.\n\n\\pagebreak\n\n# Kapitel 3\n\nSeite drei.',
      );
      expect(pages, hasLength(3));
      expect(pages[0], contains('Seite eins'));
      expect(pages[1], contains('Seite zwei'));
      expect(pages[2], contains('Seite drei'));
    });

    testWidgets('flips pages and cycles reading theme', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: StoryBookModeScreen(
            title: 'Wolken-Wal',
            author: 'Robert',
            markdownText:
                '# Kapitel 1\n\nHallo Zoe.\n\n<!-- pagebreak -->\n\n# Kapitel 2\n\nGute Nacht.',
            imageBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Seite 1 / 2'), findsOneWidget);
      expect(find.text('Sepia'), findsOneWidget);

      // Theme wechseln: Sepia -> Nachtlicht
      await tester.tap(find.byKey(const Key('book_mode_theme_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Nachtlicht'), findsOneWidget);

      // Weiter zur nächsten Seite
      await tester.tap(find.byKey(const Key('book_mode_next_page')));
      await tester.pumpAndSettle();
      expect(find.text('Seite 2 / 2'), findsOneWidget);
    });
  });

  group('v2.4.0 Kapitel-Inhaltsverzeichnis & Buchmodus im Editor', () {
    testWidgets('opens chapter TOC sheet and skips code-block headings', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final note = NoteModel(
        title: 'Geschichten-Test',
        contentJson: '',
        createdAt: DateTime(2026, 12, 27),
        updatedAt: DateTime(2026, 12, 27),
        isMarkdown: true,
        markdownText: '''
# Haupttitel

## Kapitel 1: Anfang

```
# Kein echtes Kapitel
```

## Kapitel 2: Ende
''',
      );

      await tester.pumpWidget(
        MaterialApp(home: MarkdownEditorScreen(note: note)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('markdown_toc_button')));
      await tester.pumpAndSettle();

      final tocSheet = find.byKey(const Key('markdown_toc_sheet'));
      expect(tocSheet, findsOneWidget);
      expect(
        find.descendant(of: tocSheet, matching: find.text('Haupttitel')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tocSheet, matching: find.text('Kapitel 1: Anfang')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tocSheet, matching: find.text('Kapitel 2: Ende')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tocSheet,
          matching: find.text('Kein echtes Kapitel'),
        ),
        findsNothing,
      );

      // Auf Kapitel 2 tippen
      await tester.tap(find.byKey(const Key('toc_heading_2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown_toc_sheet')), findsNothing);
    });
  });

  group('v2.4.0 HomeScreen: Umwandlungs-Prompt, Sammelband & 1-Klick Pi-Sync', () {
    testWidgets('shows Sammelband button, convert prompt toggle, and Pi-Sync dialog', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await PiSyncService.saveConfig(
        url: 'http://192.168.1.119:8765',
        token: '1234',
      );
      await PiSyncService.saveLastSyncAt(DateTime(2026, 12, 27, 8, 15));

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      // 1-Klick Pi-Sync in der AppBar öffnen
      expect(find.byKey(const Key('home_quick_pi_sync_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_quick_pi_sync_button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('192.168.1.119:8765'), findsOneWidget);
      expect(find.textContaining('27.12.2026 08:15'), findsOneWidget);
      await tester.tap(find.text('Schließen'));
      await tester.pumpAndSettle();

      // Reiter Geschichten öffnen
      await tester.tap(find.text('Geschichten').first);
      await tester.pumpAndSettle();

      // Sammelband-Button sichtbar
      expect(
        find.byKey(const Key('stories_book_export_button')),
        findsOneWidget,
      );

      // KI-Prompt-Dialog öffnen und auf "Fertige umwandeln" umschalten
      await tester.tap(find.byKey(const Key('stories_ai_prompt_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai_prompt_mode_convert')), findsOneWidget);
      await tester.tap(find.byKey(const Key('ai_prompt_mode_convert')));
      await tester.pumpAndSettle();
      expect(find.text('Umwandlungs-Prompt kopieren'), findsOneWidget);
    });
  });

  group('v2.5.0 Schweizer Erzähl-Stile & Stimmenauswahl (TTS)', () {
    test('pickBestVoiceName prefers de-CH female for Maerlitante and de-CH male for Chasperli', () {
      const voices = [
        TtsVoiceInfo(name: 'Microsoft Hedda - German (Germany)', lang: 'de-DE'),
        TtsVoiceInfo(name: 'Microsoft Stefan - German (Germany)', lang: 'de-DE'),
        TtsVoiceInfo(
          name: 'Microsoft Leni Online (Natural) - German (Switzerland)',
          lang: 'de-CH',
        ),
        TtsVoiceInfo(
          name: 'Microsoft Jan Online (Natural) - German (Switzerland)',
          lang: 'de-CH',
        ),
      ];

      expect(
        TtsService.pickBestVoiceName(
          voices,
          preferFemale: TtsStoryPreset.maerlitante.preferFemale,
        ),
        contains('Leni'),
      );
      expect(
        TtsService.pickBestVoiceName(
          voices,
          preferFemale: TtsStoryPreset.chasperli.preferFemale,
        ),
        contains('Jan'),
      );
    });

    test('prepareStorySpeechText adds storytelling pauses after headings', () {
      final speech = TtsService.prepareStorySpeechText(
        '# Kapitel 1: Der Wald\n\nEs war einmal.',
        preset: TtsStoryPreset.maerlitante,
      );
      expect(speech, contains('Kapitel 1: Der Wald. ...'));
      expect(speech, contains('Es war einmal.'));
    });

    testWidgets('MarkdownEditorScreen TTS bar shows storyteller preset chips', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final note = NoteModel(
        title: 'Märli-Test',
        contentJson: '',
        createdAt: DateTime(2026, 12, 27),
        updatedAt: DateTime(2026, 12, 27),
        isMarkdown: true,
        markdownText: '# Kapitel 1\n\nHallo Zoe!',
      );

      await tester.pumpWidget(
        MaterialApp(home: MarkdownEditorScreen(note: note)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('markdown_tts_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tts_preset_maerlitante')), findsOneWidget);
      expect(find.byKey(const Key('tts_preset_chasperli')), findsOneWidget);
      expect(find.byKey(const Key('tts_preset_guteNacht')), findsOneWidget);
      expect(find.byKey(const Key('tts_preset_standard')), findsOneWidget);
    });
  });
}
