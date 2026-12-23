import 'filesystem_tree_service_stub.dart'
    if (dart.library.io) 'filesystem_tree_service_io.dart'
    if (dart.library.html) 'filesystem_tree_service_web.dart' as impl;

/// Ein Eintrag (Ordner oder Datei) im Dateisystem-Baum.
class FsTreeNode {
  final String name;
  final String path;
  final bool isDirectory;
  final List<FsTreeNode> children;
  final String? cachedContent;

  const FsTreeNode({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.children = const [],
    this.cachedContent,
  });
}

abstract class FilesystemTreeService {
  /// Ob direkter Zugriff auf das lokale Betriebssystem-Dateisystem möglich ist.
  static bool get isNativeFilesystemSupported =>
      impl.isNativeFilesystemSupported;

  /// Liefert den Standard-Wurzelpfad (z. B. Dokumente-Ordner auf Desktop/Android).
  static Future<String?> getDefaultRootPath() => impl.getDefaultRootPath();

  /// Listet direkte Kinder (Ordner zuerst, dann Dateien) eines Verzeichnisses auf.
  static Future<List<FsTreeNode>> listDirectory(
    String directoryPath, {
    bool onlyMarkdownAndText = false,
  }) =>
      impl.listDirectory(
        directoryPath,
        onlyMarkdownAndText: onlyMarkdownAndText,
      );

  /// Liest den Textinhalt einer Datei.
  static Future<String?> readTextFile(String filePath) =>
      impl.readTextFile(filePath);
}
