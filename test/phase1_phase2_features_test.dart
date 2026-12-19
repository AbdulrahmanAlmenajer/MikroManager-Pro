import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/services/background_operation_service.dart';
import 'package:mikro_manager_pro/core/utils/excel_export_helper.dart';
import 'package:mikro_manager_pro/core/utils/pdf_generator_helper.dart';
import 'package:mikro_manager_pro/features/reports/data/reports_repository.dart';
import 'package:mikro_manager_pro/features/vouchers/presentation/quick_share_card_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 1 & 2 Features Verification', () {
    test('BackgroundOperationService reference counting is safe in headless env',
        () async {
      expect(BackgroundOperationService.isRunning, isFalse);
      await BackgroundOperationService.start(
        title: 'Test Op',
        detail: 'Step 1',
        progressPercent: 10,
      );
      expect(BackgroundOperationService.isRunning, isTrue);

      final result = await BackgroundOperationService.runProtected<int>(
        title: 'Nested Op',
        detail: 'Step 2',
        action: () async => 42,
      );
      expect(result, 42);
      // Outer operation is still active until stopped
      expect(BackgroundOperationService.isRunning, isTrue);

      await BackgroundOperationService.stop();
      expect(BackgroundOperationService.isRunning, isFalse);
    });

    test('ExcelExportHelper builds valid multi-sheet RTL report workbook', () {
      final report = PeriodUsageReport(
        startDate: DateTime(2026, 12, 20),
        endDate: DateTime(2026, 12, 20, 23, 59, 59),
        totalCardsUsed: 2,
        totalRevenue: 1500.0,
        totalBytesUsed: 2 * 1024 * 1024 * 1024,
        byAccessPoint: const [
          ApUsageBreakdown(
            apId: 1,
            apName: 'Sector-North',
            cardsCount: 2,
            totalSales: 1500.0,
            totalBytes: 2 * 1024 * 1024 * 1024,
          ),
        ],
        items: [
          CardUsageReportItem(
            cardName: '10002000',
            profile: '1000-RY',
            cardType: 'usermanager',
            usedAt: DateTime(2026, 12, 20, 10, 0),
            bytesIn: 1024 * 1024 * 1024,
            bytesOut: 100 * 1024 * 1024,
            apName: 'Sector-North',
            price: 1000.0,
          ),
          CardUsageReportItem(
            cardName: '10002001',
            profile: '500-RY',
            cardType: 'usermanager',
            usedAt: DateTime(2026, 12, 20, 11, 30),
            bytesIn: 900 * 1024 * 1024,
            bytesOut: 50 * 1024 * 1024,
            apName: 'Sector-North',
            price: 500.0,
          ),
        ],
      );

      final bytes = ExcelExportHelper.buildPeriodReportWorkbookBytes(
        periodReport: report,
        periodTitle: 'اليوم',
      );

      expect(bytes.length, greaterThan(1000));
      // Valid XLSX ZIP signature ("PK")
      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);

      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.keys, contains('ملخص_التقرير'));
      expect(decoded.tables.keys, contains('المبيعات_حسب_الباقة'));
      expect(decoded.tables.keys, contains('نقاط_البث'));
      expect(decoded.tables.keys, contains('تفاصيل_البطاقات'));
    });

    test('ExcelExportHelper builds valid voucher batch workbook with serials',
        () {
      final vouchers = [
        VoucherCardData(
          username: '88112233',
          password: '88112233',
          profile: '200-RY',
          price: 200,
          serialNumber: 'SN-0001',
          networkName: 'MyNet',
        ),
        VoucherCardData(
          username: '88112234',
          password: '88112234',
          profile: '200-RY',
          price: 200,
          serialNumber: 'SN-0002',
          networkName: 'MyNet',
        ),
      ];

      final bytes = ExcelExportHelper.buildVoucherBatchWorkbookBytes(
        vouchers: vouchers,
        networkName: 'MyNet',
      );
      expect(bytes.length, greaterThan(500));
      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.keys, contains('دفعة_الكروت'));
      expect(decoded.tables['دفعة_الكروت']!.maxRows, 3); // header + 2 rows
    });

    test('buildSmartCardQrPayload builds auto-login URL when DNS is configured',
        () {
      expect(
        buildSmartCardQrPayload(
          username: '998877',
          password: '123',
          hotspotLoginDns: 'login.net',
        ),
        'http://login.net/login?username=998877&password=123',
      );
      expect(
        buildSmartCardQrPayload(
          username: '998877',
          password: '998877',
          hotspotLoginDns: '',
        ),
        '998877',
      );
    });
  });
}
