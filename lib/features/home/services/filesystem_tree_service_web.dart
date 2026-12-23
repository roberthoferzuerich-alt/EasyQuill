import 'filesystem_tree_service.dart';

bool get isNativeFilesystemSupported => false;

Future<String?> getDefaultRootPath() async => null;

Future<List<FsTreeNode>> listDirectory(
  String directoryPath, {
  bool onlyMarkdownAndText = false,
}) async =>
    const [];

Future<String?> readTextFile(String filePath) async => null;
