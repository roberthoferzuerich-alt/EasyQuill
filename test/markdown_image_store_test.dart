import 'dart:convert';
import 'package:easy_quill/data/services/markdown_image_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Gültiges 1x1 PNG als Base64
  const sampleBase64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
  const sampleDataUrl = 'data:image/png;base64,$sampleBase64';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MarkdownImageStore.resetForTesting();
  });

  test('saveDataUrl creates short eqimg:// ref and resolves bytes synchronously', () async {
    final ref = await MarkdownImageStore.saveDataUrl(sampleDataUrl);

    expect(ref.startsWith('eqimg://bild_'), isTrue);
    expect(ref.length, lessThan(40));

    final bytes = MarkdownImageStore.resolveBytesSync(ref);
    expect(bytes, isNotNull);
    expect(bytes, equals(base64.decode(sampleBase64)));
  });

  test('compactInlineDataUrls replaces long inline base64 images and expandReferences restores them', () async {
    const story =
        '# Meine Geschichte\n\nEs war einmal...\n\n![Titelbild]($sampleDataUrl)\n\nUnd weiter geht es.';

    final compacted = await MarkdownImageStore.compactInlineDataUrls(story);
    expect(compacted.contains('data:image/'), isFalse);
    expect(compacted.contains('![Titelbild](eqimg://bild_'), isTrue);
    expect(compacted.contains('# Meine Geschichte'), isTrue);
    expect(compacted.contains('Und weiter geht es.'), isTrue);

    final expanded = MarkdownImageStore.expandReferences(compacted);
    expect(expanded, equals(story));
  });
}
