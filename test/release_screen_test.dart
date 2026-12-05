import 'dart:io';
import 'package:easy_quill/features/releases/screens/release_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('assets/md/releases.json matches pubspec.yaml version and parses cleanly', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final versionMatch = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(versionMatch, isNotNull);
    final appVersion = versionMatch!.group(1)!;

    final jsonStr = File('assets/md/releases.json').readAsStringSync();
    final releases = ReleaseEntry.parseList(jsonStr);

    expect(releases, isNotEmpty);
    expect(releases.first.version, equals(appVersion));
    for (final release in releases) {
      expect(release.version, isNotEmpty);
      expect(release.date, isNotEmpty);
      expect(release.title, isNotEmpty);
      expect(release.changes, isNotEmpty);
    }
  });

  testWidgets('ReleaseScreen renders releases and current version', (
    WidgetTester tester,
  ) async {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final appVersion = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1)!;

    await tester.pumpWidget(const MaterialApp(home: ReleaseScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Releases & Neuerungen'), findsOneWidget);
    expect(find.text('Aktuell'), findsOneWidget);
    expect(find.text('v$appVersion'), findsOneWidget);
  });
}
