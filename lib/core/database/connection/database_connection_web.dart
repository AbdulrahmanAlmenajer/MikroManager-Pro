import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/wasm.dart';

QueryExecutor openAppDatabaseConnection() {
  return LazyDatabase(() async {
    final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
    try {
      final fs = await IndexedDbFileSystem.open(dbName: 'mikro_manager_pro_db');
      sqlite3.registerVirtualFileSystem(fs, makeDefault: true);
      return WasmDatabase(
        sqlite3: sqlite3,
        path: '/mikro_manager.db',
        fileSystem: fs,
      );
    } catch (_) {
      sqlite3.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
      return WasmDatabase.inMemory(sqlite3);
    }
  });
}

Future<void> backupDatabaseBeforeUpgrade(int fromVersion) async {
  // Web IndexedDB / in-memory storage does not use local File backup
}
