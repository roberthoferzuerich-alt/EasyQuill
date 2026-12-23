import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'filesystem_tree_service.dart';

bool get isNativeFilesystemSupported => true;

Future<String?> getDefaultRootPath() async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  } catch (_) {
    return null;
  }
}

Future<List<FsTreeNode>> listDirectory(
  String directoryPath, {
  bool onlyMarkdownAndText = false,
}) async {
  try {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) return const [];

    final entities = await dir.list(followLinks: false).toList();
    final dirs = <FsTreeNode>[];
    final files = <FsTreeNode>[];

    for (final entity in entities) {
      final path = entity.path;
      final segments = path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty);
      final name = segments.isEmpty ? path : segments.last;
      // Versteckte Systemordner (.git, .DS_Store etc.) ausblenden
      if (name.startsWith('.')) continue;

      if (entity is Directory) {
        dirs.add(FsTreeNode(name: name, path: path, isDirectory: true));
      } else if (entity is File) {
        final lower = name.toLowerCase();
        if (onlyMarkdownAndText &&
            !lower.endsWith('.md') &&
            !lower.endsWith('.markdown') &&
            !lower.endsWith('.txt')) {
          continue;
        }
        files.add(FsTreeNode(name: name, path: path, isDirectory: false));
      }
    }

    dirs.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    files.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return [...dirs, ...files];
  } catch (_) {
    return const [];
  }
}

Future<String?> readTextFile(String filePath) async {
  try {
    final file = File(filePath);
    if (!await file.exists()) return null;
    return await file.readAsString();
  } catch (_) {
    return null;
  }
}
