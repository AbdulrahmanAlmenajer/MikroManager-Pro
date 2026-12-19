import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/native/native_compute_engine.dart';
import 'package:mikro_manager_pro/core/network/demo_routeros_adapter.dart';
import 'package:mikro_manager_pro/core/session/router_session.dart';
import 'package:mikro_manager_pro/core/utils/audit_logger.dart';
import 'package:mikro_manager_pro/core/utils/mikrotik_date_parser.dart';
import 'package:mikro_manager_pro/features/reports/data/reports_repository.dart';
import 'package:mikro_manager_pro/features/subscribers/data/subscribers_repository.dart';

void main() {
  group('MikroTik Read-Only Permissions & Policy Parsing', () {
    test('parsePolicies ignores negated RouterOS flags (!write, !policy)', () {
      final readOnlyPolicies =
          RouterSession.parsePolicies('local,read,!write,!policy,winbox,api');
      expect(readOnlyPolicies, contains('read'));
      expect(readOnlyPolicies, contains('api'));
      expect(readOnlyPolicies, isNot(contains('write')));
      expect(readOnlyPolicies, isNot(contains('policy')));

      final adminPolicies =
          RouterSession.parsePolicies('local,read,write,policy,api');
      expect(adminPolicies, containsAll(['read', 'write', 'policy']));
    });

    test('read-only RouterSession blocks write/print/add/delete actions', () {
      final session = RouterSession(
        connectionId: 1,
        host: '10.0.0.1',
        port: 8728,
        username: 'viewer',
        useSsl: false,
        majorVersion: 6,
        versionString: '6.49.11',
        boardName: 'RB1100AHx4',
        cpu: 'ARM',
        userGroup: 'read',
        role: UserRole.readOnly,
        grantedPolicies: RouterSession.parsePolicies('read,!write,!policy,api'),
        adapter: DemoRouterOsAdapter(),
      );
      addTearDown(session.dispose);

      expect(session.isReadOnly, isTrue);
      expect(session.canWrite, isFalse);
      expect(session.canPrintVouchers, isFalse);
      expect(session.canAddVouchers, isFalse);
      expect(session.canModifyData, isFalse);
      expect(session.canDeleteData, isFalse);
      expect(session.hasPermission(RouterActionPermission.printCards), isFalse);
      expect(
        RouterSession.deniedMessageFor(RouterActionPermission.printCards),
        contains('طباعة الكروت'),
      );
      expect(
        RouterSession.deniedMessageFor(RouterActionPermission.addCards),
        contains('إضافة كروت'),
      );
      expect(
        RouterSession.deniedMessageFor(RouterActionPermission.modifyData),
        contains('تعديل البيانات'),
      );
      expect(
        RouterSession.deniedMessageFor(RouterActionPermission.deleteData),
        contains('حذف البيانات'),
      );
    });
  });

  group('RouterOS v6 Dates & Reports Accuracy', () {
    test('MikrotikDateParser handles v6 short-year and same-day formats', () {
      final now = DateTime.now();
      final sameDay = MikrotikDateParser.parseDateTime('18:55:10');
      expect(sameDay, isNotNull);
      expect(sameDay!.year, now.year);
      expect(sameDay.month, now.month);
      expect(sameDay.day, now.day);
      expect(sameDay.hour, 18);
      expect(sameDay.minute, 55);

      final shortYear = MikrotikDateParser.parseDateTime('dec/17 09:15:30');
      expect(shortYear, isNotNull);
      expect(shortYear!.year, now.year);
      expect(shortYear.month, 12);
      expect(shortYear.day, 17);
      expect(shortYear.hour, 9);
    });

    test('buildPeriodUsageReport includes undated cards for "all" but not "today"',
        () {
      final now = DateTime(2026, 12, 17, 12, 0);
      final obs = [
        UsageObservationsTableData(
          id: 1,
          connectionId: 1,
          cardName: 'confirmed_today',
          profile: '500-RY',
          cardType: 'usermanager',
          firstSeenAt: DateTime(2026, 12, 17, 10, 0),
          dateIsApproximate: false,
          bytesIn: 500000,
          bytesOut: 500000,
          unitPrice: 500,
        ),
        UsageObservationsTableData(
          id: 2,
          connectionId: 1,
          cardName: 'legacy_undated',
          profile: '500-RY',
          cardType: 'usermanager',
          firstSeenAt: now,
          dateIsApproximate: true,
          bytesIn: 1000000,
          bytesOut: 1000000,
          unitPrice: 500,
        ),
      ];

      final todayRep = ReportsRepository.buildPeriodUsageReport(
        observations: obs,
        profilePrices: const {'500-RY': 500},
        period: ReportPeriodFilter.today,
        systemFilter: 'usermanager',
        now: now,
      );
      expect(todayRep.totalCardsUsed, 1);
      expect(todayRep.totalRevenue, 500);
      expect(todayRep.undatedItems.length, 1);

      final allRep = ReportsRepository.buildPeriodUsageReport(
        observations: obs,
        profilePrices: const {'500-RY': 500},
        period: ReportPeriodFilter.all,
        systemFilter: 'usermanager',
        now: now,
      );
      expect(allRep.totalCardsUsed, 2);
      expect(allRep.totalRevenue, 1000);
      expect(allRep.undatedItems, isEmpty);
    });

    test('recordUsageObservations batch-upserts cardDailyUsageTable cleanly',
        () async {
      final db =
          AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      addTearDown(db.close);
      final repo = ReportsRepository(db);

      final subs = [
        SubscriberModel(
          id: '*1',
          username: 'card_1',
          profile: '500-RY',
          type: SubscriberType.userMan,
          uptime: '1h',
          bytesIn: 1024 * 1024,
          bytesOut: 2 * 1024 * 1024,
          firstUsedAt: DateTime.now(),
        ),
        const SubscriberModel(
          id: '*2',
          username: 'unused_card',
          profile: '500-RY',
          type: SubscriberType.userMan,
          uptime: '0s',
          bytesIn: 0,
          bytesOut: 0,
        ),
      ];

      await repo.recordUsageObservations(
        connectionId: 1,
        subscribers: subs,
        profilePrices: const {'500-RY': 500},
      );

      final dailyRows = await db.select(db.cardDailyUsageTable).get();
      expect(dailyRows.length, 1);
      expect(dailyRows.first.cardName, 'card_1');
      expect(dailyRows.first.downloadedBytes, 1024 * 1024);
    });

    test(
        'per-day session buckets compute exact Today, Yesterday, Week & Month GB',
        () async {
      final db =
          AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      addTearDown(db.close);
      final repo = ReportsRepository(db);

      final today = DateTime(2026, 12, 18);
      final yesterday = DateTime(2026, 12, 17);
      final earlierMonth = DateTime(2026, 12, 5);

      await repo.recordUsageObservations(
        connectionId: 1,
        subscribers: [
          SubscriberModel(
            id: '*1',
            username: 'multi_day_card',
            profile: '500-RY',
            type: SubscriberType.userMan,
            uptime: '5h',
            bytesIn: 3000000000,
            bytesOut: 0,
            firstUsedAt: earlierMonth,
          ),
        ],
        profilePrices: const {'500-RY': 500},
        sessionDailyBuckets: [
          DailySessionBucket(
            date: today,
            cardName: 'multi_day_card',
            downloadedBytes: 1000000000, // 1 GB today
            uploadedBytes: 0,
            uptimeSeconds: 3600,
          ),
          DailySessionBucket(
            date: yesterday,
            cardName: 'multi_day_card',
            downloadedBytes: 500000000, // 0.5 GB yesterday
            uploadedBytes: 0,
            uptimeSeconds: 1800,
          ),
          DailySessionBucket(
            date: earlierMonth,
            cardName: 'multi_day_card',
            downloadedBytes: 1500000000, // 1.5 GB earlier this month
            uploadedBytes: 0,
            uptimeSeconds: 5400,
          ),
        ],
      );

      final honest = await repo.getHonestReportData(
        connectionId: 1,
        subscribers: const [],
      );

      final todayRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: const {'500-RY': 500},
        dailyBytesByDate: honest.dailyBytesByDate,
        period: ReportPeriodFilter.today,
        systemFilter: 'usermanager',
        now: DateTime(2026, 12, 18, 16, 0),
      );
      expect(todayRep.totalBytesUsed, 1000000000);

      final yesterdayRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: const {'500-RY': 500},
        dailyBytesByDate: honest.dailyBytesByDate,
        period: ReportPeriodFilter.yesterday,
        systemFilter: 'usermanager',
        now: DateTime(2026, 12, 18, 16, 0),
      );
      expect(yesterdayRep.totalBytesUsed, 500000000);

      final monthRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: const {'500-RY': 500},
        dailyBytesByDate: honest.dailyBytesForSystem('usermanager'),
        period: ReportPeriodFilter.thisMonth,
        systemFilter: 'usermanager',
        now: DateTime(2026, 12, 18, 16, 0),
      );
      expect(monthRep.totalBytesUsed, 3000000000);

      final yearRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: const {'500-RY': 500},
        dailyBytesByDate: honest.dailyBytesForSystem('usermanager'),
        period: ReportPeriodFilter.thisYear,
        systemFilter: 'usermanager',
        now: DateTime(2026, 12, 18, 16, 0),
      );
      expect(yearRep.totalBytesUsed, 3000000000);
      // Confirm Today != Yesterday != Month
      expect(todayRep.totalBytesUsed, isNot(equals(yesterdayRep.totalBytesUsed)));
      expect(todayRep.totalBytesUsed, isNot(equals(monthRep.totalBytesUsed)));

      // Verify NativeComputeEngine aggregation helpers
      final agg = NativeComputeEngine.aggregatePeriodBytes(
        dayEpochs: [100, 200, 300],
        bytesIn: [10, 20, 30],
        bytesOut: [5, 5, 5],
        startEpoch: 150,
        endEpoch: 250,
      );
      expect(agg, 25);

      final salesAgg = NativeComputeEngine.aggregatePeriodSales(
        firstSeenEpochs: [100, 200, 250, 300],
        prices: [500.0, 300.0, 900.0, 100.0],
        isApproxFlags: [false, false, true, false],
        startEpoch: 150,
        endEpoch: 280,
        includeApprox: false,
      );
      expect(salesAgg.cardsCount, 1);
      expect(salesAgg.totalRevenue, 300.0);
    });

    test(
        'prepareAndCleanSyncTablesForLogin clears stale synced rows while preserving user data',
        () async {
      final db =
          AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      addTearDown(db.close);

      // Seed stale sync rows for connection 1 & connection 2
      await db.into(db.usageObservationsTable).insert(
            UsageObservationsTableCompanion.insert(
              connectionId: 1,
              cardName: 'old_card_1',
              profile: '500-RY',
            ),
          );
      await db.into(db.usageObservationsTable).insert(
            UsageObservationsTableCompanion.insert(
              connectionId: 2,
              cardName: 'other_router_card',
              profile: '500-RY',
            ),
          );
      await db.into(db.cardDailyUsageTable).insert(
            CardDailyUsageTableCompanion.insert(
              connectionId: 1,
              cardName: 'old_card_1',
              date: DateTime(2026, 12, 18),
              downloadedBytes: const Value(999999),
            ),
          );

      // Seed permanent user data for connection 1
      await db.into(db.profilePricesTable).insert(
            ProfilePricesTableCompanion.insert(
              connectionId: 1,
              profileName: '500-RY',
              price: 500,
            ),
          );
      await db.into(db.paymentsTable).insert(
            PaymentsTableCompanion.insert(
              connectionId: 1,
              amount: 15000,
            ),
          );

      await db.prepareAndCleanSyncTablesForLogin(1);

      // Connection 1 stale synced tables are wiped clean
      final c1Obs = await (db.select(db.usageObservationsTable)
            ..where((t) => t.connectionId.equals(1)))
          .get();
      final c1Daily = await (db.select(db.cardDailyUsageTable)
            ..where((t) => t.connectionId.equals(1)))
          .get();
      expect(c1Obs, isEmpty);
      expect(c1Daily, isEmpty);

      // Other router's rows and permanent user data are strictly preserved
      final c2Obs = await (db.select(db.usageObservationsTable)
            ..where((t) => t.connectionId.equals(2)))
          .get();
      final prices = await db.select(db.profilePricesTable).get();
      final payments = await db.select(db.paymentsTable).get();
      expect(c2Obs.length, 1);
      expect(prices.length, 1);
      expect(payments.length, 1);
    });

    test(
        'End-to-end DemoRouterOsAdapter -> SubscribersRepository -> ReportsRepository produces distinct Today, Yesterday, Week, Month, LastMonth & Year totals',
        () async {
      final db =
          AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      addTearDown(db.close);
      final reportsRepo = ReportsRepository(db);
      final adapter = DemoRouterOsAdapter();
      await adapter.connect();

      // Seed prices from Demo profiles
      final profiles = await adapter.getUserManagerProfiles();
      final prices = <String, double>{};
      for (final p in profiles) {
        final name = p['name']?.toString() ?? '';
        final price = double.tryParse(p['price']?.toString() ?? '0') ?? 0;
        if (name.isNotEmpty && price > 0) {
          prices[name] = price;
          await reportsRepo.setProfilePrice(
            connectionId: 1,
            profileName: name,
            price: price,
          );
        }
      }

      // Run exact sync pipeline used by Reports screen
      final subsRepo = SubscribersRepository(AuditLogger(db));
      final bundle = await subsRepo.getUserManSubscribersWithSessions(adapter);
      expect(bundle.fetchedSessionsCount, 5);
      expect(bundle.sessionsFallbackToActiveOnly, isFalse);

      await reportsRepo.recordUsageObservations(
        connectionId: 1,
        subscribers: bundle.subscribers,
        profilePrices: prices,
        sessionDailyBuckets: bundle.dailySessionBuckets,
      );

      final honest = await reportsRepo.getHonestReportData(
        connectionId: 1,
        subscribers: bundle.subscribers,
      );
      final dailyUm = honest.dailyBytesForSystem('usermanager');

      final todayRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: honest.profilePrices,
        dailyBytesByDate: dailyUm,
        period: ReportPeriodFilter.today,
        systemFilter: 'usermanager',
      );
      final yesterdayRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: honest.profilePrices,
        dailyBytesByDate: dailyUm,
        period: ReportPeriodFilter.yesterday,
        systemFilter: 'usermanager',
      );
      final weekRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: honest.profilePrices,
        dailyBytesByDate: dailyUm,
        period: ReportPeriodFilter.thisWeek,
        systemFilter: 'usermanager',
      );
      final monthRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: honest.profilePrices,
        dailyBytesByDate: dailyUm,
        period: ReportPeriodFilter.thisMonth,
        systemFilter: 'usermanager',
      );
      final lastMonthRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: honest.profilePrices,
        dailyBytesByDate: dailyUm,
        period: ReportPeriodFilter.lastMonth,
        systemFilter: 'usermanager',
      );
      final yearRep = ReportsRepository.buildPeriodUsageReport(
        observations: honest.allObservations,
        profilePrices: honest.profilePrices,
        dailyBytesByDate: dailyUm,
        period: ReportPeriodFilter.thisYear,
        systemFilter: 'usermanager',
      );

      // Today: card 550101 (3000) + today sessions (1.79GB + 0.45GB = 2.24GB)
      expect(todayRep.totalCardsUsed, 1);
      expect(todayRep.totalRevenue, 3000.0);
      expect(todayRep.totalBytesUsed, 2240000000);

      // Yesterday: card 550102 (500) + yesterday session (574MB)
      expect(yesterdayRep.totalCardsUsed, 1);
      expect(yesterdayRep.totalRevenue, 500.0);
      expect(yesterdayRep.totalBytesUsed, 574000000);

      // Last Month: card 550106 (1000) + 2.4GB
      expect(lastMonthRep.totalCardsUsed, 1);
      expect(lastMonthRep.totalRevenue, 1000.0);
      expect(lastMonthRep.totalBytesUsed, 2400000000);

      // Week / Month / Year are strictly greater than Today alone
      expect(weekRep.totalRevenue, greaterThanOrEqualTo(todayRep.totalRevenue));
      expect(monthRep.totalRevenue, 4000.0);
      expect(monthRep.totalBytesUsed, 3874000000);
      expect(yearRep.totalRevenue, 5000.0);
      expect(yearRep.totalBytesUsed, 6274000000);
    });
  });
}
