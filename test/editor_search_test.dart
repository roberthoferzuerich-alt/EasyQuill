import 'dart:convert';
import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/features/editor/screens/editor_screen.dart';
import 'package:easy_quill/features/editor/screens/markdown_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'MarkdownEditorScreen top-bar search finds matches and navigates prev/next',
    (WidgetTester tester) async {
      final note = NoteModel(
        title: 'Funkel und Mina',
        contentJson: '',
        createdAt: DateTime(2026, 12, 22),
        updatedAt: DateTime(2026, 12, 22),
        isMarkdown: true,
        markdownText:
            'Funkel sucht den Regenbogen-Stein. Mina hilft Funkel im Wald. Funkel freut sich!',
      );

      await tester.pumpWidget(
        MaterialApp(home: MarkdownEditorScreen(note: note)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('markdown_search_button')), findsOneWidget);
      expect(find.byKey(const Key('markdown_search_bar')), findsNothing);

      // Suche über die obere Leiste öffnen
      await tester.tap(find.byKey(const Key('markdown_search_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown_search_bar')), findsOneWidget);

      // Nach "Funkel" suchen (3 Treffer)
      await tester.enterText(
        find.byKey(const Key('markdown_search_field')),
        'Funkel',
      );
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);

      // Nächster Treffer -> 2 / 3
      await tester.tap(find.byKey(const Key('markdown_search_next')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);

      // Vorheriger Treffer -> 1 / 3
      await tester.tap(find.byKey(const Key('markdown_search_prev')));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);

      // Suche schließen
      await tester.tap(find.byKey(const Key('markdown_search_close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown_search_bar')), findsNothing);

      // Seitenumbruch über Toolbar einfügen und in Vorschau inkl. Seitennummer prüfen
      await tester.ensureVisible(
        find.byKey(const Key('markdown_pagebreak_button')),
      );
      await tester.tap(find.byKey(const Key('markdown_pagebreak_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('preview_pagebreak_indicator')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('preview_pagebreak_number_2')),
        findsOneWidget,
      );
      expect(find.text('Seite 2 / 2'), findsOneWidget);
    },
  );

  testWidgets(
    'MarkdownEditorScreen shows sequential page numbers next to multiple pagebreaks',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final note = NoteModel(
        title: 'Mehrseitige Geschichte',
        contentJson: '',
        createdAt: DateTime(2026, 12, 27),
        updatedAt: DateTime(2026, 12, 27),
        isMarkdown: true,
        markdownText:
            '# Kapitel 1\n\nSeite eins.\n\n<!-- pagebreak -->\n\n# Kapitel 2\n\nSeite zwei.\n\n<!-- pagebreak -->\n\n# Kapitel 3\n\nSeite drei.',
      );

      await tester.pumpWidget(
        MaterialApp(home: MarkdownEditorScreen(note: note)),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('preview_pagebreak_indicator')),
        findsNWidgets(2),
      );
      expect(find.text('Seite 2 / 3'), findsOneWidget);
      expect(find.text('Seite 3 / 3'), findsOneWidget);
    },
  );

  testWidgets(
    'EditorScreen top-bar search finds matches and navigates prev/next',
    (WidgetTester tester) async {
      final deltaJson = jsonEncode([
        {
          'insert':
              'Zoe und Jil lesen eine Geschichte. Zoe lacht und Jil winkt.\n',
        },
      ]);
      final note = NoteModel(
        title: 'Gute Nacht',
        contentJson: deltaJson,
        createdAt: DateTime(2026, 12, 22),
        updatedAt: DateTime(2026, 12, 22),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            quill.FlutterQuillLocalizations.delegate,
          ],
          supportedLocales: const [Locale('de'), Locale('en')],
          home: EditorScreen(note: note),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('editor_search_button')), findsOneWidget);
      expect(find.byKey(const Key('editor_search_bar')), findsNothing);

      await tester.tap(find.byKey(const Key('editor_search_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('editor_search_bar')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('editor_search_field')),
        'Zoe',
      );
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('editor_search_next')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('editor_search_close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('editor_search_bar')), findsNothing);
    },
  );
}
