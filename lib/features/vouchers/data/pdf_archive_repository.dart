import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/utils/local_file_helper.dart';

class PdfArchiveRepository {
  final AppDatabase _db;

  PdfArchiveRepository(this._db);

  /// Saves generated PDF bytes to local disk and records in Drift pdf_archive table
  Future<int> saveToArchive({
    required int connectionId,
    required String batchId,
    required Uint8List pdfBytes,
    int? templateId,
  }) async {
    final sanitizedBatch = batchId.replaceAll(RegExp(r'[^\w\-]'), '_');
    final fileName =
        'batch_${sanitizedBatch}_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final filePath = await LocalFileHelper.writeAppFileBytes(
      subDirectory: 'pdf_archive',
      fileName: fileName,
      bytes: pdfBytes,
    );

    return await _db.into(_db.pdfArchiveTable).insert(
          PdfArchiveTableCompanion.insert(
            connectionId: connectionId,
            batchId: batchId,
            filePath: filePath,
            templateId: Value(templateId),
            createdAt: Value(DateTime.now()),
          ),
        );
  }

  /// Watch or get archived PDFs for connection
  Stream<List<PdfArchiveTableData>> watchArchivedPdfs(int connectionId) {
    return (_db.select(_db.pdfArchiveTable)
          ..where((t) => t.connectionId.equals(connectionId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<List<PdfArchiveTableData>> getArchivedPdfs(int connectionId) async {
    return await (_db.select(_db.pdfArchiveTable)
          ..where((t) => t.connectionId.equals(connectionId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Delete archived PDF file and record
  Future<bool> deleteArchive(int id) async {
    final record = await (_db.select(_db.pdfArchiveTable)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (record != null) {
      await LocalFileHelper.deleteIfExists(record.filePath);
      await (_db.delete(_db.pdfArchiveTable)..where((t) => t.id.equals(id)))
          .go();
      return true;
    }
    return false;
  }
}

final pdfArchiveRepositoryProvider = Provider<PdfArchiveRepository>((ref) {
  final db = ref.watch(databaseProvider);
  return PdfArchiveRepository(db);
});
