import 'dart:math' as math;

enum MarkdownIssueSeverity { error, warning, info }

class MarkdownIssue {
  final String ruleId;
  final MarkdownIssueSeverity severity;
  final int lineNumber;
  final int startOffset;
  final int endOffset;
  final String title;
  final String message;
  final String explanation;
  final String exampleBefore;
  final String exampleAfter;
  final String? replacement;

  const MarkdownIssue({
    required this.ruleId,
    required this.severity,
    required this.lineNumber,
    required this.startOffset,
    required this.endOffset,
    required this.title,
    required this.message,
    required this.explanation,
    required this.exampleBefore,
    required this.exampleAfter,
    this.replacement,
  });

  bool get canAutoFix => replacement != null;
}

class MarkdownLintEngine {
  static List<MarkdownIssue> analyze(String text) {
    if (text.isEmpty) return const [];

    final issues = <MarkdownIssue>[];
    final lines = _splitLinesWithOffsets(text);

    bool inCodeBlock = false;
    int? openCodeFenceLine;
    int? openCodeFenceStart;
    int? openCodeFenceEnd;
    int lastHeadingLevel = 0;
    int consecutiveBlankLines = 0;
    int? blankRunStartOffset;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final raw = line.content;
      final trimmed = raw.trim();

      // 1. Code-Block-Grenzen erkennen (``` oder ~~~)
      final fenceMatch = RegExp(r'^\s*(```|~~~)').firstMatch(raw);
      if (fenceMatch != null) {
        consecutiveBlankLines = 0;
        blankRunStartOffset = null;
        if (!inCodeBlock) {
          inCodeBlock = true;
          openCodeFenceLine = line.lineNumber;
          openCodeFenceStart = line.startOffset;
          openCodeFenceEnd = line.endOffset;
        } else {
          inCodeBlock = false;
          openCodeFenceLine = null;
          openCodeFenceStart = null;
          openCodeFenceEnd = null;
        }
        continue;
      }

      // Inhalt innerhalb von Code-Blöcken nicht als Markdown-Fehler melden
      if (inCodeBlock) continue;

      // 2. Mehrfache aufeinanderfolgende Leerzeilen (MD012)
      if (trimmed.isEmpty) {
        consecutiveBlankLines++;
        blankRunStartOffset ??= line.startOffset;
        final isLastLine = i == lines.length - 1;
        final nextIsNonEmpty =
            !isLastLine && lines[i + 1].content.trim().isNotEmpty;
        if (consecutiveBlankLines >= 2 && (isLastLine || nextIsNonEmpty)) {
          final runEnd = line.endOffset + line.newlineLength;
          issues.add(
            MarkdownIssue(
              ruleId: 'MD012',
              severity: MarkdownIssueSeverity.info,
              lineNumber: line.lineNumber,
              startOffset: blankRunStartOffset,
              endOffset: math.min(runEnd, text.length),
              title: 'Mehrere Leerzeilen hintereinander',
              message:
                  '$consecutiveBlankLines aufeinanderfolgende Leerzeilen gefunden.',
              explanation:
                  'In Markdown reicht eine einzelne Leerzeile aus, um Absätze zu trennen. Mehrere Leerzeilen hintereinander werden in der Vorschau ohnehin ignoriert und machen den Quelltext unübersichtlich.',
              exampleBefore: 'Absatz 1\n\n\nAbsatz 2',
              exampleAfter: 'Absatz 1\n\nAbsatz 2',
              replacement: isLastLine ? '' : '\n',
            ),
          );
        }
        continue;
      } else {
        consecutiveBlankLines = 0;
        blankRunStartOffset = null;
      }

      // 3. Überschriften mit mehr als 6 # (MD001-MAX)
      final tooManyHashes = RegExp(r'^(\s*)(#{7,})\s*(.*)$').firstMatch(raw);
      if (tooManyHashes != null) {
        final indent = tooManyHashes.group(1)!;
        final headingText = tooManyHashes.group(3)!.trim();
        issues.add(
          MarkdownIssue(
            ruleId: 'MD001-MAX',
            severity: MarkdownIssueSeverity.error,
            lineNumber: line.lineNumber,
            startOffset: line.startOffset,
            endOffset: line.endOffset,
            title: 'Zu viele #-Zeichen in Überschrift',
            message: 'Markdown unterstützt maximal 6 Überschriften-Ebenen (H1–H6).',
            explanation:
                'HTML und Markdown kennen nur die Überschriften-Ebenen H1 (#) bis H6 (######). Ab sieben #-Zeichen wird die Zeile von den meisten Parsern nicht mehr als Überschrift, sondern als normaler Text dargestellt.',
            exampleBefore: '####### Meine Überschrift',
            exampleAfter: '###### Meine Überschrift',
            replacement: '$indent###### $headingText',
          ),
        );
        lastHeadingLevel = 6;
        continue;
      }

      // 4. Überschrift ohne Leerzeichen nach # (MD018)
      final missingSpaceHeading = RegExp(
        r'^(\s*)(#{1,6})([^\s#].*)$',
      ).firstMatch(raw);
      if (missingSpaceHeading != null) {
        final indent = missingSpaceHeading.group(1)!;
        final hashes = missingSpaceHeading.group(2)!;
        final rest = missingSpaceHeading.group(3)!;
        issues.add(
          MarkdownIssue(
            ruleId: 'MD018',
            severity: MarkdownIssueSeverity.error,
            lineNumber: line.lineNumber,
            startOffset: line.startOffset,
            endOffset: line.endOffset,
            title: 'Fehlendes Leerzeichen nach "$hashes"',
            message: 'Nach den #-Zeichen einer Überschrift muss ein Leerzeichen stehen.',
            explanation:
                'Nach dem CommonMark- und GitHub-Flavored-Markdown-Standard wird eine Zeile nur dann als Überschrift erkannt, wenn zwischen den #-Zeichen und dem Titel mindestens ein Leerzeichen steht. Ohne Leerzeichen bleibt der Text mit den #-Zeichen sichtbar.',
            exampleBefore: '##Überschrift',
            exampleAfter: '## Überschrift',
            replacement: '$indent$hashes $rest',
          ),
        );
        lastHeadingLevel = hashes.length;
        continue;
      }

      // 5. Reguläre Überschrift prüfen: übersprungene Ebene (MD001) & Leerzeile davor (MD022)
      final validHeading = RegExp(r'^(\s*)(#{1,6})\s+(.+)$').firstMatch(raw);
      if (validHeading != null) {
        final indent = validHeading.group(1)!;
        final hashes = validHeading.group(2)!;
        final rest = validHeading.group(3)!;
        final level = hashes.length;

        if (lastHeadingLevel > 0 && level > lastHeadingLevel + 1) {
          final expectedHashes = '#' * (lastHeadingLevel + 1);
          issues.add(
            MarkdownIssue(
              ruleId: 'MD001',
              severity: MarkdownIssueSeverity.info,
              lineNumber: line.lineNumber,
              startOffset: line.startOffset,
              endOffset: line.endOffset,
              title: 'Übersprungene Überschriften-Ebene (H$lastHeadingLevel → H$level)',
              message:
                  'Nach H$lastHeadingLevel sollte H${lastHeadingLevel + 1} folgen, nicht H$level.',
              explanation:
                  'Eine saubere Dokumentstruktur steigert Überschriften schrittweise (H1 → H2 → H3). Das Überspringen von Ebenen verschlechtert die Lesbarkeit, die Gliederung im PDF-Export und die Barrierefreiheit.',
              exampleBefore: '# Kapitel\n\n### Unterpunkt',
              exampleAfter: '# Kapitel\n\n## Unterpunkt',
              replacement: '$indent$expectedHashes $rest',
            ),
          );
        }

        if (i > 0 && lines[i - 1].content.trim().isNotEmpty) {
          issues.add(
            MarkdownIssue(
              ruleId: 'MD022',
              severity: MarkdownIssueSeverity.info,
              lineNumber: line.lineNumber,
              startOffset: line.startOffset,
              endOffset: line.endOffset,
              title: 'Fehlende Leerzeile vor Überschrift',
              message: 'Vor einer Überschrift sollte eine Leerzeile stehen.',
              explanation:
                  'Viele Markdown-Parser trennen Überschriften zuverlässiger vom vorherigen Absatz, wenn davor eine Leerzeile steht. Das verbessert zudem die Übersichtlichkeit im Quelltext.',
              exampleBefore: 'Vorheriger Text\n## Überschrift',
              exampleAfter: 'Vorheriger Text\n\n## Überschrift',
              replacement: '\n$raw',
            ),
          );
        }

        lastHeadingLevel = level;
      }

      // 6. Zitat ohne Leerzeichen nach > (MD027)
      final quoteNoSpace = RegExp(r'^(\s*)(>+)([^\s>].*)$').firstMatch(raw);
      if (quoteNoSpace != null) {
        final indent = quoteNoSpace.group(1)!;
        final arrows = quoteNoSpace.group(2)!;
        final rest = quoteNoSpace.group(3)!;
        issues.add(
          MarkdownIssue(
            ruleId: 'MD027',
            severity: MarkdownIssueSeverity.warning,
            lineNumber: line.lineNumber,
            startOffset: line.startOffset,
            endOffset: line.endOffset,
            title: 'Fehlendes Leerzeichen im Zitatblock',
            message: 'Nach "$arrows" sollte ein Leerzeichen folgen.',
            explanation:
                'Ein Leerzeichen nach dem >-Zeichen sorgt dafür, dass jeder Markdown-Parser den Zitatblock sauber erkennt und der Text leicht lesbar bleibt.',
            exampleBefore: '>Wichtiges Zitat',
            exampleAfter: '> Wichtiges Zitat',
            replacement: '$indent$arrows $rest',
          ),
        );
      }

      // 7. Aufzählung ohne Leerzeichen nach - (nicht --- Trennlinie und keine negativen Zahlen)
      final listNoSpace = RegExp(r'^(\s*)-([^\s\-\d].*)$').firstMatch(raw);
      if (listNoSpace != null) {
        final indent = listNoSpace.group(1)!;
        final rest = listNoSpace.group(2)!;
        issues.add(
          MarkdownIssue(
            ruleId: 'MD004',
            severity: MarkdownIssueSeverity.warning,
            lineNumber: line.lineNumber,
            startOffset: line.startOffset,
            endOffset: line.endOffset,
            title: 'Fehlendes Leerzeichen nach Listen-Bindestrich',
            message: 'Für eine Aufzählung muss nach "-" ein Leerzeichen stehen.',
            explanation:
                'Ohne Leerzeichen nach dem Bindestrich erkennt Markdown die Zeile nicht als Aufzählungspunkt, sondern rendert sie als normalen Fließtext.',
            exampleBefore: '-Einkaufen\n-Lesen',
            exampleAfter: '- Einkaufen\n- Lesen',
            replacement: '$indent- $rest',
          ),
        );
      }

      // 8. Link/Bild mit Leerzeichen zwischen ] und ( (MD039-SPACE)
      final brokenLinkSpace = RegExp(r'(!?\[[^\]]+\])\s+(\([^)]*\))');
      for (final m in brokenLinkSpace.allMatches(raw)) {
        final label = m.group(1)!;
        final target = m.group(2)!;
        issues.add(
          MarkdownIssue(
            ruleId: 'MD039',
            severity: MarkdownIssueSeverity.error,
            lineNumber: line.lineNumber,
            startOffset: line.startOffset + m.start,
            endOffset: line.startOffset + m.end,
            title: 'Leerzeichen zwischen Link-Text und URL',
            message: 'Zwischen "]" und "(" darf kein Leerzeichen stehen.',
            explanation:
                'Bei Markdown-Links und -Bildern müssen schließende eckige Klammer ] und öffnende runde Klammer ( direkt aufeinander folgen. Ein Leerzeichen dazwischen verhindert, dass der Link klickbar wird.',
            exampleBefore: '[EasyQuill] (https://example.com)',
            exampleAfter: '[EasyQuill](https://example.com)',
            replacement: '$label$target',
          ),
        );
      }

      // 9. Vertauschte Link-Klammern (Text)[url] (MD039-SWAP)
      final swappedLink = RegExp(r'\(([^)\n]+)\)\[((?:https?://|www\.|/|#)[^\]\n]+)\]');
      for (final m in swappedLink.allMatches(raw)) {
        final label = m.group(1)!;
        final url = m.group(2)!;
        issues.add(
          MarkdownIssue(
            ruleId: 'MD039-SWAP',
            severity: MarkdownIssueSeverity.error,
            lineNumber: line.lineNumber,
            startOffset: line.startOffset + m.start,
            endOffset: line.startOffset + m.end,
            title: 'Vertauschte Klammern im Link',
            message: 'Der sichtbare Text gehört in [...], die URL in (...).',
            explanation:
                'In Markdown steht der angezeigte Link-Text immer zuerst in eckigen Klammern [Text] und direkt danach die Zieladresse in runden Klammern (URL). Vertauschte Klammern werden nicht als Link dargestellt.',
            exampleBefore: '(Zur Website)[https://example.com]',
            exampleAfter: '[Zur Website](https://example.com)',
            replacement: '[$label]($url)',
          ),
        );
      }

      // 10. Leere oder Platzhalter-Link-URL (MD042)
      final emptyLink = RegExp(r'\[([^\]]+)\]\(\s*(?:url)?\s*\)');
      for (final m in emptyLink.allMatches(raw)) {
        issues.add(
          MarkdownIssue(
            ruleId: 'MD042',
            severity: MarkdownIssueSeverity.warning,
            lineNumber: line.lineNumber,
            startOffset: line.startOffset + m.start,
            endOffset: line.startOffset + m.end,
            title: 'Unvollständige Link-Adresse',
            message: 'Der Link "${m.group(1)}" hat keine gültige Ziel-URL.',
            explanation:
                'Ein Link mit leerer Klammer () oder dem Platzhalter (url) führt ins Leere. Ersetze den Inhalt der runden Klammern durch eine vollständige Adresse (z. B. https://...).',
            exampleBefore: '[Dokumentation](url)',
            exampleAfter: '[Dokumentation](https://example.com)',
          ),
        );
      }

      // 11. Nicht geschlossene Inline-Formatierungen (``, **, ~~)
      _checkUnclosedInlineMarkers(raw, line, issues);

      // 12. Tabellen-Prüfung (MD056)
      if (_isTableRow(trimmed)) {
        final prevIsTable = i > 0 && _isTableRow(lines[i - 1].content.trim());
        final nextIsTable =
            i + 1 < lines.length && _isTableRow(lines[i + 1].content.trim());

        // Kopfzeile einer neuen Tabelle prüfen: fehlt die Trennzeile (| --- |)?
        if (!prevIsTable && nextIsTable) {
          final nextTrimmed = lines[i + 1].content.trim();
          if (!_isTableSeparatorRow(nextTrimmed)) {
            final cols = _countTableColumns(trimmed);
            final separator = '| ${List.filled(cols, '---').join(' | ')} |';
            issues.add(
              MarkdownIssue(
                ruleId: 'MD056-SEP',
                severity: MarkdownIssueSeverity.error,
                lineNumber: line.lineNumber,
                startOffset: line.startOffset,
                endOffset: line.endOffset,
                title: 'Fehlende Tabellen-Trennzeile',
                message: 'Nach der Tabellen-Kopfzeile fehlt die Trennzeile (| --- |).',
                explanation:
                    'GitHub-Flavored-Markdown erkennt eine Tabelle erst dann, wenn direkt unter der Kopfzeile eine Trennzeile mit Bindestrichen (z. B. | --- | --- |) steht. Ohne diese Zeile wird die Tabelle nur als normaler Text mit Strichen angezeigt.',
                exampleBefore: '| Name | Wert |\n| A | 1 |',
                exampleAfter: '| Name | Wert |\n| --- | --- |\n| A | 1 |',
                replacement: '$raw\n$separator',
              ),
            );
          }
        }

        // Spaltenanzahl gegen Tabellen-Kopfzeile prüfen
        if (prevIsTable && !_isTableSeparatorRow(trimmed)) {
          int headerIdx = i - 1;
          while (headerIdx > 0 &&
              _isTableRow(lines[headerIdx - 1].content.trim())) {
            headerIdx--;
          }
          final expectedCols = _countTableColumns(
            lines[headerIdx].content.trim(),
          );
          final actualCols = _countTableColumns(trimmed);
          if (expectedCols > 0 && actualCols < expectedCols) {
            final missing = expectedCols - actualCols;
            final baseRow = trimmed.endsWith('|') ? trimmed : '$trimmed |';
            final fixedRow = '$baseRow${' - |' * missing}';
            issues.add(
              MarkdownIssue(
                ruleId: 'MD056-COLS',
                severity: MarkdownIssueSeverity.warning,
                lineNumber: line.lineNumber,
                startOffset: line.startOffset,
                endOffset: line.endOffset,
                title: 'Ungleiche Spaltenanzahl in Tabelle',
                message:
                    'Diese Zeile hat $actualCols Spalten, die Kopfzeile erwartet $expectedCols.',
                explanation:
                    'Alle Zeilen einer Markdown-Tabelle sollten dieselbe Spaltenanzahl wie die Kopfzeile besitzen, damit die Spalten in der Vorschau und beim PDF-Export nicht verrutschen.',
                exampleBefore: '| A | B | C |\n| --- | --- | --- |\n| 1 | 2 |',
                exampleAfter: '| A | B | C |\n| --- | --- | --- |\n| 1 | 2 | - |',
                replacement: fixedRow,
              ),
            );
          }
        }
      }
    }

