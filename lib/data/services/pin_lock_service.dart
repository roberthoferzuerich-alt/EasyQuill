import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinLockService {
  static const String _pinHashKey = 'easy_quill_note_pin_hash';
  static const String _salt = 'easy_quill_pin_v1::';

  static String _hashPin(String pin) {
    final bytes = utf8.encode('$_salt$pin');
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (var round = 0; round < 32; round++) {
      for (final b in bytes) {
        h1 = ((h1 ^ b) * 0x01000193) & 0xFFFFFFFF;
        h2 = ((h2 ^ (b + round)) * 0x85ebca6b) & 0xFFFFFFFF;
      }
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  static Future<bool> hasPin() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_pinHashKey);
    return stored != null && stored.isNotEmpty;
  }

  static Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinHashKey, _hashPin(pin.trim()));
  }

  static Future<bool> verifyPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_pinHashKey);
    if (stored == null || stored.isEmpty) return false;
    return stored == _hashPin(pin.trim());
  }

  static Future<bool> promptAndVerifyPin(
    BuildContext context, {
    String title = 'Notiz entsperren',
  }) async {
    final exists = await hasPin();
    if (!context.mounted) return false;
    if (!exists) {
      return await _promptCreatePin(context);
    }

    final pinController = TextEditingController();
    String? errorText;

    final verified = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.lock_outline, color: Colors.amber),
              const SizedBox(width: 8),
              Expanded(child: Text(title)),
            ],
          ),
          content: TextField(
            controller: pinController,
            obscureText: true,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'PIN eingeben',
              errorText: errorText,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) async {
              final ok = await verifyPin(pinController.text);
              if (!dialogContext.mounted) return;
              if (ok) {
                Navigator.pop(dialogContext, true);
              } else {
                setDialogState(() => errorText = 'Falsche PIN');
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Abbrechen'),
            ),
            ElevatedButton(
              onPressed: () async {
                final ok = await verifyPin(pinController.text);
                if (!dialogContext.mounted) return;
                if (ok) {
                  Navigator.pop(dialogContext, true);
                } else {
                  setDialogState(() => errorText = 'Falsche PIN');
                }
              },
              child: const Text('Bestätigen'),
            ),
          ],
        ),
      ),
    );

    pinController.dispose();
    return verified == true;
  }

  static Future<bool> _promptCreatePin(BuildContext context) async {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorText;

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.lock_outline, color: Colors.amber),
              SizedBox(width: 8),
              Text('PIN für gesperrte Notizen'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Lege eine mindestens 4-stellige PIN fest, um gesperrte Notizen zu schützen.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinController,
                obscureText: true,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Neue PIN (mind. 4 Zeichen)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmController,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'PIN wiederholen',
                  errorText: errorText,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Abbrechen'),
            ),
            ElevatedButton(
              onPressed: () async {
                final p1 = pinController.text.trim();
                final p2 = confirmController.text.trim();
                if (p1.length < 4) {
                  setDialogState(
                    () => errorText = 'Mindestens 4 Zeichen erforderlich.',
                  );
                  return;
                }
                if (p1 != p2) {
                  setDialogState(() => errorText = 'PINs stimmen nicht überein.');
                  return;
                }
                await setPin(p1);
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext, true);
              },
              child: const Text('PIN speichern'),
            ),
          ],
        ),
      ),
    );

    pinController.dispose();
    confirmController.dispose();
    return created == true;
  }
}
