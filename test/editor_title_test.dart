import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/features/editor/screens/editor_screen.dart';
import 'package:easy_quill/features/editor/screens/markdown_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapApp(Widget child) {
  return MaterialApp(
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      quill.FlutterQuillLocalizations.delegate,
    ],
    supportedLocales: const [Locale('de', 'DE'), Locale('en', 'US')],
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('MarkdownEditorScreen title field is wide and editable on phone viewport', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = NoteModel(
      title: 'Alter Titel',
      contentJson: '',
      createdAt: DateTime(2026, 12, 11),
      updatedAt: DateTime(2026, 12, 11),
      isMarkdown: true,
      markdownText: '# Hallo',
    );

    await tester.pumpWidget(_wrapApp(MarkdownEditorScreen(note: note)));
    await tester.pumpAndSettle();

    final titleField = find.byKey(const Key('markdown_title_field'));
    expect(titleField, findsOneWidget);
    expect(tester.getSize(titleField).width, greaterThan(250));

    await tester.tap(titleField);
    await tester.pump();
    await tester.enterText(titleField, 'Neuer Markdown Titel');
    await tester.pump();

    expect(find.text('Neuer Markdown Titel'), findsOneWidget);
  });

  testWidgets('EditorScreen title field is wide and editable on phone viewport', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapApp(const EditorScreen()));
    await tester.pumpAndSettle();

    final titleField = find.byKey(const Key('editor_title_field'));
    expect(titleField, findsOneWidget);
    expect(tester.getSize(titleField).width, greaterThan(250));

    await tester.tap(titleField);
    await tester.pump();
    await tester.enterText(titleField, 'Mein neuer Text-Titel');
    await tester.pump();

    expect(find.text('Mein neuer Text-Titel'), findsOneWidget);
  });
}
