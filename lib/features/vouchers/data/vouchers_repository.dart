import 'dart:convert';
import 'package:drift/drift.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/routeros_adapter.dart';
import '../../../core/utils/audit_logger.dart';
import '../../../core/utils/pdf_generator_helper.dart';

enum CpuSafetyMode {
  ultraLowCpu, // حماية المعالج القصوى (تأثير 0-1% على CPU الراوتر)
  balanced, // متوازن (سريع وآمن مع تبريد تلقائي عند ارتفاع المعالج)
}

class VouchersRepository {
  final AppDatabase _db;
  final AuditLogger _auditLogger;

  VouchersRepository(this._db, this._auditLogger);

  Stream<List<VoucherBatchesTableData>> watchBatches({String? systemType}) {
    final query = _db.select(_db.voucherBatchesTable);
    if (systemType != null && systemType.isNotEmpty) {
      query.where((t) => t.systemType.equals(systemType));
    }
    query.orderBy([
      (t) => OrderingTerm(expression: t.generatedAt, mode: OrderingMode.desc)
    ]);
    return query.watch();
  }

  Future<List<VoucherBatchesTableData>> getBatches({String? systemType}) async {
    final query = _db.select(_db.voucherBatchesTable);
    if (systemType != null && systemType.isNotEmpty) {
      query.where((t) => t.systemType.equals(systemType));
    }
    query.orderBy([
      (t) => OrderingTerm(expression: t.generatedAt, mode: OrderingMode.desc)
    ]);
    return await query.get();
  }

  Future<int?> getLastSerialEnd(int routerId) async {
    final query = _db.select(_db.voucherBatchesTable)
      ..where((t) => t.routerId.equals(routerId))
      ..where((t) => t.serialEnd.isNotNull())
      ..orderBy([
        (t) => OrderingTerm(expression: t.serialEnd, mode: OrderingMode.desc)
      ])
      ..limit(1);
    final batch = await query.getSingleOrNull();
    return batch?.serialEnd;
  }

  Future<int> saveBatch({
    required int routerId,
    required String profileName,
    required int quantity,
    required String prefix,
    required int codeLength,
    required List<VoucherCardData> vouchers,
    required double unitPrice,
    String systemType = 'hotspot',
    String? serialPrefix,
    int? serialStart,
    int? serialPadding,
    int? serialEnd,
    String? notes,
  }) async {
    final vouchersJson = jsonEncode(vouchers.map((v) => v.toJson()).toList());
    final totalAmount = unitPrice * quantity;

    final id = await _db.into(_db.voucherBatchesTable).insert(
          VoucherBatchesTableCompanion.insert(
            routerId: routerId,
            profileName: profileName,
            quantity: quantity,
            prefix: Value(prefix),
            codeLength: Value(codeLength),
            vouchersJson: vouchersJson,
            unitPrice: Value(unitPrice),
            totalAmount: Value(totalAmount),
            systemType: Value(systemType),
            serialPrefix: Value(serialPrefix),
            serialStart: Value(serialStart),
            serialPadding: Value(serialPadding),
            serialEnd: Value(serialEnd),
            notes: Value(notes),
            generatedAt: Value(DateTime.now()),
          ),
        );

    await _auditLogger.log(
      action: 'generate',
      entityType: 'voucher_batch',
      entityId: id.toString(),
      description:
          'توليد دفعة كروت جديدة (#$id - $systemType): $quantity كرت لبروفايل $profileName بإجمالي $totalAmount',
    );

    return id;
  }

  Future<bool> deleteBatch(int id) async {
    final deleted = await (_db.delete(_db.voucherBatchesTable)
          ..where((tbl) => tbl.id.equals(id)))
        .go();
    if (deleted > 0) {
      await _auditLogger.log(
        action: 'delete',
        entityType: 'voucher_batch',
        entityId: id.toString(),
        description: 'حذف دفعة الكروت (#$id)',
      );
    }
    return deleted > 0;
  }

