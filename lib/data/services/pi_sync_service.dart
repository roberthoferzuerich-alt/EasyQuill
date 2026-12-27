import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Client für den lokalen Raspberry-Pi `/tmp` Heimnetz-Sync (`server/easyquill_pi_sync.py`).
class PiSyncService {
  static const String urlPrefsKey = 'pi_sync_server_url';
  static const String tokenPrefsKey = 'pi_sync_server_token';
  static const String lastSyncPrefsKey = 'pi_sync_last_sync_at';

  static Future<({String url, String token})> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      url: prefs.getString(urlPrefsKey) ?? '',
      token: prefs.getString(tokenPrefsKey) ?? '',
    );
  }

  static Future<DateTime?> loadLastSyncAt() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(lastSyncPrefsKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static Future<void> saveLastSyncAt(DateTime timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lastSyncPrefsKey, timestamp.toIso8601String());
  }

  static Future<void> saveConfig({
    required String url,
    required String token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(urlPrefsKey, normalizeBaseUrl(url));
    await prefs.setString(tokenPrefsKey, token.trim());
  }

  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static Map<String, String> _headers(String token, {bool jsonBody = false}) {
    final headers = <String, String>{};
    if (jsonBody) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    }
    if (token.trim().isNotEmpty) {
      headers['X-EasyQuill-Token'] = token.trim();
    }
    return headers;
  }

  /// Sendet den JSON-Export an `<baseUrl>/sync` (wird auf dem Pi in `/tmp/easyquill_sync.json` abgelegt).
  static Future<({int count, String savedTo})> uploadJson({
    required String baseUrl,
    required String jsonPayload,
    String token = '',
    http.Client? client,
  }) async {
    final normalized = normalizeBaseUrl(baseUrl);
    if (normalized.isEmpty) {
      throw const FormatException('Bitte zuerst die Raspberry-Pi-URL eingeben.');
    }
    final uri = Uri.parse('$normalized/sync');
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .post(
            uri,
            headers: _headers(token, jsonBody: true),
            body: utf8.encode(jsonPayload),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 401) {
        throw Exception('Zugriff verweigert: PIN/Token stimmt nicht.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Server-Fehler (${response.statusCode}): ${response.body}');
      }

      await saveLastSyncAt(DateTime.now());
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        return (
          count: (decoded['count'] as num?)?.toInt() ?? 0,
          savedTo: decoded['savedTo']?.toString() ?? '/tmp/easyquill_sync.json',
        );
      }
      return (count: 0, savedTo: '/tmp/easyquill_sync.json');
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Lädt den gespeicherten JSON-Export von `<baseUrl>/sync`.
  static Future<String> downloadJson({
    required String baseUrl,
    String token = '',
    http.Client? client,
  }) async {
    final normalized = normalizeBaseUrl(baseUrl);
    if (normalized.isEmpty) {
      throw const FormatException('Bitte zuerst die Raspberry-Pi-URL eingeben.');
    }
    final uri = Uri.parse('$normalized/sync');
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(uri, headers: _headers(token))
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 401) {
        throw Exception('Zugriff verweigert: PIN/Token stimmt nicht.');
      }
      if (response.statusCode == 404) {
        throw Exception(
          'Auf dem Raspberry Pi liegt noch keine Datei in /tmp. Bitte zuerst am anderen Gerät senden.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Server-Fehler (${response.statusCode}): ${response.body}');
      }
      await saveLastSyncAt(DateTime.now());
      return utf8.decode(response.bodyBytes);
    } finally {
      if (client == null) httpClient.close();
    }
  }
}
