import 'package:shared_preferences/shared_preferences.dart';
import 'tts_service_stub.dart'
    if (dart.library.io) 'tts_service_io.dart'
    if (dart.library.js_interop) 'tts_service_web.dart' as impl;

/// Informationen zu einer verfügbaren Vorlese-Stimme auf dem Gerät/Browser.
class TtsVoiceInfo {
  final String name;
  final String lang;

  const TtsVoiceInfo({required this.name, required this.lang});

  bool get isSwissGerman => lang.toLowerCase().startsWith('de-ch');
  bool get isGerman => lang.toLowerCase().startsWith('de');
}

/// Vorkonfigurierte Erzähl-Stile für den Vorlese-Assistenten & Buchmodus.
enum TtsStoryPreset {
  maerlitante,
  chasperli,
  guteNacht,
  standard,
}

extension TtsStoryPresetMeta on TtsStoryPreset {
  String get label {
    switch (this) {
      case TtsStoryPreset.maerlitante:
        return 'Märlitante';
      case TtsStoryPreset.chasperli:
        return 'Chasperli';
      case TtsStoryPreset.guteNacht:
        return 'Gute Nacht';
      case TtsStoryPreset.standard:
        return 'Standard';
    }
  }

  String get subtitle {
    switch (this) {
      case TtsStoryPreset.maerlitante:
        return 'Warm & ruhig (Stil Märlitante, de-CH)';
      case TtsStoryPreset.chasperli:
        return 'Lebhaft & gemütlich (Stil Chasperli, de-CH)';
      case TtsStoryPreset.guteNacht:
        return 'Extra sanft zum Einschlafen (de-CH)';
      case TtsStoryPreset.standard:
        return 'Neutrale Vorlesestimme';
    }
  }

  double get defaultRate {
    switch (this) {
      case TtsStoryPreset.maerlitante:
        return 0.88;
      case TtsStoryPreset.chasperli:
        return 1.02;
      case TtsStoryPreset.guteNacht:
        return 0.82;
      case TtsStoryPreset.standard:
        return 1.0;
    }
  }

  double get pitch {
    switch (this) {
      case TtsStoryPreset.maerlitante:
        return 1.08;
      case TtsStoryPreset.chasperli:
        return 0.92;
      case TtsStoryPreset.guteNacht:
        return 0.96;
      case TtsStoryPreset.standard:
        return 1.0;
    }
  }

  bool? get preferFemale {
    switch (this) {
      case TtsStoryPreset.maerlitante:
        return true;
      case TtsStoryPreset.chasperli:
        return false;
      case TtsStoryPreset.guteNacht:
        return true;
      case TtsStoryPreset.standard:
        return null;
    }
  }

  String get preferredLang => 'de-CH';
}

/// Plattformübergreifender Vorlese-Assistent (Text-to-Speech):
/// - WebApp: nutzt die native Browser-Sprachausgabe (`window.speechSynthesis`,
///   bevorzugt Schweizer Stimmen wie `de-CH` Leni / Jan in Edge).
/// - Windows Desktop: nutzt den eingebauten Windows-Sprachsynthesizer.
class TtsService {
  static const String _presetPrefsKey = 'tts_story_preset_v1';
  static const String _voicePrefsKey = 'tts_selected_voice_v1';

  static const List<String> _femaleHints = [
    'leni',
    'katja',
    'amala',
    'hedda',
    'anna',
    'ingrid',
    'elke',
    'gisela',
    'klarissa',
    'louisa',
    'maja',
    'seraphina',
    'tanja',
    'vicki',
    'petra',
    'female',
    'frau',
  ];

  static const List<String> _maleHints = [
    'jan',
    'conrad',
    'killian',
    'jonas',
    'stefan',
    'markus',
    'florian',
    'bernd',
    'christoph',
    'kasper',
    'klaus',
    'ralf',
    'yannick',
    'male',
    'mann',
  ];

  static bool get isSupported => impl.isSupported;