  /// Upload batch to router (supports 5000+ cards) with Adaptive CPU-Load Governor
  /// to keep MikroTik router CPU near 0–1% impact and prevent active-user drops.
  Future<int> uploadToRouter({
    required RouterOsAdapter adapter,
    required List<VoucherCardData> vouchers,
    required bool isUserManager,
    String batchTag = 'MikroManager-Batch',
    CpuSafetyMode cpuMode = CpuSafetyMode.ultraLowCpu,
    bool enableCpuGovernor = true,
    void Function(int current, int total)? onProgress,
    void Function(int? cpuLoadPercent)? onCpuSample,
    bool Function()? isCancelled,
  }) async {
    int successCount = 0;
    const chunkSize = 40;

    // Resolve v6 UM customer ONCE before uploading 5000 cards (zero per-card overhead)
    String umCustomer = 'admin';
    if (isUserManager && !adapter.isV7) {
      try {
        final customers = await adapter.getUserManagerCustomers();
        if (customers.isNotEmpty) {
          umCustomer = customers.contains('admin') ? 'admin' : customers.first;
        }
      } catch (_) {}
    }

    int cardPauseMs = !enableCpuGovernor
        ? 0
        : (cpuMode == CpuSafetyMode.ultraLowCpu ? 12 : 3);
    int chunkPauseMs = !enableCpuGovernor
        ? 0
        : (cpuMode == CpuSafetyMode.ultraLowCpu ? 140 : 40);

    for (int i = 0; i < vouchers.length; i += chunkSize) {
      if (isCancelled != null && isCancelled()) break;
      final end =
          (i + chunkSize > vouchers.length) ? vouchers.length : i + chunkSize;
      final chunk = vouchers.sublist(i, end);

      for (final voucher in chunk) {
        if (isCancelled != null && isCancelled()) break;
        final serialTag = (voucher.serialNumber != null &&
                voucher.serialNumber!.isNotEmpty)
            ? '|SN:${voucher.serialNumber}'
            : '';
        final comment = '$batchTag$serialTag';

        bool ok = false;
        int attempts = 0;
        while (attempts < 2) {
          attempts++;
          try {
            if (isUserManager) {
              ok = await adapter.addUserManagerUser(
                username: voucher.username,
                password: voucher.password,
                profile: voucher.profile,
                customer: umCustomer,
                comment: comment,
              );
            } else {
              ok = await adapter.addHotspotUser(
                name: voucher.username,
                password: voucher.password,
                profile: voucher.profile,
                comment: comment,
              );
            }
            break;
          } catch (e) {
            final msg = e.toString().toLowerCase();
            if (msg.contains('already exists') || msg.contains('such name')) {
              ok = true;
              break;
            }
            if (attempts >= 2) rethrow;
            await Future.delayed(const Duration(milliseconds: 250));
          }
        }
        if (ok) successCount++;

        if (cardPauseMs > 0) {
          await Future.delayed(Duration(milliseconds: cardPauseMs));
        }
      }

      onProgress?.call(successCount, vouchers.length);

      // Adaptive CPU Feedback Governor: inspect MikroTik CPU every chunk
      if (enableCpuGovernor && i + chunkSize < vouchers.length) {
        try {
          final res = await adapter.executeSentence(
            withProplist(['/system/resource/print'], 'cpu-load'),
            commandTimeout: const Duration(seconds: 4),
          );
          if (res.isSuccess && res.data.isNotEmpty) {
            final cpu =
                int.tryParse(res.data.first['cpu-load']?.toString() ?? '0') ??
                    0;
            onCpuSample?.call(cpu);

            if (cpu >= 45) {
              // Router busy -> back off smoothly so CPU returns to idle
              cardPauseMs = 45;
              await Future.delayed(const Duration(milliseconds: 800));
            } else if (cpu >= 25) {
              cardPauseMs = cpuMode == CpuSafetyMode.ultraLowCpu ? 25 : 10;
              await Future.delayed(const Duration(milliseconds: 300));
            } else {
              cardPauseMs = cpuMode == CpuSafetyMode.ultraLowCpu ? 12 : 3;
            }
          }
        } catch (_) {}

        if (chunkPauseMs > 0) {
          await Future.delayed(Duration(milliseconds: chunkPauseMs));
        }
      }
    }

    return successCount;
  }

  /// Lightweight collision check querying ONLY the username field (`=.proplist=username`).
  Future<List<String>> checkUsernameCollisions({
    required RouterOsAdapter adapter,
    required List<String> usernames,
    required bool isUserManager,
  }) async {
    final collisions = <String>[];
    final candidateSet = usernames.toSet();
    try {
      Set<String> existingNames = {};
      if (isUserManager) {
        final path = adapter.isV7
            ? '/user-manager/user/print'
            : '/tool/user-manager/user/print';
        final field = adapter.isV7 ? 'name' : 'username';
        final lightRes = await adapter.executeSentence(
          withProplist([path], field),
          commandTimeout: const Duration(seconds: 30),
        );
        if (lightRes.isSuccess && lightRes.data.isNotEmpty) {
          existingNames = lightRes.data
              .map((u) => (u[field] ?? u['name'] ?? u['username'] ?? '').toString())
              .where((s) => s.isNotEmpty)
              .toSet();
        } else {
          final existing = await adapter.getUserManagerUsers();
          existingNames = existing
              .map((u) => (u['name'] ?? u['username'] ?? '').toString())
              .where((s) => s.isNotEmpty)
              .toSet();
        }
      } else {
        final lightRes = await adapter.executeSentence(
          withProplist(['/ip/hotspot/user/print'], 'name'),
          commandTimeout: const Duration(seconds: 25),
        );
        if (lightRes.isSuccess && lightRes.data.isNotEmpty) {
          existingNames = lightRes.data
              .map((u) => (u['name'] ?? '').toString())
              .where((s) => s.isNotEmpty)
              .toSet();
        } else {
          final existing = await adapter.getHotspotUsers();
          existingNames = existing
              .map((u) => (u['name'] ?? '').toString())
              .where((s) => s.isNotEmpty)
              .toSet();
        }
      }

      for (final u in candidateSet) {
        if (existingNames.contains(u)) collisions.add(u);
      }
    } catch (_) {
      // Allow proceed cleanly if router query fails or unsupported
    }
    return collisions;
  }
}