    // 13. Unvollständiger / nicht geschlossener Code-Block (MD040)
    if (inCodeBlock &&
        openCodeFenceLine != null &&
        openCodeFenceStart != null &&
        openCodeFenceEnd != null) {
      issues.add(
        MarkdownIssue(
          ruleId: 'MD040',
          severity: MarkdownIssueSeverity.error,
          lineNumber: openCodeFenceLine,
          startOffset: openCodeFenceStart,
          endOffset: openCodeFenceEnd,
          title: 'Code-Block nicht geschlossen',
          message:
              'Der in Zeile $openCodeFenceLine geöffnete Code-Block hat kein schließendes ```.',
          explanation:
              'Ein mit ``` begonnener Code-Block muss mit einer eigenen Zeile ``` wieder geschlossen werden. Andernfalls wird der gesamte nachfolgende Text der Notiz fälschlicherweise als Code formatiert.',
          exampleBefore: '```dart\nprint("Hallo");',
          exampleAfter: '```dart\nprint("Hallo");\n```',
          replacement: null, // Wird über Ende-Fix gehandhabt: siehe spezieller Offset unten
        ),
      );
      // Ersetze letzten Eintrag mit sicherem Auto-Fix am Dokumentende
      final last = issues.removeLast();
      final suffix = text.endsWith('\n') ? '```' : '\n```';
      issues.add(
        MarkdownIssue(
          ruleId: last.ruleId,
          severity: last.severity,
          lineNumber: last.lineNumber,
          startOffset: last.startOffset,
          endOffset: last.endOffset,
          title: last.title,
          message: last.message,
          explanation: last.explanation,
          exampleBefore: last.exampleBefore,
          exampleAfter: last.exampleAfter,
          replacement: '${text.substring(last.startOffset)}$suffix',
        ),
      );
    }

