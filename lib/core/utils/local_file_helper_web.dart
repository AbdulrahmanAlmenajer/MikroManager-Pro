import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;

class LocalFileHelper {
  static final Map<String, Uint8List> _virtualStore = {};

  static Future<String> writeAppFileBytes({
    required String subDirectory,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final virtualPath = '/web_storage/$subDirectory/$fileName';
    _virtualStore[virtualPath] = Uint8List.fromList(bytes);
    return virtualPath;
  }

  static Future<String> writeAppFileString({
    required String subDirectory,
    required String fileName,
    required String content,
  }) async {
    return writeAppFileBytes(
      subDirectory: subDirectory,
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
    );
  }

  static bool existsSync(String path) => _virtualStore.containsKey(path);

  static int lengthSync(String path) => _virtualStore[path]?.length ?? 0;

  static Uint8List? readBytesSyncOrNull(String path) => _virtualStore[path];

  static Future<Uint8List?> readBytesOrNull(String path) async =>
      _virtualStore[path];

  static Future<void> deleteIfExists(String path) async {
    _virtualStore.remove(path);
  }

  static ImageProvider? imageProviderFromPath(String? path) {
    if (path == null || path.isEmpty) return null;
    final bytes = _virtualStore[path];
    if (bytes == null) return null;
    return MemoryImage(bytes);
  }

  static String basename(String path) {
    final parts = path.split(RegExp(r'[/\\]'));
    return parts.isNotEmpty ? parts.last : p.basename(path);
  }

  static void exitProcess() {
    // Browser tabs cannot terminate OS processes
  }
}
