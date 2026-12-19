import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';

class ResellerBalance {
  final String currency;
  final double totalAllocated;
  final double totalSettled;

  ResellerBalance({
    required this.currency,
    required this.totalAllocated,
    required this.totalSettled,
  });

  double get remainingDebt => totalAllocated - totalSettled;
}

class ResellersRepository {
  final AppDatabase _db;

  ResellersRepository(this._db);

  Future<int> addReseller({
    required int connectionId,
    required String name,
    String phone = '',
    String notes = '',
  }) async {
    return await _db.into(_db.resellersTable).insert(
          ResellersTableCompanion.insert(
            connectionId: connectionId,
            name: name,
            phone: Value(phone),
            notes: Value(notes),
            createdAt: Value(DateTime.now()),
          ),
        );
  }

  Future<List<ResellersTableData>> getResellers(int connectionId) async {
    return await (_db.select(_db.resellersTable)
          ..where((t) => t.connectionId.equals(connectionId))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  Stream<List<ResellersTableData>> watchResellers(int connectionId) {
    return (_db.select(_db.resellersTable)
          ..where((t) => t.connectionId.equals(connectionId))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<int> allocateVouchers({
    required int resellerId,
    required String batchId,
    required String profile,
    required int quantity,
    required String currency,
    required double unitPrice,
  }) async {
    final total = quantity * unitPrice;
    return await _db.into(_db.resellerAllocationsTable).insert(
          ResellerAllocationsTableCompanion.insert(
            resellerId: resellerId,
            batchId: batchId,
            profile: profile,
            quantity: quantity,
            currency: currency.toUpperCase(),
            unitPrice: unitPrice,
            totalValue: total,
            allocatedAt: Value(DateTime.now()),
          ),
        );
  }

  Future<int> addSettlement({
    required int resellerId,
    required String currency,
    required double amountPaid,
    String notes = '',
  }) async {
    return await _db.into(_db.resellerSettlementsTable).insert(
          ResellerSettlementsTableCompanion.insert(
            resellerId: resellerId,
            currency: currency.toUpperCase(),
            amountPaid: amountPaid,
            notes: notes.isEmpty ? const Value.absent() : Value(notes),
            settledAt: Value(DateTime.now()),
          ),
        );
  }

  Future<List<ResellerBalance>> getResellerBalances(int resellerId) async {
    final allocations = await (_db.select(_db.resellerAllocationsTable)
          ..where((t) => t.resellerId.equals(resellerId)))
        .get();
    final settlements = await (_db.select(_db.resellerSettlementsTable)
          ..where((t) => t.resellerId.equals(resellerId)))
        .get();

    final Map<String, double> allocatedMap = {};
    for (final allocation in allocations) {
      final currency = allocation.currency.toUpperCase();
      allocatedMap[currency] =
          (allocatedMap[currency] ?? 0.0) + allocation.totalValue;
    }

    final Map<String, double> settledMap = {};
    for (final settlement in settlements) {
      final currency = settlement.currency.toUpperCase();
      settledMap[currency] =
          (settledMap[currency] ?? 0.0) + settlement.amountPaid;
    }

    final currencies = {...allocatedMap.keys, ...settledMap.keys};
    return currencies
        .map((currency) => ResellerBalance(
              currency: currency,
              totalAllocated: allocatedMap[currency] ?? 0.0,
              totalSettled: settledMap[currency] ?? 0.0,
            ))
        .toList();
  }

  Stream<List<ResellerAllocationsTableData>> watchAllocations(
      int resellerId) {
    return (_db.select(_db.resellerAllocationsTable)
          ..where((t) => t.resellerId.equals(resellerId))
          ..orderBy([(t) => OrderingTerm.desc(t.allocatedAt)]))
        .watch();
  }

  Stream<List<ResellerSettlementsTableData>> watchSettlements(
      int resellerId) {
    return (_db.select(_db.resellerSettlementsTable)
          ..where((t) => t.resellerId.equals(resellerId))
          ..orderBy([(t) => OrderingTerm.desc(t.settledAt)]))
        .watch();
  }
}

final resellersRepositoryProvider = Provider<ResellersRepository>((ref) {
  final db = ref.watch(databaseProvider);
  return ResellersRepository(db);
});
