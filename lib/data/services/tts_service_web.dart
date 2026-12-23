import 'dart:js_interop';
import 'package:web/web.dart' as web;

bool get isSupported => true;

Future<bool> speak(
  String text, {
  double rate = 1.0,
  String lang = 'de-DE',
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
