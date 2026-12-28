import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/database/database_provider.dart';
import 'package:mikro_manager_pro/core/utils/mikrotik_date_parser.dart';
import 'package:mikro_manager_pro/core/widgets/operation_progress_overlay.dart';
import 'package:mikro_manager_pro/features/hotspot/presentation/active_users_screen.dart';
import 'package:mikro_manager_pro/features/reports/data/reports_repository.dart';
import 'package:mikro_manager_pro/features/reports/domain/reports_notifier.dart';
import 'package:mikro_manager_pro/features/reports/presentation/reports_screen.dart';
import 'package:mikro_manager_pro/features/subscribers/data/subscribers_repository.dart';

void main() {
  group('Reports Math, VLAN Stats, Remaining Time & Progress Overlay', () {
    test('MikrotikDateParser.computeRemainingTime calculates accurately', () {
      expect(
        MikrotikDateParser.computeRemainingTime(sessionTimeLeft: '3h20m'),
        '03:20:00',
      );
      expect(
        MikrotikDateParser.computeRemainingTime(
          limitUptime: '13h',
          uptimeUsed: '2h30m',
        ),
        '10:30:00',
      );
      expect(
        MikrotikDateParser.computeRemainingTime(
          limitUptime: '1h',
          uptimeUsed: '2h',
        ),
        '00:00:00',
      );
      expect(
        MikrotikDateParser.computeRemainingTime(),
        'غير محدد',
      );
    });

    test('ReportsRepository.buildViewDataset computes exact counts, revenue, bytes & top VLAN',
        () {
      final now = DateTime(2026, 12, 28, 12, 0);
      final subscribers = [
        SubscriberModel(
          id: '*1',
          username: '77110011',
          profile: '200',
          type: SubscriberType.userMan,
          isActive: true,
          ipAddress: '10.0.10.21',
          macAddress: 'AA:BB:CC:00:00:01',
          uptime: '1h30m',
          limitUptime: '13h',
          bytesIn: 300 * 1024 * 1024,
          bytesOut: 100 * 1024 * 1024,
          comment: 'SN-0001',
          firstUsedAt: now.subtract(const Duration(hours: 2)),
          apName: 'vlan10-north',
        ),
        SubscriberModel(
          id: '*2',
          username: '77110022',
          profile: '500',
          type: SubscriberType.userMan,
          isActive: true,
          ipAddress: '10.0.10.22',
          macAddress: 'AA:BB:CC:00:00:02',
          uptime: '45m',
          limitUptime: '1d',
          bytesIn: 500 * 1024 * 1024,
          bytesOut: 200 * 1024 * 1024,
          comment: 'SN-0002',
          firstUsedAt: now.subtract(const Duration(hours: 1)),
          apName: 'vlan10-north',
        ),
        SubscriberModel(
          id: '*3',
          username: '77110033',
          profile: '200',
          type: SubscriberType.userMan,
          isDisabled: true,
          isActive: false,
          ipAddress: '10.0.20.5',
          macAddress: 'AA:BB:CC:00:00:03',
          uptime: '13h',
          limitUptime: '13h',
          bytesIn: 1024 * 1024 * 1024,
          bytesOut: 0,
          comment: 'SN-0003',
          firstUsedAt: now.subtract(const Duration(days: 1)),
          apName: 'vlan20-market',
        ),
      ];

      final honest = HonestReportData(
        stock: const HonestStockSummary(
          totalCards: 3,
          unusedCards: 0,
          activeCards: 2,
          expiredCards: 1,
          unusedValue: 0,
          activeValue: 700,
          unpricedProfiles: [],
        ),
        sales: const HonestEstimatedSales(
          today: HonestSalesPeriod(cardsCount: 2, totalEstimatedAmount: 700),
          last7Days: HonestSalesPeriod(cardsCount: 3, totalEstimatedAmount: 900),
          last30Days: HonestSalesPeriod(cardsCount: 3, totalEstimatedAmount: 900),
          allTime: HonestSalesPeriod(cardsCount: 3, totalEstimatedAmount: 900),
          recentObservations: [],
        ),
        payments: const HonestPaymentsSummary(
          totalPayments: 500,
          estimatedSales: 900,
          balance: -400,
          payments: [],
        ),
        comparison: const HonestComparisonSummary(
          hotspotTotalCards: 0,
          hotspotActiveCards: 0,
          hotspotRevenue: 0,
          hotspotAveragePrice: 0,
          userManTotalCards: 3,
          userManActiveCards: 2,
          userManRevenue: 900,
          userManAveragePrice: 300,
          leadingSystem: 'User Manager',
          topHotspotProfiles: {},
          topUserManProfiles: {'200': 2, '500': 1},
        ),
        allSubscribers: subscribers,
        serialByCard: const {
          '77110011': 'SN-0001',
          '77110022': 'SN-0002',
          '77110033': 'SN-0003',
        },
        activeUsernames: const {'77110011', '77110022'},
        profilePrices: const {'200': 200, '500': 500},
        legacySummary: SalesSummary(
          totalVouchers: 3,
          totalRevenue: 900,
          totalCost: 0,
          netProfit: 900,
          vouchersByProfile: const {'200': 2, '500': 1},
          revenueByDate: const {},
        ),
      );

      const emptyPeriod = PeriodUsageReport(
        totalCardsUsed: 0,
        totalRevenue: 0,
        totalBytesUsed: 0,
        byAccessPoint: [],
        items: [],
      );

      // 1. All router cards
      final allView = ReportsRepository.buildViewDataset(
        honest: honest,
        periodReport: emptyPeriod,
        viewMode: ReportViewMode.allRouterCards,
      );
      expect(allView.rows.length, 3);
      expect(allView.totalRevenue, 900.0);
      expect(allView.byDevice.length, 2);
      expect(allView.topDevice?.apName, 'vlan10-north');
      expect(allView.topDevice?.cardsCount, 2);
      expect(allView.topDevice?.totalSales, 700.0);
      expect(allView.rows.first.serialNumber, 'SN-0001');
      expect(allView.rows.first.remainingTimeText, '11:30:00');

      // 2. Expired cards only
      final expiredView = ReportsRepository.buildViewDataset(
        honest: honest,
        periodReport: emptyPeriod,
        viewMode: ReportViewMode.expiredCards,
      );
      expect(expiredView.rows.length, 1);
      expect(expiredView.rows.first.cardName, '77110033');
      expect(expiredView.rows.first.apName, 'vlan20-market');
    });

    for (final viewport in [
      const Size(412, 915),
      const Size(1280, 800),
    ]) {
      testWidgets(
          'OperationProgressOverlay & ReportsScreen render cleanly at ${viewport.width.toInt()}x${viewport.height.toInt()}',
          (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: OperationProgressOverlay(
                  title: 'بدأت مزامنة البيانات في الخلفية.',
                  subtitle: 'جارِ تجهيز البيانات...',
                  progress: 0.42,
                  badgeText: 'تمت إضافة 42 من 100 كرت',
                  cpuPercent: 14,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('بدأت مزامنة البيانات في الخلفية.'), findsOneWidget);
        expect(find.text('42%'), findsOneWidget);
        expect(find.textContaining('الوقت المستغرق:'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final sampleItem = CardUsageReportItem(
          cardName: '88220011',
          profile: '500',
          cardType: 'usermanager',
          usedAt: DateTime(2026, 12, 28, 10, 30),
          bytesIn: 512 * 1024 * 1024,
          bytesOut: 128 * 1024 * 1024,
          uptimeText: '2h15m',
          remainingTimeText: '10:45:00',
          serialNumber: 'SN-0099',
          apName: 'vlan10-north',
          userIp: '10.0.10.55',
          userMac: 'AA:BB:CC:DD:EE:01',
          price: 500,
          isCurrentlyActive: true,
        );

        final mockHonest = HonestReportData(
          stock: const HonestStockSummary(
            totalCards: 10,
            unusedCards: 7,
            activeCards: 2,
            expiredCards: 1,
            unusedValue: 3500,
            activeValue: 1000,
            unpricedProfiles: [],
          ),
          sales: const HonestEstimatedSales(
            today: HonestSalesPeriod(cardsCount: 1, totalEstimatedAmount: 500),
            last7Days: HonestSalesPeriod(cardsCount: 1, totalEstimatedAmount: 500),
            last30Days: HonestSalesPeriod(cardsCount: 1, totalEstimatedAmount: 500),
            allTime: HonestSalesPeriod(cardsCount: 1, totalEstimatedAmount: 500),
            recentObservations: [],
          ),
          payments: const HonestPaymentsSummary(
            totalPayments: 500,
            estimatedSales: 500,
            balance: 0,
            payments: [],
          ),
          comparison: const HonestComparisonSummary(
            hotspotTotalCards: 0,
            hotspotActiveCards: 0,
            hotspotRevenue: 0,
            hotspotAveragePrice: 0,
            userManTotalCards: 10,
            userManActiveCards: 2,
            userManRevenue: 500,
            userManAveragePrice: 500,
            leadingSystem: 'User Manager',
            topHotspotProfiles: {},
            topUserManProfiles: {'500': 10},
          ),
          profilePrices: const {'500': 500},
          legacySummary: SalesSummary(
            totalVouchers: 10,
            totalRevenue: 500,
            totalCost: 0,
            netProfit: 500,
            vouchersByProfile: const {'500': 10},
            revenueByDate: const {},
          ),
        );

        final mockPeriod = PeriodUsageReport(
          totalCardsUsed: 1,
          totalRevenue: 500,
          totalBytesUsed: 640 * 1024 * 1024,
          byAccessPoint: const [
            ApUsageBreakdown(
              apName: 'vlan10-north',
              cardsCount: 1,
              totalSales: 500,
              totalBytes: 640 * 1024 * 1024,
            ),
          ],
          items: [sampleItem],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              honestReportProvider.overrideWith((ref) async => mockHonest),
              periodUsageReportProvider
                  .overrideWithValue(AsyncValue.data(mockPeriod)),
              paymentsListProvider.overrideWith((ref) async => const []),
              auditLogsProvider.overrideWith((ref) async => const []),
            ],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: ReportsScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('نوع التقرير'), findsOneWidget);
        expect(find.text('الفترة الزمنية'), findsOneWidget);
        expect(find.text('أكثر جهاز / فيلان شغال'), findsOneWidget);
        expect(find.text('88220011'), findsOneWidget);
        expect(find.text('SN-0099'), findsOneWidget);
        expect(find.text('vlan10-north'), findsWidgets);
        expect(tester.takeException(), isNull);

        // Verify dedicated ActiveUsersScreen renders cleanly without overflow
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [databaseProvider.overrideWithValue(db)],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: ActiveUsersScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.textContaining('المتصلون النشطون'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