    // Nach Position im Dokument sortieren
    issues.sort((a, b) => a.startOffset.compareTo(b.startOffset));
    return issues;
  }

  /// Wendet genau eine Korrektur auf den Text an.
  static String applyFix(String text, MarkdownIssue issue) {
    if (!issue.canAutoFix) return text;
    if (issue.ruleId == 'MD040') {
      // Code-Block-Fix hängt ``` sicher ans Ende an
      final suffix = text.endsWith('\n') ? '```' : '\n```';
      return '$text$suffix';
    }
    if (issue.startOffset < 0 ||
        issue.endOffset > text.length ||
        issue.startOffset > issue.endOffset) {
      return text;
    }
    return text.replaceRange(
      issue.startOffset,
      issue.endOffset,
      issue.replacement!,
    );
  }

  /// Wendet alle automatisch behebbaren Korrekturen sauber in bis zu 3 Durchläufen an.
  static String applyAllFixes(String text) {
    var current = text;
    for (var pass = 0; pass < 3; pass++) {
      final fixable = analyze(current).where((i) => i.canAutoFix).toList();
      if (fixable.isEmpty) break;

      // MD040 separat am Ende behandeln, damit Offsets nicht kollidieren
      final unclosedFence = fixable.where((i) => i.ruleId == 'MD040').toList();
      final regularFixes = fixable.where((i) => i.ruleId != 'MD040').toList();

      // Von hinten nach vorne anwenden, überlappende Bereiche überspringen
      regularFixes.sort((a, b) => b.startOffset.compareTo(a.startOffset));
      int lastAppliedStart = current.length + 1;
      bool changed = false;

      for (final issue in regularFixes) {
        if (issue.endOffset <= lastAppliedStart &&
            issue.startOffset >= 0 &&
            issue.endOffset <= current.length) {
          current = current.replaceRange(
            issue.startOffset,
            issue.endOffset,
            issue.replacement!,
          );
          lastAppliedStart = issue.startOffset;
          changed = true;
        }
      }

      if (unclosedFence.isNotEmpty) {
        current = applyFix(current, unclosedFence.first);
        changed = true;
      }

      if (!changed) break;
    }
    return current;
  }

  static void _checkUnclosedInlineMarkers(
    String raw,
    _LineSpan line,
    List<MarkdownIssue> issues,
  ) {
    // 1. Inline-Code (`) prüfen
    final backticks = RegExp(r'`').allMatches(raw).toList();
    if (backticks.length.isOdd) {
      final firstOpen = backticks.last;
      issues.add(
        MarkdownIssue(
          ruleId: 'MD037-CODE',
          severity: MarkdownIssueSeverity.warning,
          lineNumber: line.lineNumber,
          startOffset: line.startOffset + firstOpen.start,
          endOffset: line.endOffset,
          title: 'Nicht geschlossener Inline-Code (`)',
          message: 'In dieser Zeile fehlt ein schließendes Backtick (`).',
          explanation:
              'Inline-Code wird in Markdown mit einem Backtick (`) begonnen und beendet. Bleibt das zweite Backtick aus, wird der Text nicht als Code dargestellt.',
          exampleBefore: 'Nutze `flutter test im Terminal',
          exampleAfter: 'Nutze `flutter test` im Terminal',
          replacement: '${raw.substring(firstOpen.start)}`',
        ),
      );
      return;
    }

    // Inline-Code-Inhalte für weitere Prüfungen ausblenden
    final withoutCode = raw.replaceAllMapped(
      RegExp(r'`[^`]*`'),
      (m) => ' ' * (m.end - m.start),
    );

    // 2. Fett (**) prüfen
    final boldMatches = RegExp(r'\*\*').allMatches(withoutCode).toList();
    if (boldMatches.length.isOdd) {
      final openMatch = boldMatches.last;
      issues.add(
        MarkdownIssue(
          ruleId: 'MD037-BOLD',
          severity: MarkdownIssueSeverity.warning,
          lineNumber: line.lineNumber,
          startOffset: line.startOffset + openMatch.start,
          endOffset: line.endOffset,
          title: 'Fett-Formatierung (**) nicht geschlossen',
          message: 'In dieser Zeile fehlt ein schließendes "**".',
          explanation:
              'Um Text fett darzustellen, muss er auf beiden Seiten von doppelten Sternchen (**) umschlossen sein. Fehlt das schließende **, werden die Sternchen direkt im Text angezeigt.',
          exampleBefore: 'Das ist **sehr wichtig',
          exampleAfter: 'Das ist **sehr wichtig**',
          replacement: '${raw.substring(openMatch.start)}**',
        ),
      );
    }

    // 3. Durchgestrichen (~~) prüfen
    final strikeMatches = RegExp(r'~~').allMatches(withoutCode).toList();
    if (strikeMatches.length.isOdd) {
      final openMatch = strikeMatches.last;
      issues.add(
        MarkdownIssue(
          ruleId: 'MD037-STRIKE',
          severity: MarkdownIssueSeverity.warning,
          lineNumber: line.lineNumber,
          startOffset: line.startOffset + openMatch.start,
          endOffset: line.endOffset,
          title: 'Durchgestrichen (~~) nicht geschlossen',
          message: 'In dieser Zeile fehlt ein schließendes "~~".',
          explanation:
              'Durchgestrichener Text benötigt am Anfang und Ende jeweils zwei Tilden (~~). Fehlt das abschließende Paar, wird der Text nicht durchgestrichen.',
          exampleBefore: '~~Alter Text',
          exampleAfter: '~~Alter Text~~',
          replacement: '${raw.substring(openMatch.start)}~~',
        ),
      );
    }
  }

  static bool _isTableRow(String trimmed) {
    return trimmed.startsWith('|') && trimmed.contains('|') && trimmed.length > 2;
  }

  static bool _isTableSeparatorRow(String trimmed) {
    return RegExp(r'^\|?(\s*:?-{2,}:?\s*\|)+\s*:?-{2,}:?\s*\|?$')
        .hasMatch(trimmed);
  }

  static int _countTableColumns(String trimmed) {
    var inner = trimmed;
    if (inner.startsWith('|')) inner = inner.substring(1);
    if (inner.endsWith('|')) inner = inner.substring(0, inner.length - 1);
    if (inner.trim().isEmpty) return 0;
    return inner.split('|').length;
  }

  static List<_LineSpan> _splitLinesWithOffsets(String text) {
    final result = <_LineSpan>[];
    var offset = 0;
    var lineNum = 1;

    while (offset <= text.length) {
      final nextLf = text.indexOf('\n', offset);
      if (nextLf == -1) {
        final content = text.substring(offset);
        result.add(
          _LineSpan(
            lineNumber: lineNum,
            startOffset: offset,
            endOffset: text.length,
            newlineLength: 0,
            content: content,
          ),
        );
        break;
      }

      final hasCr = nextLf > offset && text.codeUnitAt(nextLf - 1) == 13;
      final contentEnd = hasCr ? nextLf - 1 : nextLf;
      final newlineLen = hasCr ? 2 : 1;
      result.add(
        _LineSpan(
          lineNumber: lineNum,
          startOffset: offset,
          endOffset: contentEnd,
          newlineLength: newlineLen,
          content: text.substring(offset, contentEnd),
        ),
      );
      offset = nextLf + 1;
      lineNum++;
    }

    return result;
  }
}

class _LineSpan {
  final int lineNumber;
  final int startOffset;
  final int endOffset;
  final int newlineLength;
  final String content;

  const _LineSpan({
    required this.lineNumber,
    required this.startOffset,
    required this.endOffset,
    required this.newlineLength,
    required this.content,
  });
}
