import 'package:easy_quill/features/help/screens/user_manual_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('UserManualScreen loads manual, shows chapters, and filters search', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: UserManualScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Benutzerhandbuch'), findsOneWidget);
    expect(find.text('Alle Kapitel'), findsOneWidget);
    expect(find.textContaining('Erste Schritte'), findsWidgets);

    // Suche öffnen und nach Fehlerengine suchen
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Fehlerengine');
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Markdown-Fehlerengine', findRichText: true),
      findsWidgets,
    );
  });
}
