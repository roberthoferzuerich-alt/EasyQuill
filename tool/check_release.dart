import 'dart:convert';
import 'dart:io';

/// Prüft vor dem Bauen eines Releases, ob Version, Release-Screen-Daten
/// (`assets/md/releases.json`), `RELEASE_NOTES.md` und ggf. der Git-Tag
/// konsistent und vollständig sind.
///
/// Aufruf:
///   dart run tool/check_release.dart
///   dart run tool/check_release.dart --tag v1.0.0
void main(List<String> args) {
  final errors = <String>[];
  final semverRegex = RegExp(r'^\d+\.\d+\.\d+$');
  final dateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  const allowedChangeTypes = {'feature', 'improvement', 'fix'};

  String? expectedTag;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--tag' && i + 1 < args.length) {
      expectedTag = args[i + 1].trim();
    }
  }
  final envRefName = Platform.environment['GITHUB_REF_NAME']?.trim();
  if (expectedTag == null && envRefName != null && envRefName.startsWith('v')) {
    expectedTag = envRefName;
  }

  stdout.writeln('=== EasyQuill Release-Prüfung ===');

  // 1. pubspec.yaml prüfen
  final pubspecFile = File('pubspec.yaml');
  String? appVersion;
  if (!pubspecFile.existsSync()) {
    errors.add('pubspec.yaml wurde nicht gefunden.');
  } else {
    final pubspecContent = pubspecFile.readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)(?:\+\d+)?\s*$',
      multiLine: true,
    ).firstMatch(pubspecContent);
    if (match == null) {
      errors.add(
        'In pubspec.yaml wurde keine gültige Version (Format: X.Y.Z+B) gefunden.',
      );
    } else {
      appVersion = match.group(1)!;
      stdout.writeln('[OK] pubspec.yaml Version: $appVersion');
    }
  }

  // 2. Git-Tag (falls vorhanden) gegen pubspec.yaml prüfen
  if (expectedTag != null && appVersion != null) {
    final tagVersion = expectedTag.startsWith('v')
        ? expectedTag.substring(1)
        : expectedTag;
    if (tagVersion != appVersion) {
      errors.add(
        'Git-Tag "$expectedTag" stimmt nicht mit pubspec.yaml Version "$appVersion" überein.',
      );
    } else {
      stdout.writeln('[OK] Git-Tag "$expectedTag" passt zu pubspec.yaml.');
    }
  }

  // 3. assets/md/releases.json prüfen
  final releasesFile = File('assets/md/releases.json');
  if (!releasesFile.existsSync()) {
    errors.add('assets/md/releases.json wurde nicht gefunden.');
  } else {
    try {
      final decoded = jsonDecode(releasesFile.readAsStringSync());
      if (decoded is! List || decoded.isEmpty) {
        errors.add(
          'assets/md/releases.json muss eine nicht-leere JSON-Liste sein.',
        );
      } else {
        final seenVersions = <String>{};
        String? latestReleaseVersion;

        for (var i = 0; i < decoded.length; i++) {
          final item = decoded[i];
          if (item is! Map<String, dynamic>) {
            errors.add('Eintrag #$i in releases.json ist kein JSON-Objekt.');
            continue;
          }

          final version = (item['version'] as String? ?? '').trim();
          final date = (item['date'] as String? ?? '').trim();
          final title = (item['title'] as String? ?? '').trim();
          final changes = item['changes'];

          if (i == 0) {
            latestReleaseVersion = version;
          }

          if (!semverRegex.hasMatch(version)) {
            errors.add(
              'Eintrag #$i in releases.json hat eine ungültige Version "$version" (erwartet X.Y.Z).',
            );
          } else if (!seenVersions.add(version)) {
            errors.add('Doppelte Version "$version" in releases.json.');
          }

          if (!dateRegex.hasMatch(date)) {
            errors.add(
              'Version "$version" in releases.json hat ein ungültiges Datum "$date" (erwartet YYYY-MM-DD).',
            );
          }

          if (title.isEmpty) {
            errors.add('Version "$version" in releases.json hat keinen Titel.');
          }

          if (changes is! List || changes.isEmpty) {
            errors.add(
              'Version "$version" in releases.json muss mindestens eine Neuerung unter "changes" enthalten.',
            );
          } else {
            for (var c = 0; c < changes.length; c++) {
              final change = changes[c];
              if (change is! Map<String, dynamic>) {
                errors.add(
                  'Version "$version": Eintrag #$c in "changes" ist kein Objekt.',
                );
                continue;
              }
              final type = (change['type'] as String? ?? '').trim();
              final text = (change['text'] as String? ?? '').trim();
              if (!allowedChangeTypes.contains(type)) {
                errors.add(
                  'Version "$version": Unbekannter Typ "$type" in changes[$c] (erlaubt: feature, improvement, fix).',
                );
              }
              if (text.isEmpty) {
                errors.add(
                  'Version "$version": Leerer Text in changes[$c].',
                );
              }
            }
          }
        }

        if (appVersion != null && latestReleaseVersion != appVersion) {
          errors.add(
            'Neuester Eintrag in assets/md/releases.json ist "$latestReleaseVersion", aber pubspec.yaml ist auf "$appVersion". Bitte Neuerungen für v$appVersion ergänzen!',
          );
        } else if (latestReleaseVersion != null) {
          stdout.writeln(
            '[OK] assets/md/releases.json enthält v$latestReleaseVersion als neuesten Eintrag (${decoded.length} Releases gesamt).',
          );
        }
      }
    } catch (e) {
      errors.add('assets/md/releases.json enthält ungültiges JSON: $e');
    }
  }

  // 4. RELEASE_NOTES.md prüfen
  final releaseNotesFile = File('RELEASE_NOTES.md');
  if (!releaseNotesFile.existsSync()) {
    errors.add('RELEASE_NOTES.md wurde nicht gefunden.');
  } else {
    final notesContent = releaseNotesFile.readAsStringSync().trim();
    if (notesContent.isEmpty) {
      errors.add('RELEASE_NOTES.md ist leer.');
    } else if (appVersion != null && !notesContent.contains(appVersion)) {
      errors.add(
        'RELEASE_NOTES.md erwähnt die aktuelle Version "$appVersion" nicht.',
      );
    } else {
      stdout.writeln(
        '[OK] RELEASE_NOTES.md ist vorhanden und passt zu v$appVersion.',
      );
    }
  }

  if (errors.isNotEmpty) {
    stderr.writeln('\n[FEHLER] Release-Prüfung fehlgeschlagen:');
    for (final error in errors) {
      stderr.writeln('  - $error');
    }
    exit(1);
  }

  stdout.writeln('\nAlle Release-Prüfungen erfolgreich bestanden!');
}
