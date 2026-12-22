import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:easy_quill/data/services/pdf_export_helper.dart';

void main() {
  group('PdfExportHelper.sanitizeText', () {
    test('replaces unsupported WinAnsi glyphs when unicode font is unavailable',
        () {
      const raw =
          'Windows 11 Installation — Lenovo LOQ – Tool starten → «Medium» → Stick ✅';
      final cleaned = PdfExportHelper.sanitizeText(raw, hasUnicodeFont: false);

      expect(cleaned, isNot(contains('—')));
      expect(cleaned, isNot(contains('–')));
      expect(cleaned, isNot(contains('→')));
      expect(cleaned, isNot(contains('✅')));
      expect(cleaned, contains('->'));
      expect(cleaned, contains('[OK]'));
      // Alle Zeichen liegen im sicheren Latin-1-Bereich (<= 0xFF)
      for (final rune in cleaned.runes) {
        expect(rune <= 0xFF, isTrue);
      }
    });

    test('preserves typographic unicode chars when unicode font is available',
        () {
      const raw = 'Installation — Lenovo → «Medium» ✅ 🪶';
      final cleanedWithSymbols = PdfExportHelper.sanitizeText(
        raw,
        hasUnicodeFont: true,
        hasSymbolsFont: true,
      );
      expect(cleanedWithSymbols, contains('—'));
      expect(cleanedWithSymbols, contains('→'));
      expect(cleanedWithSymbols, contains('«Medium»'));
      expect(cleanedWithSymbols, contains('[OK]'));
      expect(cleanedWithSymbols, isNot(contains('🪶')));

      final cleanedWithoutSymbols = PdfExportHelper.sanitizeText(
        raw,
        hasUnicodeFont: true,
        hasSymbolsFont: false,
      );
      expect(cleanedWithoutSymbols, contains('—'));
      expect(cleanedWithoutSymbols, contains('->'));
      expect(cleanedWithoutSymbols, isNot(contains('→')));
    });
  });

  group('PdfExportHelper.parseInlineMarkdown', () {
    test('parses bold, italic, code, and links without raw markdown tokens',
        () {
      final spans = PdfExportHelper.parseInlineMarkdown(
        '**USB-Stick:** *Standard* mit `Rufus` und [Link](https://example.com)',
        hasUnicodeFont: false,
      );

      final combined = spans
          .whereType<pw.TextSpan>()
          .map((s) => s.text ?? '')
          .join();
      expect(combined, 'USB-Stick: Standard mit Rufus und Link');
      expect(combined, isNot(contains('**')));
      expect(combined, isNot(contains('`')));
    });
  });

  group('PdfExportHelper.buildMarkdownWidgets', () {
    test('generates valid PDF bytes for complex Markdown with nested lists and rules',
        () async {
      const sampleMarkdown = '''
# Windows 11 Installation — Lenovo LOQ 17IRX10

## 1. Vorbereitung (an einem bestehenden Windows-PC)
- **USB-Stick:** Mindestens 8 GB (wird komplett gelöscht).
- **Stick erstellen:**
  * *Standard:* Media Creation Tool starten → «Installationsmedium» → USB-Speicherstick wählen.
  * *Ohne Konto:* ISO mit **Rufus** schreiben.
- [ ] Treiber herunterladen
- [x] LAN-Kabel bereitlegen — das spart Ärger.

---

| Schritt | Status |
| :--- | :--- |
| Vorbereitung | Offen |

```bash
flutter test
```

1. Laptop ausschalten, **Netzteil** anschliessen.
''';

      final widgets = await PdfExportHelper.buildMarkdownWidgets(
        title: 'Windows 11 Installation — Lenovo LOQ 17IRX10',
        markdownText: sampleMarkdown,
        hasUnicodeFont: false,
      );

      final doc = pw.Document();
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          build: (_) => widgets,
        ),
      );
      final bytes = await doc.save();
      expect(bytes, isNotEmpty);
      // PDF-Header prüfen (%PDF-)
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    test(
      'handles very long unclosed code blocks (> 2 pages) and tall tables without page overflow',
      () async {
        final longBody = List.generate(
          140,
          (i) =>
              'Kapitel ${i + 1}: Funkel und Mina wandern durch den glitzernden Zauberwald und suchen den Regenbogen-Stein.',
        ).join('\n');
        final sampleMarkdown = '```markdown\n# Funkel und Mina\n$longBody';

        final widgets = await PdfExportHelper.buildMarkdownWidgets(
          title: 'Funkel, Mina und der verschwundene Regenbogen-Stein',
          markdownText: sampleMarkdown,
          hasUnicodeFont: false,
        );

        final doc = pw.Document();
        doc.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            build: (_) => widgets,
          ),
        );
        final bytes = await doc.save();
        expect(bytes, isNotEmpty);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      },
    );

    test(
      'converts <!-- pagebreak --> and \\pagebreak markers into pw.NewPage widgets',
      () async {
        const sampleMarkdown = '''
# Kapitel 1
Text auf Seite 1.

<!-- pagebreak -->

# Kapitel 2
Text auf Seite 2.

\\pagebreak

# Kapitel 3
Text auf Seite 3.
''';

        final widgets = await PdfExportHelper.buildMarkdownWidgets(
          title: 'Geschichte mit Seitenumbrüchen',
          markdownText: sampleMarkdown,
          hasUnicodeFont: false,
        );

        final newPageCount = widgets.whereType<pw.NewPage>().length;
        expect(newPageCount, 2);

        final doc = pw.Document();
        doc.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            build: (_) => widgets,
          ),
        );
        final bytes = await doc.save();
        expect(bytes, isNotEmpty);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      },
    );
  });
}
