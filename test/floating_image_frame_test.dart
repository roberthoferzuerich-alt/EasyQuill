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

  test('FloatingImageSpec serializes, parses, and converts to HTML float', () {
    const spec = FloatingImageSpec(
      alt: 'Kapitelbild',
      source: 'eqimg://bild_1',
      align: ImageFloatAlign.right,
      width: 220,
    );

    final mdLine = spec.toMarkdown();
    expect(mdLine, '![Kapitelbild|float=right,width=220](eqimg://bild_1)');

    final parsed = FloatingImageSpec.tryParseLine(mdLine);
    expect(parsed, isNotNull);
    expect(parsed!.alt, 'Kapitelbild');
    expect(parsed.source, 'eqimg://bild_1');
    expect(parsed.align, ImageFloatAlign.right);
    expect(parsed.width, 220);

    final html = FloatingImageSpec.replaceWithHtmlFloats(mdLine);
    expect(html, contains('float: right;'));
    expect(html, contains('width: 220px;'));
  });

  testWidgets('FloatingImageOverlay switches alignment and fixes frame', (
    WidgetTester tester,
  ) async {
    final ref = await MarkdownImageStore.saveDataUrl(sampleDataUrl);
    ImageFloatAlign? fixedAlign;
    double? fixedWidth;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: FloatingImageOverlay(
              imageSource: ref,
              onCancel: () {},
              onFix: ({
                required ImageFloatAlign align,
                required double width,
                required double verticalFraction,
              }) {
                fixedAlign = align;
                fixedWidth = width;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Auf "Rechts" umstellen und fixieren
    await tester.tap(find.text('Rechts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('floating_frame_fix_button')));
    await tester.pump();

    expect(fixedAlign, ImageFloatAlign.right);
    expect(fixedWidth, isNotNull);
    expect(fixedWidth!, greaterThanOrEqualTo(110));
  });

  testWidgets('WrappingMarkdownPreview renders floated image with wrapped text', (
    WidgetTester tester,
  ) async {
    final ref = await MarkdownImageStore.saveDataUrl(sampleDataUrl);
    final mdData =
        '# Geschichte\n\n![Bild|float=left,width=160]($ref)\n'
        'Es war einmal ein langer Absatz, der neben dem Bildrahmen beginnt und dann sauber unterhalb des Bildrahmens über die volle Breite weiterfließt. '
        'Noch mehr Text sorgt dafür, dass der Textumbruch garantiert sowohl neben als auch unter dem Bild stattfindet.';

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
    expect(find.textContaining('Es war einmal', findRichText: true), findsWidgets);
  });
}
