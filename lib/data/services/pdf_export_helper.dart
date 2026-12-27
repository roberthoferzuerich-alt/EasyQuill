import 'dart:typed_data';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class PdfFontBundle {
  final pw.ThemeData? theme;
  final pw.Font? monoFont;
  final bool hasUnicodeFont;
  final bool hasSymbolsFont;

  const PdfFontBundle({
    required this.theme,
    required this.monoFont,
    required this.hasUnicodeFont,
    this.hasSymbolsFont = false,
  });
}

class PdfExportHelper {
  static PdfFontBundle? _cachedFonts;

  /// Lädt Unicode-fähige Google Fonts (Noto Sans + Noto Sans Mono) für PDF/Druck.
  /// Fällt offline sauber auf Standard-PDF-Fonts + Zeichenbereinigung zurück.
  static Future<PdfFontBundle> loadFonts() async {
    if (_cachedFonts != null) return _cachedFonts!;
    try {
      final regular = await PdfGoogleFonts.notoSansRegular();
      final bold = await PdfGoogleFonts.notoSansBold();
      final italic = await PdfGoogleFonts.notoSansItalic();
      final boldItalic = await PdfGoogleFonts.notoSansBoldItalic();
      final mono = await PdfGoogleFonts.notoSansMonoRegular();

      pw.Font? symbols;
      try {
        symbols = await PdfGoogleFonts.notoSansSymbolsRegular();
      } catch (_) {}

      _cachedFonts = PdfFontBundle(
        theme: pw.ThemeData.withFont(
          base: regular,
          bold: bold,
          italic: italic,
          boldItalic: boldItalic,
          fontFallback: symbols != null ? [symbols] : const [],
        ),
        monoFont: mono,
        hasUnicodeFont: true,
        hasSymbolsFont: symbols != null,
      );
      return _cachedFonts!;
    } catch (e) {
      debugPrint('PdfExportHelper: Unicode-Font Fallback aktiv ($e)');
      return const PdfFontBundle(
        theme: null,
        monoFont: null,
        hasUnicodeFont: false,
      );
    }
  }

  /// Bereinigt Sonderzeichen, die in PDF-Schriften sonst als ▯ (Kästchen) erscheinen.
  static String sanitizeText(
    String input, {
    required bool hasUnicodeFont,
    bool hasSymbolsFont = false,
  }) {
    var text = input
        // Unsichtbare Steuer-/Zero-Width-Zeichen entfernen
        .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF\uFE0E\uFE0F]'), '')
        // Häufige Emojis / Symbole durch sauberen Text ersetzen
        .replaceAll('✅', '[OK]')
        .replaceAll('❌', '[X]')
        .replaceAll('⚠️', '[!]')
        .replaceAll('⚠', '[!]')
        .replaceAll('🔒', '[Gesperrt]')
        .replaceAll('🔓', '')
        .replaceAll('☐', '[ ]')
        .replaceAll('☑', '[x]')
        .replaceAll('✓', '[x]')
        .replaceAll('✔', '[x]')
        .replaceAll('✗', '[ ]')
        .replaceAll('✘', '[ ]');

    // Verbleibende Farbig-Emojis / Piktogramme entfernen (nicht in Noto Sans / Helvetica)
    text = text.replaceAll(
      RegExp(
        r'[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}]',
        unicode: true,
      ),
      '',
    );

    // Pfeile sind nicht in Noto Sans enthalten (nur in Noto Sans Symbols)
    if (!hasSymbolsFont) {
      text = text
          .replaceAll('→', '->')
          .replaceAll('←', '<-')
          .replaceAll('⇒', '=>')
          .replaceAll('⇐', '<=')
          .replaceAll('↔', '<->');
    }

