bool get isSupported => false;

Future<List<({String name, String lang})>> getAvailableVoices() async =>
    const [];

Future<bool> speak(
  String text, {
  double rate = 1.0,
  double pitch = 1.0,
  String lang = 'de-CH',
  String? voiceName,
  void Function()? onComplete,
}) async =>
    false;

Future<void> pause() async {}

Future<void> resume() async {}

Future<void> stop() async {}
