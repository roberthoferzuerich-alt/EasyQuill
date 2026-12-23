import 'dart:convert';
import 'dart:io';

Process? _activeTtsProcess;

bool get isSupported => Platform.isWindows;

Future<bool> speak(
  String text, {
  double rate = 1.0,
  String lang = 'de-DE',
  void Function()? onComplete,
}) async {
  final clean = text.trim();
  if (clean.isEmpty || !Platform.isWindows) return false;
  await stop();

  try {
    // Rate für Windows SpeechSynthesizer (-10 bis +10, 0 = normal)
    final winRate = ((rate - 1.0) * 6).round().clamp(-6, 6);
    final b64 = base64Encode(utf8.encode(clean));
    final script =
        'Add-Type -AssemblyName System.Speech; '
        '\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; '
        '\$s.Rate = $winRate; '
        '\$t = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String("$b64")); '
        '\$s.Speak(\$t);';

    final proc = await Process.start(
      'powershell',
      ['-NoProfile', '-Command', script],
    );
    _activeTtsProcess = proc;
    proc.exitCode.then((_) {
      if (_activeTtsProcess == proc) {
        _activeTtsProcess = null;
      }
      onComplete?.call();
    });
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> pause() async {
  await stop();
}

Future<void> resume() async {}

Future<void> stop() async {
  try {
    _activeTtsProcess?.kill();
    _activeTtsProcess = null;
  } catch (_) {}
}
