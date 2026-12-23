import 'dart:typed_data';
import 'web_file_download_stub.dart'
    if (dart.library.js_interop) 'web_file_download_web.dart' as impl;

/// Löst im Browser einen direkten Datei-Download aus (umgeht `FilePicker.saveFile`,
/// das unter Flutter Web `UnimplementedError` wirft).
class WebFileDownload {
  static Future<bool> downloadBytes({
    required Uint8List bytes,
    required String fileName,
    String mimeType = 'application/json;charset=utf-8',
  }) =>
      impl.downloadBytes(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      );
}
