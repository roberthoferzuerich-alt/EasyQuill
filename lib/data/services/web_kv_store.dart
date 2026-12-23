import 'web_kv_store_stub.dart'
    if (dart.library.js_interop) 'web_kv_store_web.dart' as impl;

/// Großvolumiger Key-Value-Speicher für Flutter Web auf Basis von **IndexedDB**
/// (mehrere hundert MB statt 5 MB `localStorage`-Limit).
///
/// Auf nativen Plattformen (Android/Desktop) ein No-Op (`isSupported == false`).
class WebKvStore {
  static bool get isSupported => impl.isSupported;

  static Future<String?> getString(String key) => impl.getString(key);

  static Future<void> setString(String key, String value) =>
      impl.setString(key, value);

  static Future<void> remove(String key) => impl.remove(key);
}
