import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'web_kv_store.dart';

/// Verwaltet eingebettete Bilder für Markdown-Notizen unter kurzen, lesbaren
/// Referenzen (`eqimg://bild_...`), damit riesige Base64-Strings den
/// Markdown-Quelltext nicht unlesbar machen.
class MarkdownImageStore {
  static const String schemePrefix = 'eqimg://';
  static const String _prefsKey = 'easy_quill_markdown_images_v1';

  static final Map<String, String> _dataUrls = {};
  static final Map<String, Uint8List> _bytesCache = {};
  static bool _initialized = false;
  static int _counter = 0;

  static final RegExp _inlineDataImageRegex = RegExp(
    r'!\[([^\]]*)\]\((data:image/[a-zA-Z0-9.+-]+;base64,[A-Za-z0-9+/=\s]+)\)',
  );

  static final RegExp _eqImgRefRegex = RegExp(r'eqimg://[A-Za-z0-9_\-]+');

  static Future<void> initialize() async {
    if (_initialized) return;
    String? raw;
    if (WebKvStore.isSupported) {
      try {
        raw = await WebKvStore.getString(_prefsKey);
      } catch (_) {}
    }
    if (raw == null || raw.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_prefsKey);
      if (legacy != null && legacy.isNotEmpty) {
        raw = legacy;
        if (WebKvStore.isSupported) {
          try {
            await WebKvStore.setString(_prefsKey, legacy);
            await prefs.remove(_prefsKey);
          } catch (_) {}
        }
      }
    }
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _dataUrls.clear();
          _bytesCache.clear();
          for (final entry in decoded.entries) {
            if (entry.value is String) {
              _dataUrls[entry.key] = entry.value as String;
            }
          }
        }
      } catch (_) {}
    }
    _initialized = true;
  }

  static Future<void> _persist() async {
    final encoded = jsonEncode(_dataUrls);
    if (WebKvStore.isSupported) {
      await WebKvStore.setString(_prefsKey, encoded);
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, encoded);
    }
  }

  /// Speichert eine `data:image/...`-URL und gibt eine kurze Referenz (`eqimg://bild_...`) zurück.
  static Future<String> saveDataUrl(String dataUrl) async {
    await initialize();
    // Bereits gespeicherte identische Daten wiederverwenden
    for (final entry in _dataUrls.entries) {
      if (entry.value == dataUrl) {
        return entry.key;
      }
    }

    _counter++;
    final ref =
        '${schemePrefix}bild_${DateTime.now().millisecondsSinceEpoch}_$_counter';
    _dataUrls[ref] = dataUrl;
    _bytesCache.remove(ref);
    await _persist();
    return ref;
  }

  /// Gibt die gespeicherte `data:image/...`-URL für eine `eqimg://`-Referenz zurück.
  static String? resolveDataUrl(String ref) {
    if (ref.startsWith(schemePrefix)) {
      return _dataUrls[ref];
    }
    return null;
  }

  /// Liefert dekodierte Bild-Bytes synchron aus dem Cache (ideal für `Markdown` Preview).
  static Uint8List? resolveBytesSync(String source) {
    final dataUrl = source.startsWith(schemePrefix)
        ? _dataUrls[source]
        : (source.startsWith('data:image/') ? source : null);
    if (dataUrl == null || dataUrl.isEmpty) return null;

    final cached = _bytesCache[source];
    if (cached != null) return cached;

    try {
      final cleanBase64 = dataUrl.contains('base64,')
          ? dataUrl.split('base64,').last.replaceAll(RegExp(r'\s+'), '')
          : dataUrl;
      final bytes = base64.decode(cleanBase64);
      _bytesCache[source] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Ersetzt riesige inline `![Alt](data:image/...;base64,...)` im Markdown-Text
  /// durch kurze `![Alt](eqimg://bild_...)`-Referenzen.
  static Future<String> compactInlineDataUrls(String markdown) async {
    if (!markdown.contains('data:image/')) return markdown;
    await initialize();

    final matches = _inlineDataImageRegex.allMatches(markdown).toList();
    if (matches.isEmpty) return markdown;

    final sb = StringBuffer();
    var lastEnd = 0;
    for (final m in matches) {
      sb.write(markdown.substring(lastEnd, m.start));
      final alt = m.group(1) ?? 'Bild';
      final dataUrl = m.group(2)!.replaceAll(RegExp(r'\s+'), '');
      final ref = await saveDataUrl(dataUrl);
      sb.write('![$alt]($ref)');
      lastEnd = m.end;
    }
    sb.write(markdown.substring(lastEnd));
    return sb.toString();
  }

  /// Ersetzt `eqimg://...`-Referenzen wieder durch ihre vollständigen `data:image/...`-URLs
  /// (z. B. für HTML-Export oder Android ↔ WebApp JSON-Transfer).
  static String expandReferences(String markdown) {
    if (!markdown.contains(schemePrefix)) return markdown;
    return markdown.replaceAllMapped(_eqImgRefRegex, (match) {
      final ref = match.group(0)!;
      return _dataUrls[ref] ?? ref;
    });
  }

  /// Nur für Tests: Cache zurücksetzen.
  static void resetForTesting() {
    _dataUrls.clear();
    _bytesCache.clear();
    _initialized = false;
    _counter = 0;
  }
}
