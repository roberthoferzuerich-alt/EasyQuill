import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/features/editor/screens/markdown_editor_screen.dart';
import 'package:easy_quill/features/editor/widgets/find_replace_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'FindReplaceDialog supports single replace, replace all, undo, and redo',
    (WidgetTester tester) async {
      var docText = 'Funkel sieht Funkel im Spiegel. Funkel lacht!';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FindReplaceDialog(
              getText: () => docText,
              applyEdit: (start, length, replacement) {
                docText = docText.replaceRange(
                  start,
                  start + length,
                  replacement,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('find_replace_search_field')),
        'Funkel',
      );
      await tester.enterText(
        find.byKey(const Key('find_replace_replace_field')),
        'Luminos',
      );
      await tester.pumpAndSettle();

      // 1. Einzeln ersetzen (1. Treffer)
      await tester.tap(find.byKey(const Key('find_replace_single_button')));
      await tester.pumpAndSettle();
      expect(docText, 'Luminos sieht Funkel im Spiegel. Funkel lacht!');

      // 2. Alle verbleibenden ersetzen (2 Treffer)
      await tester.tap(find.byKey(const Key('find_replace_all_button')));
      await tester.pumpAndSettle();
      expect(docText, 'Luminos sieht Luminos im Spiegel. Luminos lacht!');

      // 3. Undo -> stellt "Alle ersetzen" zurück
      await tester.tap(find.byKey(const Key('find_replace_undo_button')));
      await tester.pumpAndSettle();
      expect(docText, 'Luminos sieht Funkel im Spiegel. Funkel lacht!');

      // 4. Undo -> stellt auch das erste "Ersetzen" zurück
      await tester.tap(find.byKey(const Key('find_replace_undo_button')));
      await tester.pumpAndSettle();
      expect(docText, 'Funkel sieht Funkel im Spiegel. Funkel lacht!');

      // 5. Redo -> wiederholt das erste "Ersetzen"
      await tester.tap(find.byKey(const Key('find_replace_redo_button')));
      await tester.pumpAndSettle();
      expect(docText, 'Luminos sieht Funkel im Spiegel. Funkel lacht!');

      // 6. Redo -> wiederholt "Alle ersetzen"
      await tester.tap(find.byKey(const Key('find_replace_redo_button')));
      await tester.pumpAndSettle();
      expect(docText, 'Luminos sieht Luminos im Spiegel. Luminos lacht!');
    },
  );

  testWidgets(
    'MarkdownEditorScreen opens FindReplaceDialog from search bar and applies edits with undo/redo',
    (WidgetTester tester) async {
      final note = NoteModel(
        title: 'Testgeschichte',
        contentJson: '',
        createdAt: DateTime(2026, 12, 22),
        updatedAt: DateTime(2026, 12, 22),
        isMarkdown: true,
        markdownText: 'Zoe trifft Mina. Mina winkt.',
      );

      await tester.pumpWidget(
        MaterialApp(home: MarkdownEditorScreen(note: note)),
      );
      await tester.pumpAndSettle();

      // Suchleiste öffnen und Suchen & Ersetzen Dialog starten
      await tester.tap(find.byKey(const Key('markdown_search_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('markdown_search_field')),
        'Mina',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('markdown_find_replace_button')));
      await tester.pumpAndSettle();

      expect(find.text('Suchen & Ersetzen'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('find_replace_replace_field')),
        'Jil',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('find_replace_all_button')));
      await tester.pumpAndSettle();
      expect(find.text('2 Stellen ersetzt'), findsOneWidget);

      // Undo im Dialog
      await tester.tap(find.byKey(const Key('find_replace_undo_button')));
      await tester.pumpAndSettle();
      expect(find.text('Rückgängig: 2 Stellen ersetzt'), findsOneWidget);

      // Redo im Dialog
      await tester.tap(find.byKey(const Key('find_replace_redo_button')));
      await tester.pumpAndSettle();
      expect(find.text('Wiederholt: 2 Stellen ersetzt'), findsOneWidget);
    },
  );
}
