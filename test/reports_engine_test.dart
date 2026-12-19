import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/utils/mikrotik_date_parser.dart';
import 'package:mikro_manager_pro/features/reports/data/reports_repository.dart';
import 'package:mikro_manager_pro/features/subscribers/data/subscribers_repository.dart';

void main() {
  group('Honest Reports Engine Tests (Phase U5)', () {
    late AppDatabase db;
    late ReportsRepository repo;

    setUp(() {
      db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      repo = ReportsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('Profile prices can be set, retrieved, and updated', () async {
      await repo.setProfilePrice(
        connectionId: 1,
        profileName: '1Hour',
        price: 100.0,
      );
      await repo.setProfilePrice(
        connectionId: 1,
        profileName: '1Day',
        price: 500.0,
      );

      var prices = await repo.getProfilePrices(1);
      expect(prices['1Hour'], 100.0);
      expect(prices['1Day'], 500.0);

      // Update existing
      await repo.setProfilePrice(
        connectionId: 1,
        profileName: '1Hour',
        price: 120.0,
      );
      prices = await repo.getProfilePrices(1);
      expect(prices['1Hour'], 120.0);
    });

    test('recordUsageObservations detects first usage and prevents duplicates',
        () async {
      final subscribers = [
        const SubscriberModel(
          id: '*1',
          username: 'user_unused',
          profile: '1Hour',
          type: SubscriberType.hotspot,
          uptime: '0s',
          bytesIn: 0,
          bytesOut: 0,
        ),
        const SubscriberModel(
          id: '*2',
          username: 'user_active',
          profile: '1Hour',
          type: SubscriberType.hotspot,
          uptime: '15m20s',
          bytesIn: 1048576,
          bytesOut: 524288,
        ),
        const SubscriberModel(
          id: '*3',
          username: 'user_traffic_only',
          profile: '1Day',
          type: SubscriberType.hotspot,
          bytesIn: 2048,
          bytesOut: 1024,
        ),
      ];

      // First run: should observe 2 used cards
      final count1 = await repo.recordUsageObservations(
        connectionId: 1,
        subscribers: subscribers,
      );
      expect(count1, 2);

      final obs = await repo.getUsageObservations(1);
      expect(obs.length, 2);
      expect(obs.map((o) => o.cardName).toSet(),
          containsAll(['user_active', 'user_traffic_only']));

      // Second run: no new usage, should insert 0 duplicates
      final count2 = await repo.recordUsageObservations(
        connectionId: 1,
        subscribers: subscribers,
      );
      expect(count2, 0);
    });

    test(
        'getHonestReportData accurately aggregates stock, unpriced profiles and estimated sales',
        () async {
      await repo.setProfilePrice(
        connectionId: 1,
        profileName: '1Hour',
        price: 100.0,
      );
      // 'UnpricedPlan' has no price set

      final subscribers = [
        // Unused
        const SubscriberModel(
          id: '*1',
          username: 'card_fresh',
          profile: '1Hour',
          type: SubscriberType.hotspot,
        ),
        // Active
        const SubscriberModel(
          id: '*2',
          username: 'card_online',
          profile: '1Hour',
          type: SubscriberType.hotspot,
          uptime: '5m',
        ),
        // Expired
        const SubscriberModel(
          id: '*3',
          username: 'card_done',
          profile: '1Hour',
          type: SubscriberType.hotspot,
          limitBytesTotal: 1000,
          bytesIn: 600,
          bytesOut: 500,
        ),
        // Unpriced
        const SubscriberModel(
          id: '*4',
          username: 'card_special',
          profile: 'UnpricedPlan',
          type: SubscriberType.hotspot,
        ),
      ];

      await repo.recordUsageObservations(
        connectionId: 1,
        subscribers: subscribers,
      );

      // Add a manual payment
      await repo.addPayment(
        connectionId: 1,
        amount: 300.0,
        note: 'دفعة من نقطة بيع المحطة',
      );

      final report = await repo.getHonestReportData(
        connectionId: 1,
        subscribers: subscribers,
      );

      // Stock checks
      expect(report.stock.totalCards, 4);
      expect(report.stock.unusedCards,
          2); // card_fresh (1Hour) and card_special (UnpricedPlan)
      expect(report.stock.unusedValue,
          100.0); // 100 from 1Hour + 0 from UnpricedPlan
      expect(report.stock.activeCards, 1); // card_online
      expect(report.stock.activeValue, 100.0);
      expect(report.stock.expiredCards, 1); // card_done
      expect(report.stock.unpricedProfiles, contains('UnpricedPlan'));

      // Payments checks
      expect(report.payments.totalPayments, 300.0);
      expect(report.payments.payments.length, 1);
    });

    test(
        'cleanOldObservations removes observations older than retention period',
        () async {
      // Insert old observation manually
      await db.into(db.usageObservationsTable).insert(
            UsageObservationsTableCompanion.insert(
              connectionId: 1,
              cardName: 'old_card_1',
              profile: '1Hour',
              firstSeenAt:
                  Value(DateTime.now().subtract(const Duration(days: 45))),
            ),
          );

      // Insert recent observation
      await db.into(db.usageObservationsTable).insert(
            UsageObservationsTableCompanion.insert(
              connectionId: 1,
              cardName: 'recent_card_2',
              profile: '1Hour',
              firstSeenAt:
                  Value(DateTime.now().subtract(const Duration(days: 5))),
            ),
          );

      final deletedCount = await repo.cleanOldObservations(1, keepDays: 30);
      expect(deletedCount, 1);

      final remaining = await repo.getUsageObservations(1);
      expect(remaining.length, 1);
      expect(remaining.first.cardName, 'recent_card_2');
    });

    test('month reports cover the previous calendar month', () {
      final bounds = ReportsRepository.resolvePeriodBounds(
        ReportPeriodFilter.lastMonth,
        now: DateTime(2026, 12, 1, 12),
      );

      expect(bounds.start, DateTime(2026, 11, 1));
      expect(bounds.end, DateTime(2026, 11, 30, 23, 59, 59, 999));
    });

    test('week report starts on Sunday for the Saudi calendar', () {
      final bounds = ReportsRepository.resolvePeriodBounds(
        ReportPeriodFilter.thisWeek,
        now: DateTime(2026, 12, 1, 12),
      );

      expect(bounds.start, DateTime(2026, 11, 29));
      expect(bounds.end, DateTime(2026, 12, 1, 23, 59, 59, 999));
    });

    test('approximate first-observation dates are excluded from period totals',
        () async {
      await db.batch((batch) {
        batch.insertAll(db.usageObservationsTable, [
          UsageObservationsTableCompanion.insert(
            connectionId: 1,
            cardName: 'known_date',
            profile: '100-RY',
            firstSeenAt: Value(DateTime(2026, 12, 1, 9)),
            unitPrice: const Value(100),
          ),
          UsageObservationsTableCompanion.insert(
            connectionId: 1,
            cardName: 'unknown_date',
            profile: '100-RY',
            firstSeenAt: Value(DateTime(2026, 12, 1, 9)),
            dateIsApproximate: const Value(true),
            unitPrice: const Value(100),
          ),
        ]);
      });

      final observations = await repo.getUsageObservations(1);
      final report = ReportsRepository.buildPeriodUsageReport(
        observations: observations,
        profilePrices: const {'100-RY': 100},
        period: ReportPeriodFilter.today,
        systemFilter: 'all',
        now: DateTime(2026, 12, 1, 12),
      );

      expect(report.totalCardsUsed, 1);
      expect(report.totalRevenue, 100);
      expect(
          report.undatedItems.map((item) => item.cardName), ['unknown_date']);
    });

    test('MikrotikDateParser parses RouterOS v6, v7, and formats data size',
        () {
      // v6 format: mmm/dd/yyyy HH:mm:ss
      final v6Date = MikrotikDateParser.parseDateTime('nov/30/2026 14:30:15');
      expect(v6Date != null, isTrue);
      expect(v6Date!.year, 2026);
      expect(v6Date.month, 11);
      expect(v6Date.day, 30);
      expect(v6Date.hour, 14);

      // v7 format: yyyy-MM-dd HH:mm:ss
      final v7Date = MikrotikDateParser.parseDateTime('2026-11-30 08:15:00');
      expect(v7Date != null, isTrue);
      expect(v7Date!.year, 2026);
      expect(v7Date.month, 11);
      expect(v7Date.day, 30);
      expect(v7Date.hour, 8);

      // Uptime parser
      expect(MikrotikDateParser.parseUptimeSeconds('1h30m10s'), 5410);
      expect(MikrotikDateParser.parseUptimeSeconds('2d4h'), 187200);

      // Format data size
      expect(MikrotikDateParser.formatDataSize(1073741824), '1.00 GB');
      expect(MikrotikDateParser.formatDataSize(5242880), '5.0 MB');
      expect(MikrotikDateParser.formatGigabytes(3221225472), '3.00 GB');
    });

    test('Counter delta handles normal counters and RouterOS counter reset',
        () {
      expect(
        MikrotikDateParser.calculateCounterDelta(1500, 1000),
        500,
      );
      expect(
        MikrotikDateParser.calculateCounterDelta(200, 1000),
        200,
      );
      expect(
        MikrotikDateParser.calculateCounterDelta(-1, 1000),
        0,
      );
    });

    test(
        'buildPeriodUsageReport computes accurate sales and GB per AP and period',
        () {
      final now = DateTime.now();
      final observations = [
        UsageObservationsTableData(
          id: 1,
          connectionId: 1,
          cardName: 'user_north_1',
          profile: '1Hour',
          unitPrice: 150.0,
          bytesIn: 1073741824, // 1 GB
          bytesOut: 536870912, // 0.5 GB
          firstSeenAt: now,
          apId: 10,
          apName: 'AP-North',
          cardType: 'usermanager',
          dateIsApproximate: false,
        ),
        UsageObservationsTableData(
          id: 2,
          connectionId: 1,
          cardName: 'user_south_2',
          profile: '1Day',
          unitPrice: 500.0,
          bytesIn: 2147483648, // 2 GB
          bytesOut: 1073741824, // 1 GB
          firstSeenAt: now,
          apId: 20,
          apName: 'AP-South',
          cardType: 'usermanager',
          dateIsApproximate: false,
        ),
        UsageObservationsTableData(
          id: 3,
          connectionId: 1,
          cardName: 'user_north_3',
          profile: '1Hour',
          unitPrice: 150.0,
          bytesIn: 1073741824, // 1 GB
          bytesOut: 0,
          firstSeenAt: now.subtract(const Duration(days: 40)), // Old date
          apId: 10,
          apName: 'AP-North',
          cardType: 'usermanager',
          dateIsApproximate: false,
        ),
      ];

      final todayReport = ReportsRepository.buildPeriodUsageReport(
        observations: observations,
        profilePrices: {'1Hour': 150.0, '1Day': 500.0},
        period: ReportPeriodFilter.today,
        systemFilter: 'all',
      );

      expect(todayReport.items.length, 2);
      expect(todayReport.totalRevenue, 650.0);
      expect(todayReport.totalBytesUsed, 4831838208); // 4.5 GB
      expect(todayReport.byAccessPoint.length, 2);

      final northAp =
          todayReport.byAccessPoint.firstWhere((a) => a.apName == 'AP-North');
      expect(northAp.cardsCount, 1);
      expect(northAp.totalSales, 150.0);
      expect(northAp.totalBytes, 1610612736); // 1.5 GB
    });
  });
}
