import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/constants/app_theme.dart';
import 'package:mikro_manager_pro/core/constants/theme_provider.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/database/database_provider.dart';
import 'package:mikro_manager_pro/features/dashboard/domain/dashboard_notifier.dart';
import 'package:mikro_manager_pro/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mikro_manager_pro/features/resellers/data/resellers_repository.dart';
import 'package:mikro_manager_pro/features/resellers/presentation/resellers_screen.dart';
import 'package:mikro_manager_pro/features/userman/presentation/expired_cleanup_wizard_screen.dart';
import 'package:mikro_manager_pro/features/userman/presentation/userman_hub_screen.dart';
import 'package:mikro_manager_pro/features/vouchers/domain/voucher_generator_engine.dart';

void main() {
  group('OPT Features Verification (Themes, Hub, Cleanup, Resellers, Generator)',
      () {
    test('AppBrandPreset builds valid light & dark themes for all presets', () {
      for (final preset in AppBrandPreset.values) {
        expect(AppBrandPreset.fromId(preset.id), preset);
        final light = AppTheme.buildLightTheme(preset);
        final dark = AppTheme.buildDarkTheme(preset);
        expect(light.colorScheme.primary, preset.primary);
        expect(dark.colorScheme.primary, preset.secondary);
        expect(preset.gradientColors.length, 3);
      }
      expect(AppBrandPreset.fromId('unknown_id'), AppBrandPreset.teal);
    });

    test('VoucherGeneratorEngine excludes confusing characters when requested',
        () {
      final numericCards = VoucherGeneratorEngine.generateBatch(
        quantity: 80,
        profile: '200',
        price: 200,
        codeLength: 8,
        codeType: VoucherCodeType.numeric,
        excludeConfusingChars: true,
      );
      expect(numericCards.length, 80);
      for (final c in numericCards) {
        expect(c.username.contains('0'), isFalse);
        expect(c.username.contains('1'), isFalse);
      }

      final alphaNumCards = VoucherGeneratorEngine.generateBatch(
        quantity: 80,
        profile: '500',
        price: 500,
        codeLength: 8,
        codeType: VoucherCodeType.alphanumeric,
        excludeConfusingChars: true,
      );
      expect(alphaNumCards.length, 80);
      for (final c in alphaNumCards) {
        for (final bad in ['0', '1', 'O', 'I', 'L']) {
          expect(c.username.contains(bad), isFalse);
        }
      }
    });

    test('ExpiredCleanupWizardScreen.isExpiredUserMap classifies cards accurately',
        () {
      expect(
        ExpiredCleanupWizardScreen.isExpiredUserMap({'disabled': 'true'}),
        isTrue,
      );
      expect(
        ExpiredCleanupWizardScreen.isExpiredUserMap({
          'actual-profile': '',
          'uptime-used': '2h15m',
          'download-used': '1048576',
        }),
        isTrue,
      );
      expect(
        ExpiredCleanupWizardScreen.isExpiredUserMap({'end-time': 'expired'}),
        isTrue,
      );
      expect(
        ExpiredCleanupWizardScreen.isExpiredUserMap({
          'actual-profile': '500-YER',
          'uptime-used': '15m',
          'disabled': 'false',
        }),
        isFalse,
      );
      expect(
        ExpiredCleanupWizardScreen.isExpiredUserMap({
          'actual-profile': '',
          'uptime-used': '0s',
          'download-used': '0',
          'upload-used': '0',
        }),
        isFalse,
      );
    });

    test('ResellersRepository tracks allocations, settlements & remaining debt',
        () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final repo = ResellersRepository(db);
      final resellerId = await repo.addReseller(
        connectionId: 1,
        name: 'بقالة النور',
        phone: '777123456',
        notes: 'الشارع العام',
      );
      expect(resellerId, greaterThan(0));

      await repo.allocateVouchers(
        resellerId: resellerId,
        batchId: 'B-001',
        profile: '200',
        quantity: 50,
        currency: 'YER',
        unitPrice: 200,
      );
      await repo.addSettlement(
        resellerId: resellerId,
        currency: 'YER',
        amountPaid: 6500,
        notes: 'دفعة نقدية أولى',
      );

      final balances = await repo.getResellerBalances(resellerId);
      expect(balances.length, 1);
      expect(balances.first.currency, 'YER');
      expect(balances.first.totalAllocated, 10000);
      expect(balances.first.totalSettled, 6500);
      expect(balances.first.remainingDebt, 3500);
    });

    for (final viewport in [
      const Size(412, 915), // Android Phone
      const Size(1280, 800), // Web Desktop
    ]) {
      testWidgets(
          'DashboardScreen (with palette & resellers tile) renders cleanly at ${viewport.width.toInt()}x${viewport.height.toInt()}',
          (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              dashboardKpiProvider.overrideWith(
                (ref) async => const DashboardKpiData(),
              ),
            ],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: DashboardScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byIcon(Icons.palette_outlined), findsOneWidget);
        expect(find.text('موزعين الكروت'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'UsermanHubScreen & ExpiredCleanupWizardScreen render cleanly at ${viewport.width.toInt()}x${viewport.height.toInt()}',
          (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [databaseProvider.overrideWithValue(db)],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: UsermanHubScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('خدمات اليوزرمنجر'), findsOneWidget);
        expect(find.text('⚡ كروت مستعجلة'), findsOneWidget);
        expect(find.text('إضافة كرت واحد'), findsOneWidget);
        expect(find.text('حذف المنتهية'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [databaseProvider.overrideWithValue(db)],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: ExpiredCleanupWizardScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('معالج الصيانة الآمن (5 خطوات)'), findsOneWidget);
        expect(find.text('ترحيل محلي للحسابات المالية'), findsOneWidget);
        expect(find.text('إعادة تشغيل الراوتر'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'ResellersScreen renders cleanly at ${viewport.width.toInt()}x${viewport.height.toInt()}',
          (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              resellersStreamProvider(1)
                  .overrideWith((ref) => Stream.value(const [])),
            ],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: ResellersScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('موزعين الكروت ودفتر البقالات'), findsOneWidget);
        expect(find.text('إضافة موزع / بقالة'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
