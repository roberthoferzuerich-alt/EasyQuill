import 'package:easy_quill/features/editor/services/markdown_lint_engine.dart';
import 'package:easy_quill/features/editor/widgets/markdown_lint_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MarkdownLintEngine', () {
    test('returns no issues for valid Markdown', () {
      const validMd = '''# Titel

## Abschnitt

Das ist **fett**, `inline code` und ein [Link](https://example.com).

- Punkt 1
- Punkt 2

> Zitat

| Spalte A | Spalte B |
| --- | --- |
| 1 | 2 |

```dart
#keinFehlerImCodeBlock
```
''';
      final issues = MarkdownLintEngine.analyze(validMd);
      expect(issues, isEmpty);
    });

    test('detects and fixes missing space after heading hashes (MD018)', () {
      const src = '#Überschrift';
      final issues = MarkdownLintEngine.analyze(src);
      expect(issues.any((i) => i.ruleId == 'MD018'), isTrue);

      final fixed = MarkdownLintEngine.applyFix(src, issues.first);
      expect(fixed, '# Überschrift');
    });

    test('detects and fixes broken links (space & swapped brackets)', () {
      const src = '[EasyQuill] (https://example.com) und (Docs)[https://docs.dev]';
      final issues = MarkdownLintEngine.analyze(src);
      expect(issues.any((i) => i.ruleId == 'MD039'), isTrue);
      expect(issues.any((i) => i.ruleId == 'MD039-SWAP'), isTrue);

      final fixed = MarkdownLintEngine.applyAllFixes(src);
      expect(fixed, '[EasyQuill](https://example.com) und [Docs](https://docs.dev)');
    });

    test('detects and fixes unclosed code fence (MD040)', () {
      const src = '```dart\nvoid main() {}';
      final issues = MarkdownLintEngine.analyze(src);
      expect(issues.any((i) => i.ruleId == 'MD040'), isTrue);

      final fixed = MarkdownLintEngine.applyAllFixes(src);
      expect(fixed, '```dart\nvoid main() {}\n```');
    });

    test('detects and fixes missing table separator and column mismatch', () {
      const src = '| A | B |\n| 1 |';
      final fixed = MarkdownLintEngine.applyAllFixes(src);
      expect(fixed, '| A | B |\n| --- | --- |\n| 1 | - |');
    });

    test('detects and fixes unclosed bold and inline code markers', () {
      const src = 'Das ist **wichtig\nNutze `code';
      final fixed = MarkdownLintEngine.applyAllFixes(src);
      expect(fixed, 'Das ist **wichtig**\nNutze `code`');
    });

    test('ignores Markdown-like errors inside fenced code blocks', () {
      const src = '```\n#KeinFehler\n[Link] (url)\n-KeinListenFehler\n```';
      final issues = MarkdownLintEngine.analyze(src);
      expect(issues, isEmpty);
    });
  });

  group('MarkdownLintPanel', () {
    testWidgets('shows issue, expands explanation, and triggers fix callback', (
      WidgetTester tester,
    ) async {
      final issues = MarkdownLintEngine.analyze('##Titel');
      MarkdownIssue? fixedIssue;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarkdownLintPanel(
              issues: issues,
              selectedIssue: null,
              onSelectIssue: (_) {},
              onAcceptFix: (issue) => fixedIssue = issue,
              onAcceptAllFixes: () {},
              onClose: () {},
            ),
          ),
        ),
      );

      expect(find.text('Markdown-Prüfung'), findsOneWidget);
      expect(find.text('Korrigieren'), findsOneWidget);
      expect(find.text('Erklärung'), findsOneWidget);

      // Erklärung aufklappen
      await tester.tap(find.text('Erklärung'));
      await tester.pumpAndSettle();
      expect(find.text('Vorher (fehlerhaft)'), findsOneWidget);
      expect(find.text('Nachher (korrekt)'), findsOneWidget);

      // Korrektur akzeptieren
      await tester.tap(find.text('Korrigieren'));
      await tester.pump();
      expect(fixedIssue, isNotNull);
      expect(fixedIssue!.ruleId, 'MD018');
    });
  });
}
