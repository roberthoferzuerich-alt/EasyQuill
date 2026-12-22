import 'package:easy_quill/data/services/markdown_image_store.dart';
import 'package:easy_quill/features/editor/widgets/floating_image_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const sampleBase64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
  const sampleDataUrl = 'data:image/png;base64,$sampleBase64';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MarkdownImageStore.resetForTesting();
  });

  test('FloatingImageSpec serializes, parses, and converts caption to HTML figure', () {
    const spec = FloatingImageSpec(
      alt: 'Das weiße Einhorn im Wald',
      source: 'eqimg://bild_1',
      align: ImageFloatAlign.right,
      width: 220,
    );

    final mdLine = spec.toMarkdown();
    expect(
      mdLine,
      '![Das weiße Einhorn im Wald|float=right,width=220](eqimg://bild_1)',
    );

    final parsed = FloatingImageSpec.tryParseLine(mdLine);
    expect(parsed, isNotNull);
    expect(parsed!.hasCaption, isTrue);
    expect(parsed.alt, 'Das weiße Einhorn im Wald');
    expect(parsed.source, 'eqimg://bild_1');
    expect(parsed.align, ImageFloatAlign.right);
    expect(parsed.width, 220);

    final html = FloatingImageSpec.replaceWithHtmlFloats(mdLine);
    expect(html, contains('float: right;'));
    expect(html, contains('<figcaption'));
    expect(html, contains('Das weiße Einhorn im Wald'));
  });

  test('buildTwoColumnGallery generates centered 2-column Markdown table with captions', () {
    final gallery = FloatingImageSpec.buildTwoColumnGallery(
      source1: 'eqimg://bild_1',
      caption1: 'Das weiße Einhorn im Wald',
      source2: 'eqimg://bild_2',
      caption2: 'Zoe begegnet Luminos im Mondlicht',
    );

    expect(gallery, contains('| Bild 1 | Bild 2 |'));
    expect(gallery, contains('| :---: | :---: |'));
    expect(gallery, contains('| ![Bild](eqimg://bild_1) | ![Bild](eqimg://bild_2) |'));
    expect(
      gallery,
      contains('| *Das weiße Einhorn im Wald* | *Zoe begegnet Luminos im Mondlicht* |'),
    );
  });

  testWidgets('FloatingImageOverlay selects paragraph, caption, alignment, and fixes frame', (
    WidgetTester tester,
  ) async {
    final ref = await MarkdownImageStore.saveDataUrl(sampleDataUrl);
    ImageFloatAlign? fixedAlign;
    double? fixedWidth;
    int? fixedParagraph;
    String? fixedCaption;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: FloatingImageOverlay(
              imageSource: ref,
              paragraphs: const [
                '# Das Einhorn',
                'Zoe ging tief in den dunklen Wald.',
                'Plötzlich sah sie Luminos im Mondlicht.',
              ],
              initialParagraphIndex: 1,
              onCancel: () {},
              onFix: ({
                required ImageFloatAlign align,
                required double width,
                required int paragraphIndex,
                required String caption,
                String? secondImageSource,
                String? secondCaption,
              }) {
                fixedAlign = align;
                fixedWidth = width;
                fixedParagraph = paragraphIndex;
                fixedCaption = caption;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Einen Absatz nach unten (Index 1 -> 2), Rechts wählen, Bildunterschrift eingeben, Fixieren
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rechts'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_frame_caption_field')),
      'Luminos im Mondlicht',
    );
    await tester.tap(find.byKey(const Key('floating_frame_fix_button')));
    await tester.pump();

    expect(fixedAlign, ImageFloatAlign.right);
    expect(fixedParagraph, 2);
    expect(fixedCaption, 'Luminos im Mondlicht');
    expect(fixedWidth, isNotNull);
  });

  testWidgets('WrappingMarkdownPreview renders floated image with caption and wrapped text', (
    WidgetTester tester,
  ) async {
    final ref = await MarkdownImageStore.saveDataUrl(sampleDataUrl);
    final mdData =
        '# Geschichte\n\n![Das weiße Einhorn|float=left,width=160]($ref)\n'
        'Es war einmal ein langer Absatz, der neben dem Bildrahmen beginnt und dann sauber unterhalb des Bildrahmens über die volle Breite weiterfließt.';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WrappingMarkdownPreview(
            data: mdData,
            textColor: Colors.black,
            fontSize: 15,
            styleSheet: MarkdownStyleSheet(),
            imageBuilder: (uri, title, alt) => const SizedBox(
              width: 160,
              height: 120,
              child: Placeholder(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Placeholder), findsOneWidget);
    expect(find.text('Das weiße Einhorn'), findsOneWidget);
    expect(find.textContaining('Es war einmal', findRichText: true), findsWidgets);
  });
}
