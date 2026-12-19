import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

QueryExecutor openAppDatabaseConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'mikro_manager.db'));
    return NativeDatabase.createInBackground(file);
  });
}

Future<void> backupDatabaseBeforeUpgrade(int fromVersion) async {
  try {
    final dbFolder = await getApplicationDocumentsDirectory();
    final dbFile = File(p.join(dbFolder.path, 'mikro_manager.db'));
    if (await dbFile.exists()) {
      final backupPath =
          p.join(dbFolder.path, 'mikro_manager.db.v$fromVersion.bak');
      await dbFile.copy(backupPath);
    }
  } on FileSystemException catch (e) {
    assert(false, 'DB backup before migration failed (non-fatal): ${e.message}');
  }
}
