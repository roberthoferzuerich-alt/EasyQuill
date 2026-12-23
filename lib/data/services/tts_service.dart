import 'tts_service_stub.dart'
    if (dart.library.io) 'tts_service_io.dart'
    if (dart.library.js_interop) 'tts_service_web.dart' as impl;

/// Plattformübergreifender Vorlese-Assistent (Text-to-Speech):
/// - WebApp: nutzt die native Browser-Sprachausgabe (`window.speechSynthesis`, de-DE).
/// - Windows Desktop: nutzt den eingebauten Windows-Sprachsynthesizer.
class TtsService {
  static bool get isSupported => impl.isSupported;

  /// Bereinigt Markdown-Syntax für flüssiges Vorlesen (entfernt Bilder,
  /// Seitenumbrüche, Code-Marker und Formatierungszeichen).
  static String stripMarkdownForSpeech(String markdown) {
    var text = markdown
        .replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ')
        .replaceAll(RegExp(r'\\pagebreak', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]+\)'), ' ')
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'`([^`]+)`'), r'$1')
        .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*_]{3,}\s*$', multiLine: true), ' ')
        .replaceAll(RegExp(r'^\s*>\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*+]\s+\[[ xX]\]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'[*_~]'), '')
        .replaceAll('|', ', ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text;
  }

  /// Startet das Vorlesen mit einstellbarer Geschwindigkeit (`rate`: 0.6 – 1.6).
  static Future<bool> speak(
    String text, {
    double rate = 1.0,
    String lang = 'de-DE',
    void Function()? onComplete,
  }) =>
      impl.speak(text, rate: rate, lang: lang, onComplete: onComplete);

  static Future<void> pause() => impl.pause();

  static Future<void> resume() => impl.resume();

  static Future<void> stop() => impl.stop();
}