  static Future<({TtsStoryPreset preset, String? voiceName})>
      loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final presetName = prefs.getString(_presetPrefsKey);
    final preset = TtsStoryPreset.values.firstWhere(
      (p) => p.name == presetName,
      orElse: () => TtsStoryPreset.maerlitante,
    );
    final voice = prefs.getString(_voicePrefsKey);
    return (
      preset: preset,
      voiceName: (voice == null || voice.trim().isEmpty) ? null : voice.trim(),
    );
  }

  static Future<void> savePreferences({
    required TtsStoryPreset preset,
    String? voiceName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_presetPrefsKey, preset.name);
    if (voiceName == null || voiceName.trim().isEmpty) {
      await prefs.remove(_voicePrefsKey);
    } else {
      await prefs.setString(_voicePrefsKey, voiceName.trim());
    }
  }

  /// Liefert alle verfügbaren deutschsprachigen Stimmen (Schweizer `de-CH` zuerst).
  static Future<List<TtsVoiceInfo>> getAvailableVoices() async {
    final raw = await impl.getAvailableVoices();
    final voices = raw
        .map((v) => TtsVoiceInfo(name: v.name, lang: v.lang))
        .where((v) => v.name.trim().isNotEmpty)
        .toList();

    final german = voices.where((v) => v.isGerman).toList();
    final list = german.isNotEmpty ? german : voices;

    list.sort((a, b) {
      final scoreA = _voiceSortScore(a);
      final scoreB = _voiceSortScore(b);
      if (scoreA != scoreB) return scoreB.compareTo(scoreA);
      return a.name.compareTo(b.name);
    });
    return list;
  }

  static int _voiceSortScore(TtsVoiceInfo v) {
    final lowerName = v.name.toLowerCase();
    final lowerLang = v.lang.toLowerCase();
    var score = 0;
    if (lowerLang.startsWith('de-ch')) {
      score += 100;
    } else if (lowerLang.startsWith('de-at')) {
      score += 60;
    } else if (lowerLang.startsWith('de')) {
      score += 40;
    }
    if (lowerName.contains('natural') || lowerName.contains('neural')) {
      score += 30;
    }
    if (lowerName.contains('online')) {
      score += 10;
    }
    return score;
  }

  /// Wählt automatisch die passendste Stimme (bevorzugt `de-CH` + weiblich/männlich je nach Stil).
  static String? pickBestVoiceName(
    List<TtsVoiceInfo> voices, {
    bool? preferFemale,
    String preferredLang = 'de-CH',
  }) {
    if (voices.isEmpty) return null;

    TtsVoiceInfo? best;
    var bestScore = -1000;
    final prefLangLower = preferredLang.toLowerCase();

    for (final v in voices) {
      var score = _voiceSortScore(v);
      final lowerName = v.name.toLowerCase();
      final lowerLang = v.lang.toLowerCase();

      if (lowerLang.startsWith(prefLangLower)) {
        score += 40;
      }

      if (preferFemale != null) {
        final isFemale = _femaleHints.any(lowerName.contains);
        final isMale = _maleHints.any(lowerName.contains);
        if (preferFemale) {
          if (isFemale) score += 80;
          if (isMale) score -= 50;
        } else {
          if (isMale) score += 80;
          if (isFemale) score -= 50;
        }
      }

      if (score > bestScore) {
        bestScore = score;
        best = v;
      }
    }
    return best?.name;
  }

  /// Bereinigt Markdown-Syntax für flüssiges Vorlesen (entfernt Bilder,
  /// Seitenumbrüche, Code-Marker und Formatierungszeichen).
  static String stripMarkdownForSpeech(String markdown) {
    final text = markdown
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

  /// Bereitet Geschichten-Text für einen bestimmten Erzähl-Stil auf
  /// (fügt natürliche Pausen nach Kapitelüberschriften und Absätzen ein).
  static String prepareStorySpeechText(
    String markdown, {
    TtsStoryPreset preset = TtsStoryPreset.standard,
  }) {
    if (preset == TtsStoryPreset.standard) {
      return stripMarkdownForSpeech(markdown);
    }

    // Überschriften mit sanfter Erzählpause abschließen
    final withHeadingPauses = markdown.replaceAllMapped(
      RegExp(r'^(#{1,6})\s+(.+)$', multiLine: true),
      (m) {
        final heading = m.group(2)!.trim();
        if (heading.endsWith('.') ||
            heading.endsWith('!') ||
            heading.endsWith('?')) {
          return '$heading ...';
        }
        return '$heading. ...';
      },
    );

    // Absätze sanft voneinander trennen
    final paragraphs = withHeadingPauses
        .split(RegExp(r'\n\s*\n'))
        .map(stripMarkdownForSpeech)
        .where((p) => p.isNotEmpty)
        .toList();

    return paragraphs.join(' ... ');
  }

  /// Startet das Vorlesen mit einstellbarer Geschwindigkeit, Tonhöhe, Stil & Stimme.
  static Future<bool> speak(
    String text, {
    double rate = 1.0,
    double pitch = 1.0,
    String lang = 'de-CH',
    String? voiceName,
    bool? preferFemale,
    void Function()? onComplete,
  }) async {
    String? resolvedVoice = voiceName;
    if (resolvedVoice == null || resolvedVoice.trim().isEmpty) {
      final voices = await getAvailableVoices();
      resolvedVoice = pickBestVoiceName(
        voices,
        preferFemale: preferFemale,
        preferredLang: lang,
      );
    }
    return impl.speak(
      text,
      rate: rate,
      pitch: pitch,
      lang: lang,
      voiceName: resolvedVoice,
      onComplete: onComplete,
    );
  }

  static Future<void> pause() => impl.pause();

  static Future<void> resume() => impl.resume();

  static Future<void> stop() => impl.stop();
}
