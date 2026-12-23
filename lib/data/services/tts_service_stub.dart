bool get isSupported => false;

Future<bool> speak(
  String text, {
  double rate = 1.0,
  String lang = 'de-DE',
  void Function()? onComplete,
}) async =>
    false;

Future<void> pause() async {}

Future<void> resume() async {}

Future<void> stop() async {}
