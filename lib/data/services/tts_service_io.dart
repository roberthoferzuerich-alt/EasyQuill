import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

const MethodChannel _androidTtsChannel = MethodChannel('easy_quill/tts');
bool _androidChannelInitialized = false;
void Function()? _activeAndroidOnComplete;

Process? _activeTtsProcess;

bool get isSupported => Platform.isWindows || Platform.isAndroid;

void _ensureAndroidChannelHandler() {
  if (_androidChannelInitialized) return;
  _androidChannelInitialized = true;
  _androidTtsChannel.setMethodCallHandler((call) async {
    if (call.method == 'onComplete') {
      final cb = _activeAndroidOnComplete;
      _activeAndroidOnComplete = null;
      cb?.call();
    }
  });
}

Future<List<({String name, String lang})>> getAvailableVoices() async {
  if (Platform.isAndroid) {
    try {
      _ensureAndroidChannelHandler();
      final raw = await _androidTtsChannel.invokeMethod<List<dynamic>>(
        'getVoices',
      );
      if (raw == null) return const [];
      final voices = <({String name, String lang})>[];
      for (final item in raw) {
        if (item is Map) {
          final name = item['name']?.toString() ?? '';
          final lang = item['lang']?.toString() ?? '';
          if (name.isNotEmpty) {
            voices.add((name: name, lang: lang));
          }
        }
      }
      return voices;
    } catch (_) {
      return const [];
    }
  }

  if (!Platform.isWindows) return const [];
  try {
    final result = await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      'Add-Type -AssemblyName System.Speech; '
          '\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; '
          '\$s.GetInstalledVoices() | ForEach-Object { "\$(\$_.VoiceInfo.Name)||\$(\$_.VoiceInfo.Culture.Name)" }',
    ]);
    if (result.exitCode != 0) return const [];
    final lines = result.stdout.toString().split(RegExp(r'\r?\n'));
    final voices = <({String name, String lang})>[];
    for (final line in lines) {
      final parts = line.trim().split('||');
      if (parts.length == 2 && parts[0].isNotEmpty) {
        voices.add((name: parts[0], lang: parts[1]));
      }
    }
    return voices;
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

  if (Platform.isAndroid) {
    try {
      _ensureAndroidChannelHandler();
      _activeAndroidOnComplete = onComplete;
      final ok = await _androidTtsChannel.invokeMethod<bool>('speak', {
        'text': clean,
        'rate': rate.clamp(0.5, 2.0),
        'pitch': pitch.clamp(0.5, 2.0),
        'lang': lang,
        'voiceName': voiceName,
      });
      if (ok != true) {
        _activeAndroidOnComplete = null;
      }
      return ok == true;
    } catch (_) {
      _activeAndroidOnComplete = null;
      return false;
    }
  }

  if (!Platform.isWindows) return false;
  await stop();

  try {
    // Rate für Windows SpeechSynthesizer (-10 bis +10, 0 = normal)
    final winRate = ((rate - 1.0) * 6).round().clamp(-6, 6);
    final b64 = base64Encode(utf8.encode(clean));
    final voiceSelect = (voiceName != null && voiceName.trim().isNotEmpty)
        ? 'try { \$s.SelectVoice([System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String("${base64Encode(utf8.encode(voiceName.trim()))}"))); } catch {}; '
        : '';
    final script =
        'Add-Type -AssemblyName System.Speech; '
        '\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; '
        '$voiceSelect'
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
  if (Platform.isAndroid) {
    _activeAndroidOnComplete = null;
    try {
      await _androidTtsChannel.invokeMethod<void>('stop');
    } catch (_) {}
    return;
  }
  try {
    _activeTtsProcess?.kill();
    _activeTtsProcess = null;
  } catch (_) {}
}