    if (!hasUnicodeFont) {
      // WinAnsi / Helvetica Fallback: alle typografischen Unicode-Zeichen ersetzen
      text = text
          .replaceAll('—', ' - ')
          .replaceAll('–', '-')
          .replaceAll('−', '-')
          .replaceAll('→', '->')
          .replaceAll('←', '<-')
          .replaceAll('⇒', '=>')
          .replaceAll('⇐', '<=')
          .replaceAll('↔', '<->')
          .replaceAll('…', '...')
          .replaceAll('•', '*')
          .replaceAll('„', '"')
          .replaceAll('“', '"')
          .replaceAll('”', '"')
          .replaceAll('‚', "'")
          .replaceAll('‘', "'")
          .replaceAll('’', "'")
          .replaceAll('€', 'EUR')
          .replaceAll('\u00A0', ' ');

      // Alles außerhalb von Latin-1 (U+00FF) bereinigen, damit nie ▯ gedruckt wird
      final buffer = StringBuffer();
      for (final rune in text.runes) {
        if (rune <= 0xFF || rune == 0x0A || rune == 0x0D || rune == 0x09) {
          buffer.writeCharCode(rune);
        }
      }
      text = buffer.toString();
    }

    return text;
  }

  static final RegExp _inlineMarkdownRegex = RegExp(
    r'(\*\*\*(.+?)\*\*\*)'
    r'|(\*\*(.+?)\*\*)'
    r'|(__(.+?)__)'
    r'|(\*(?!\s)(.+?)(?<!\s)\*)'
    r'|(`([^`]+)`)'
    r'|(~~(.+?)~~)'
    r'|(\[([^\]]+)\]\(([^)]+)\))',
  );

  /// Parst Inline-Markdown (**Fett**, *Kursiv*, `Code`, ~~Durchgestrichen~~, [Links](url))
  /// in echte PDF-TextSpans.
  static List<pw.InlineSpan> parseInlineMarkdown(
    String raw, {
    pw.TextStyle? baseStyle,
    pw.Font? monoFont,
    required bool hasUnicodeFont,
    bool hasSymbolsFont = false,
  }) {
    final effectiveBase = baseStyle ?? const pw.TextStyle(fontSize: 11);
    final spans = <pw.InlineSpan>[];
    var currentIndex = 0;

    String clean(String s) => sanitizeText(
          s,
          hasUnicodeFont: hasUnicodeFont,
          hasSymbolsFont: hasSymbolsFont,
        );

    for (final match in _inlineMarkdownRegex.allMatches(raw)) {
      if (match.start > currentIndex) {
        final plain = clean(raw.substring(currentIndex, match.start));
        if (plain.isNotEmpty) {
          spans.add(pw.TextSpan(text: plain, style: effectiveBase));
        }
      }

      if (match.group(2) != null) {
        // ***bold italic***
        spans.add(
          pw.TextSpan(
            text: clean(match.group(2)!),
            style: effectiveBase.copyWith(
              fontWeight: pw.FontWeight.bold,
              fontStyle: pw.FontStyle.italic,
            ),
          ),
        );
      } else if (match.group(4) != null || match.group(6) != null) {
        // **bold** or __bold__
        final content = match.group(4) ?? match.group(6)!;
        spans.add(
          pw.TextSpan(
            text: clean(content),
            style: effectiveBase.copyWith(fontWeight: pw.FontWeight.bold),
          ),
        );
      } else if (match.group(8) != null) {
        // *italic*
        spans.add(
          pw.TextSpan(
            text: clean(match.group(8)!),
            style: effectiveBase.copyWith(fontStyle: pw.FontStyle.italic),
          ),
        );
      } else if (match.group(10) != null) {
        // `code`
        spans.add(
          pw.TextSpan(
            text: clean(match.group(10)!),
            style: effectiveBase.copyWith(
              font: monoFont ?? pw.Font.courier(),
              fontSize: (effectiveBase.fontSize ?? 11) - 0.5,
              background: const pw.BoxDecoration(color: PdfColors.grey200),
            ),
          ),
        );
      } else if (match.group(12) != null) {
        // ~~strikethrough~~
        spans.add(
          pw.TextSpan(
            text: clean(match.group(12)!),
            style: effectiveBase.copyWith(
              decoration: pw.TextDecoration.lineThrough,
            ),
          ),
        );
      } else if (match.group(14) != null) {
        // [label](url)
        spans.add(
          pw.TextSpan(
            text: clean(match.group(14)!),
            style: effectiveBase.copyWith(
              color: PdfColors.blue800,
              decoration: pw.TextDecoration.underline,
            ),
          ),
        );
      }

      currentIndex = match.end;
    }

    if (currentIndex < raw.length) {
      final tail = clean(raw.substring(currentIndex));
      if (tail.isNotEmpty) {
        spans.add(pw.TextSpan(text: tail, style: effectiveBase));
      }
    }

    if (spans.isEmpty) {
      spans.add(
        pw.TextSpan(
          text: clean(raw),
          style: effectiveBase,
        ),
      );
    }

    return spans;
  }

  /// Erkennt explizite Seitenumbruch-Marker im Markdown (`<!-- pagebreak -->` oder `\pagebreak`).
  static final RegExp pageBreakLineRegex = RegExp(
    r'^\s*(?:<!--\s*pagebreak\s*-->|\\pagebreak|<div\s+style="page-break-after:\s*always;?">\s*</div>)\s*$',
    caseSensitive: false,
    multiLine: true,
  );

  /// Erzeugt sauber formatierte PDF-Widgets aus einem Markdown-Dokument.
  static Future<List<pw.Widget>> buildMarkdownWidgets({
    required String title,
    required String markdownText,
    required bool hasUnicodeFont,
    bool hasSymbolsFont = false,
    pw.Font? monoFont,
    Future<pw.ImageProvider?> Function(String source)? fetchImage,
  }) async {
    final widgets = <pw.Widget>[];
    final cleanTitle = sanitizeText(
      title.trim().isEmpty ? 'Notiz' : title.trim(),
      hasUnicodeFont: hasUnicodeFont,
      hasSymbolsFont: hasSymbolsFont,
    );

    widgets.add(
      pw.Header(
        level: 0,
        child: pw.Text(
          cleanTitle,
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
        ),
      ),
    );
    widgets.add(pw.SizedBox(height: 6));

    final lines = markdownText.replaceAll('\r\n', '\n').split('\n');
    final imgRegex = RegExp(r'!\[.*?\]\((.*?)\)');
    final headingRegex = RegExp(r'^(#{1,4})\s+(.*)$');
    final bulletRegex = RegExp(r'^(\s*)[-*+]\s+(.*)$');
    final numberedRegex = RegExp(r'^(\s*)(\d+)\.\s+(.*)$');
    final hrRegex = RegExp(r'^\s*([-*_])\s*\1\s*\1[\s\-*_]*$');

    var skippedDuplicateH1 = false;
    var i = 0;

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      // Fenced Code-Block ``` (seitenumbruchfähig, damit lange/ungeschlossene Blöcke nie überlaufen)
      if (trimmed.startsWith('```')) {
        final codeLines = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.add(
            sanitizeText(
              lines[i],
              hasUnicodeFont: hasUnicodeFont,
              hasSymbolsFont: hasSymbolsFont,
            ),
          );
          i++;
        }
        if (i < lines.length) i++; // Schließendes ``` überspringen

        if (codeLines.isEmpty) {
          continue;
        }

        // In kleine, seitenumbruchfähige Blöcke aufteilen (verhindert "Widget won't fit into the page")
        const int linesPerChunk = 18;
        final totalChunks = (codeLines.length / linesPerChunk).ceil();
        widgets.add(pw.SizedBox(height: 6));
        for (var chunkIdx = 0; chunkIdx < totalChunks; chunkIdx++) {
          final start = chunkIdx * linesPerChunk;
          final end = (start + linesPerChunk).clamp(0, codeLines.length);
          final chunkText = codeLines.sublist(start, end).join('\n');
          final isFirst = chunkIdx == 0;
          final isLast = chunkIdx == totalChunks - 1;
          widgets.add(
            pw.Container(
              width: double.infinity,
              padding: pw.EdgeInsets.fromLTRB(
                10,
                isFirst ? 8 : 2,
                10,
                isLast ? 8 : 2,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border(
                  left: const pw.BorderSide(color: PdfColors.grey300, width: 0.5),
                  right: const pw.BorderSide(color: PdfColors.grey300, width: 0.5),
                  top: isFirst
                      ? const pw.BorderSide(color: PdfColors.grey300, width: 0.5)
                      : pw.BorderSide.none,
                  bottom: isLast
                      ? const pw.BorderSide(color: PdfColors.grey300, width: 0.5)
                      : pw.BorderSide.none,
                ),
              ),
              child: pw.Text(
                chunkText,
                style: pw.TextStyle(
                  font: monoFont ?? pw.Font.courier(),
                  fontSize: 9.5,
                ),
              ),
            ),
          );
        }
        widgets.add(pw.SizedBox(height: 6));
        continue;
      }

      // Markdown-Tabelle (direkt als SpanningWidget ohne pw.Padding-Wrapper)
      if (trimmed.startsWith('|') &&
          i + 1 < lines.length &&
          RegExp(r'^\s*\|[\s:\-|]+\|\s*$').hasMatch(lines[i + 1])) {
        final tableRows = <List<String>>[];
        List<String> splitRow(String r) {
          var s = r.trim();
          if (s.startsWith('|')) s = s.substring(1);
          if (s.endsWith('|')) s = s.substring(0, s.length - 1);
          return s.split('|').map((c) => c.trim()).toList();
        }

        final headers = splitRow(line);
        i += 2; // Header + Separator überspringen
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          tableRows.add(splitRow(lines[i]));
          i++;
        }

        final colCount = headers.length;
        final builtDataRows = <pw.TableRow>[];
        for (final row in tableRows) {
          final cells = <pw.Widget>[];
          for (var c = 0; c < colCount; c++) {
            final cell = c < row.length ? row[c] : '';
            final cellImgMatch = imgRegex.firstMatch(cell);
            pw.ImageProvider? cellPdfImage;
            if (cellImgMatch != null && fetchImage != null) {
              final src = cellImgMatch.group(1);
              if (src != null && src.isNotEmpty) {
                cellPdfImage = await fetchImage(src);
              }
            }
            if (cellPdfImage != null) {
              cells.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.all(5),
                  child: pw.Center(
                    child: pw.ConstrainedBox(
                      constraints: const pw.BoxConstraints(maxHeight: 190),
                      child: pw.Image(cellPdfImage, fit: pw.BoxFit.contain),
                    ),
                  ),
                ),
              );
            } else {
              cells.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.all(5),
                  child: pw.RichText(
                    text: pw.TextSpan(
                      children: parseInlineMarkdown(
                        cell,
                        baseStyle: const pw.TextStyle(fontSize: 10),
                        monoFont: monoFont,
                        hasUnicodeFont: hasUnicodeFont,
                        hasSymbolsFont: hasSymbolsFont,
                      ),
                    ),
                  ),
                ),
              );
            }
          }
          builtDataRows.add(pw.TableRow(children: cells));
        }

        widgets.add(pw.SizedBox(height: 6));
        widgets.add(
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: headers
                    .map(
                      (h) => pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.RichText(
                          text: pw.TextSpan(
                            children: parseInlineMarkdown(
                              h,
                              baseStyle: pw.TextStyle(
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                              ),
                              monoFont: monoFont,
                              hasUnicodeFont: hasUnicodeFont,
                              hasSymbolsFont: hasSymbolsFont,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              ...builtDataRows,
            ],
          ),
        );
        widgets.add(pw.SizedBox(height: 6));
        continue;
      }

      // Bild ![alt](src) (inkl. optionaler Float-Metadaten & Bildunterschrift)
      final imgMatch = RegExp(r'!\[([^\]]*)\]\(([^)]+)\)').firstMatch(line);
      if (imgMatch != null && fetchImage != null) {
        final rawAlt = (imgMatch.group(1) ?? '').trim();
        final imageSource = imgMatch.group(2)?.trim();
        final caption = rawAlt
            .replaceAll(RegExp(r'\|float=[^|\]]*'), '')
            .trim();
        if (imageSource != null && imageSource.isNotEmpty) {
          final pdfImage = await fetchImage(imageSource);
          if (pdfImage != null) {
            widgets.add(
              pw.Container(
                alignment: pw.Alignment.center,
                margin: const pw.EdgeInsets.symmetric(vertical: 8),
                child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    pw.ConstrainedBox(
                      constraints: const pw.BoxConstraints(maxHeight: 260),
                      child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
                    ),
                    if (caption.isNotEmpty &&
                        caption.toLowerCase() != 'bild') ...[
                      pw.SizedBox(height: 4),
                      pw.Text(
                        sanitizeText(
                          caption,
                          hasUnicodeFont: hasUnicodeFont,
                          hasSymbolsFont: hasSymbolsFont,
                        ),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontStyle: pw.FontStyle.italic,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }
        }
        i++;
        continue;
      }

      // Expliziter Seitenumbruch (<!-- pagebreak --> oder \pagebreak)
      if (pageBreakLineRegex.hasMatch(line)) {
        widgets.add(pw.NewPage());
        i++;
        continue;
      }

      // Trennlinie --- / *** / ___
      if (hrRegex.hasMatch(line)) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Divider(color: PdfColors.grey400, thickness: 0.7),
          ),
        );
        i++;
        continue;
      }

      // Überschriften # bis ####
      final headingMatch = headingRegex.firstMatch(trimmed);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final headingText = headingMatch.group(2)!.trim();
        final cleanHeading = sanitizeText(
          headingText,
          hasUnicodeFont: hasUnicodeFont,
        );

        // Doppelten Titel am Dokumentanfang vermeiden
        if (!skippedDuplicateH1 &&
            level == 1 &&
            widgets.length <= 2 &&
            cleanHeading.toLowerCase() == cleanTitle.toLowerCase()) {
          skippedDuplicateH1 = true;
          i++;
          continue;
        }

        final fontSize = switch (level) {
          1 => 18.0,
          2 => 15.5,
          3 => 13.5,
          _ => 12.0,
        };
        widgets.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(top: level == 1 ? 10 : 8, bottom: 4),
            child: pw.RichText(
              text: pw.TextSpan(
                children: parseInlineMarkdown(
                  headingText,
                  baseStyle: pw.TextStyle(
                    fontSize: fontSize,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  monoFont: monoFont,
                  hasUnicodeFont: hasUnicodeFont,
                  hasSymbolsFont: hasSymbolsFont,
                ),
              ),
            ),
          ),
        );
        i++;
        continue;
      }

      // Zitatblock >
      if (trimmed.startsWith('> ')) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 8, top: 3, bottom: 3),
            child: pw.Container(
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  left: pw.BorderSide(color: PdfColors.grey500, width: 2.5),
                ),
              ),
              padding: const pw.EdgeInsets.only(left: 10, top: 2, bottom: 2),
              child: pw.RichText(
                text: pw.TextSpan(
                  children: parseInlineMarkdown(
                    trimmed.substring(2),
                    baseStyle: pw.TextStyle(
                      fontSize: 10.5,
                      fontStyle: pw.FontStyle.italic,
                      color: PdfColors.grey700,
                    ),
                    monoFont: monoFont,
                    hasUnicodeFont: hasUnicodeFont,
                    hasSymbolsFont: hasSymbolsFont,
                  ),
                ),
              ),
            ),
          ),
        );
        i++;
        continue;
      }

      // Aufzählungslisten (inkl. eingerückter Unterpunkte & Checkboxen)
      final bulletMatch = bulletRegex.firstMatch(line);
      if (bulletMatch != null) {
        final indentSpaces = bulletMatch.group(1)!.length;
        final indentLevel = (indentSpaces ~/ 2).clamp(0, 4);
        var itemText = bulletMatch.group(2)!;
        String marker = hasUnicodeFont ? '•' : '-';

        if (itemText.startsWith('[ ] ')) {
          marker = '[ ]';
          itemText = itemText.substring(4);
        } else if (itemText.startsWith('[x] ') || itemText.startsWith('[X] ')) {
          marker = '[x]';
          itemText = itemText.substring(4);
        }

        widgets.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(
              left: 8.0 + indentLevel * 14.0,
              top: 2,
              bottom: 2,
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: marker.length > 1 ? 22 : 12,
                  child: pw.Text(
                    marker,
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Expanded(
                  child: pw.RichText(
                    text: pw.TextSpan(
                      children: parseInlineMarkdown(
                        itemText,
                        baseStyle: const pw.TextStyle(
                          fontSize: 11,
                          lineSpacing: 2,
                        ),
                        monoFont: monoFont,
                        hasUnicodeFont: hasUnicodeFont,
                        hasSymbolsFont: hasSymbolsFont,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Nummerierte Listen (inkl. Einrückung)
      final numMatch = numberedRegex.firstMatch(line);
      if (numMatch != null) {
        final indentSpaces = numMatch.group(1)!.length;
        final indentLevel = (indentSpaces ~/ 2).clamp(0, 4);
        final numberLabel = '${numMatch.group(2)!}.';
        final itemText = numMatch.group(3)!;

        widgets.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(
              left: 6.0 + indentLevel * 14.0,
              top: 2,
              bottom: 2,
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 20,
                  child: pw.Text(
                    numberLabel,
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Expanded(
                  child: pw.RichText(
                    text: pw.TextSpan(
                      children: parseInlineMarkdown(
                        itemText,
                        baseStyle: const pw.TextStyle(
                          fontSize: 11,
                          lineSpacing: 2,
                        ),
                        monoFont: monoFont,
                        hasUnicodeFont: hasUnicodeFont,
                        hasSymbolsFont: hasSymbolsFont,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Normaler Absatz oder Leerzeile (RichText direkt ohne Padding-Wrapper für sauberen Seitenumbruch)
      if (trimmed.isNotEmpty) {
        widgets.add(
          pw.RichText(
            text: pw.TextSpan(
              children: parseInlineMarkdown(
                trimmed,
                baseStyle: const pw.TextStyle(fontSize: 11, lineSpacing: 2),
                monoFont: monoFont,
                hasUnicodeFont: hasUnicodeFont,
                hasSymbolsFont: hasSymbolsFont,
              ),
            ),
          ),
        );
        widgets.add(pw.SizedBox(height: 4));
      } else {
        widgets.add(pw.SizedBox(height: 5));
      }

      i++;
    }

    return widgets;
  }

  /// Dezente Buch-Fußzeile für PDF-Druck mit Titel, optionalem Ersteller und
  /// fortlaufender Seitenzahl (`Seite X / Y`).
  static pw.Widget buildPageFooter(
    pw.Context context, {
    required String title,
    String? author,
    required bool hasUnicodeFont,
    bool hasSymbolsFont = false,
  }) {
    final cleanTitle = sanitizeText(
      title.trim().isEmpty ? 'EasyQuill' : title.trim(),
      hasUnicodeFont: hasUnicodeFont,
      hasSymbolsFont: hasSymbolsFont,
    );
    final cleanAuthor = (author ?? '').trim().isEmpty
        ? ''
        : sanitizeText(
            author!.trim(),
            hasUnicodeFont: hasUnicodeFont,
            hasSymbolsFont: hasSymbolsFont,
          );
    final leftLabel = cleanAuthor.isEmpty
        ? cleanTitle
        : '$cleanTitle  |  $cleanAuthor';

    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey300, width: 0.6),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              leftLabel,
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: const pw.TextStyle(
                fontSize: 8.5,
                color: PdfColors.grey600,
              ),
            ),
          ),
          pw.SizedBox(width: 12),
          pw.Text(
            'Seite ${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey700,
            ),
          ),
        ],
      ),
    );
  }

  /// Erstellt ein komplettes PDF-Geschichtenbuch (Sammelband) mit Deckblatt,
  /// Inhaltsverzeichnis und fortlaufend nummerierten Seiten.
  static Future<Uint8List> buildStoryBookPdf({
    required String bookTitle,
    String? subtitle,
    String? author,
    required List<({String title, String markdownText, String author})> stories,
    PdfPageFormat pageFormat = PdfPageFormat.a4,
    Future<pw.MemoryImage?> Function(String url)? fetchImage,
    PdfFontBundle? fontBundle,
  }) async {
    final fonts = fontBundle ?? await loadFonts();
    final pdfDoc = pw.Document(theme: fonts.theme);

    String clean(String value) => sanitizeText(
          value,
          hasUnicodeFont: fonts.hasUnicodeFont,
          hasSymbolsFont: fonts.hasSymbolsFont,
        );

    final safeBookTitle = clean(
      bookTitle.trim().isEmpty ? 'Geschichtenbuch' : bookTitle.trim(),
    );
    final safeSubtitle = clean((subtitle ?? '').trim());
    final safeAuthor = clean((author ?? '').trim());

    // Seite 1: Deckblatt
    pdfDoc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) => pw.Container(
          width: double.infinity,
          height: double.infinity,
          padding: const pw.EdgeInsets.all(36),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.amber800, width: 2),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
          ),
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                'EASYQUILL SAMMELBAND',
                style: pw.TextStyle(
                  fontSize: 11,
                  letterSpacing: 2.5,
                  color: PdfColors.amber900,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 22),
              pw.Container(width: 90, height: 2, color: PdfColors.amber700),
              pw.SizedBox(height: 28),
              pw.Text(
                safeBookTitle,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 30,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey900,
                ),
              ),
              if (safeSubtitle.isNotEmpty) ...[
                pw.SizedBox(height: 16),
                pw.Text(
                  safeSubtitle,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontStyle: pw.FontStyle.italic,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
              pw.SizedBox(height: 36),
              pw.Container(width: 90, height: 2, color: PdfColors.amber700),
              if (safeAuthor.isNotEmpty) ...[
                pw.SizedBox(height: 24),
                pw.Text(
                  'Von $safeAuthor',
                  style: const pw.TextStyle(
                    fontSize: 13,
                    color: PdfColors.grey800,
                  ),
                ),
              ],
              pw.SizedBox(height: 14),
              pw.Text(
                '${stories.length} ${stories.length == 1 ? 'Geschichte' : 'Geschichten'}',
                style: const pw.TextStyle(
                  fontSize: 11,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Seite 2: Inhaltsverzeichnis
    if (stories.isNotEmpty) {
      pdfDoc.addPage(
        pw.MultiPage(
          pageFormat: pageFormat,
          footer: (ctx) => buildPageFooter(
            ctx,
            title: safeBookTitle,
            author: safeAuthor,
            hasUnicodeFont: fonts.hasUnicodeFont,
            hasSymbolsFont: fonts.hasSymbolsFont,
          ),
          build: (pw.Context context) => [
            pw.Text(
              'Inhaltsverzeichnis',
              style: pw.TextStyle(
                fontSize: 22,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.grey900,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Divider(color: PdfColors.amber700, thickness: 1.2),
            pw.SizedBox(height: 14),
            for (var idx = 0; idx < stories.length; idx++)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 7),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(
                      color: PdfColors.grey200,
                      width: 0.6,
                    ),
                  ),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(
                      width: 28,
                      child: pw.Text(
                        '${idx + 1}.',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.amber900,
                        ),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            clean(stories[idx].title),
                            style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          if (stories[idx].author.trim().isNotEmpty)
                            pw.Text(
                              clean(stories[idx].author),
                              style: pw.TextStyle(
                                fontSize: 9.5,
                                fontStyle: pw.FontStyle.italic,
                                color: PdfColors.grey600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    // Seiten 3+: Alle Geschichten hintereinander, jede auf einer neuen Seite
    final allStoryWidgets = <pw.Widget>[];
    for (var i = 0; i < stories.length; i++) {
      if (i > 0) {
        allStoryWidgets.add(pw.NewPage());
      }
      final story = stories[i];
      final storyWidgets = await buildMarkdownWidgets(
        title: story.title,
        markdownText: story.markdownText,
        hasUnicodeFont: fonts.hasUnicodeFont,
        hasSymbolsFont: fonts.hasSymbolsFont,
        monoFont: fonts.monoFont,
        fetchImage: fetchImage,
      );
      allStoryWidgets.addAll(storyWidgets);
    }

    if (allStoryWidgets.isNotEmpty) {
      pdfDoc.addPage(
        pw.MultiPage(
          pageFormat: pageFormat,
          footer: (ctx) => buildPageFooter(
            ctx,
            title: safeBookTitle,
            author: safeAuthor,
            hasUnicodeFont: fonts.hasUnicodeFont,
            hasSymbolsFont: fonts.hasSymbolsFont,
          ),
          build: (pw.Context context) => allStoryWidgets,
        ),
      );
    }

    return pdfDoc.save();
  }
}
