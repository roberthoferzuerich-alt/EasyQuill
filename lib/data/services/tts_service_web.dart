import 'dart:js_interop';
import 'package:web/web.dart' as web;

bool get isSupported => true;

Future<List<({String name, String lang})>> getAvailableVoices() async {
  try {
    final synth = web.window.speechSynthesis;
    var voices = synth.getVoices().toDart;
    if (voices.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      voices = synth.getVoices().toDart;
    }
    return voices.map((v) => (name: v.name, lang: v.lang)).toList();
  } catch (_) {
    return const [];
  }
}

Future<bool> speak(
  String text, {
  double rate = 1.0,
  double pitch = 1.0,
  String lang = 'de-CH',
  String? voiceName,
  void Function()? onComplete,
}) async {
  final clean = text.trim();
  if (clean.isEmpty) return false;
  try {
    final synth = web.window.speechSynthesis;
    synth.cancel();
    final utterance = web.SpeechSynthesisUtterance(clean);
    utterance.lang = lang;
    utterance.rate = rate.clamp(0.5, 2.0);
    utterance.pitch = pitch.clamp(0.5, 2.0);

    if (voiceName != null && voiceName.trim().isNotEmpty) {
      final voices = synth.getVoices().toDart;
      for (final v in voices) {
        if (v.name == voiceName) {
          utterance.voice = v;
          if (v.lang.isNotEmpty) {
            utterance.lang = v.lang;
          }
          break;
        }
      }
    }

    if (onComplete != null) {
      utterance.onend = ((web.Event _) {
        onComplete();
      }).toJS;
      utterance.onerror = ((web.Event _) {
        onComplete();
      }).toJS;
    }
    synth.speak(utterance);
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> pause() async {
  try {
    web.window.speechSynthesis.pause();
  } catch (_) {}
}

Future<void> resume() async {
  try {
    web.window.speechSynthesis.resume();
  } catch (_) {}
}

Future<void> stop() async {
  try {
    web.window.speechSynthesis.cancel();
  } catch (_) {}
}
