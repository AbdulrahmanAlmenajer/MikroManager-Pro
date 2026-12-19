import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LocalFileHelper {
  static Future<String> writeAppFileBytes({
    required String subDirectory,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, subDirectory));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes);
    return file.path;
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

  static bool existsSync(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  static int lengthSync(String path) {
    try {
      final f = File(path);
      return f.existsSync() ? f.lengthSync() : 0;
    } catch (_) {
      return 0;
    }
  }

  static Uint8List? readBytesSyncOrNull(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) {
        return f.readAsBytesSync();
      }
    } catch (_) {}
    return null;
  }

  static Future<Uint8List?> readBytesOrNull(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) {
        return await f.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  static Future<void> deleteIfExists(String path) async {
    final f = File(path);
    if (await f.exists()) {
      try {
        await f.delete();
      } on FileSystemException catch (e) {
        assert(false, 'File delete failed (non-fatal): ${e.message}');
      }
    }
  }

  static ImageProvider? imageProviderFromPath(String? path) {
    if (path == null || path.isEmpty) return null;
    final f = File(path);
    if (!f.existsSync()) return null;
    return FileImage(f);
  }

  static String basename(String path) {
    return p.basename(path);
  }

  static void exitProcess() {
    exit(0);
  }
}
