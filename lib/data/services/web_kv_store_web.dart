import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

const String _dbName = 'easy_quill_db';
const String _storeName = 'kv';
const int _dbVersion = 1;

web.IDBDatabase? _cachedDb;

bool get isSupported => true;

Future<web.IDBDatabase> _openDb() async {
  if (_cachedDb != null) return _cachedDb!;
  final completer = Completer<web.IDBDatabase>();
  final request = web.window.indexedDB.open(_dbName, _dbVersion);

  request.onupgradeneeded = ((web.Event _) {
    final db = request.result as web.IDBDatabase;
    if (!db.objectStoreNames.contains(_storeName)) {
      db.createObjectStore(_storeName);
    }
  }).toJS;

  request.onsuccess = ((web.Event _) {
    final db = request.result as web.IDBDatabase;
    _cachedDb = db;
    if (!completer.isCompleted) completer.complete(db);
  }).toJS;

  request.onerror = ((web.Event _) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('IndexedDB konnte nicht geöffnet werden.'),
      );
    }
  }).toJS;

  return completer.future;
}

Future<String?> getString(String key) async {
  final db = await _openDb();
  final completer = Completer<String?>();
  final tx = db.transaction(_storeName.toJS, 'readonly');
  final store = tx.objectStore(_storeName);
  final request = store.get(key.toJS);

  request.onsuccess = ((web.Event _) {
    final result = request.result;
    if (!completer.isCompleted) {
      if (result == null || result.isUndefinedOrNull) {
        completer.complete(null);
      } else {
        completer.complete((result as JSString).toDart);
      }
    }
  }).toJS;

  request.onerror = ((web.Event _) {
    if (!completer.isCompleted) completer.complete(null);
  }).toJS;

  return completer.future;
}

Future<void> setString(String key, String value) async {
  final db = await _openDb();
  final completer = Completer<void>();
  final tx = db.transaction(_storeName.toJS, 'readwrite');
  final store = tx.objectStore(_storeName);
  store.put(value.toJS, key.toJS);

  tx.oncomplete = ((web.Event _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;

  tx.onerror = ((web.Event _) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('IndexedDB Schreibfehler für Schlüssel "$key".'),
      );
    }
  }).toJS;

  return completer.future;
}

Future<void> remove(String key) async {
  final db = await _openDb();
  final completer = Completer<void>();
  final tx = db.transaction(_storeName.toJS, 'readwrite');
  final store = tx.objectStore(_storeName);
  store.delete(key.toJS);

  tx.oncomplete = ((web.Event _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;

  tx.onerror = ((web.Event _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;

  return completer.future;
}
