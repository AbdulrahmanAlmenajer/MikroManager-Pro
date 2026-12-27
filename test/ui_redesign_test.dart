import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/database/database_provider.dart';
import 'package:mikro_manager_pro/core/services/app_exit_service.dart';
import 'package:mikro_manager_pro/features/auth/presentation/router_login_screen.dart';
import 'package:mikro_manager_pro/features/auth/presentation/widgets/ip_octet_input.dart';
import 'package:mikro_manager_pro/features/dashboard/domain/dashboard_notifier.dart';
import 'package:mikro_manager_pro/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mikro_manager_pro/features/expenses/data/expenses_repository.dart';
import 'package:mikro_manager_pro/features/expenses/presentation/expenses_screen.dart';
import 'package:mikro_manager_pro/features/routers/domain/routers_notifier.dart';
import 'package:mikro_manager_pro/features/settings/presentation/help_guide_screen.dart';
import 'package:mikro_manager_pro/features/settings/presentation/profile_screen.dart';

void main() {
  group('MKCards UI Redesign Verification (Mobile & Web)', () {
    test('ExpensesRepository inserts, reads, and deletes expenses cleanly',
        () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final repo = ExpensesRepository(db);
      final id = await repo.addExpense(
        connectionId: 1,
        title: 'اشتراك خط ألياف',
        category: 'خطوط الإنترنت',
        amount: 25000,
        note: 'دفعة شهر ديسمبر',
      );
      expect(id, greaterThan(0));

      final list = await repo.getExpenses(1);
      expect(list.length, 1);
      expect(list.first.title, 'اشتراك خط ألياف');
      expect(list.first.amount, 25000);

      final deleted = await repo.deleteExpense(id);
      expect(deleted, isTrue);
      expect(await repo.getExpenses(1), isEmpty);
    });

    testWidgets(
        'AppExitService.performCleanExit on Android keeps Drift DB open for app reopen',
        (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      late WidgetRef capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      await tester.runAsync(() async {
        await AppExitService.performCleanExit(capturedRef);

        // Simulate user reopening the app on Android (same warm Dart VM):
        // DB writes must still succeed without "connection was closed" StateError!
        final repo = ExpensesRepository(db);
        final id = await repo.addExpense(
          connectionId: 1,
          title: 'اختبار بعد إعادة الفتح',
          category: 'أخرى',
          amount: 500,
        );
        expect(id, greaterThan(0));
      });
    });

    testWidgets('IpOctetInput syncs 4 octets and parses pasted IPv4 cleanly',
        (tester) async {
      final ctrl = TextEditingController(text: '10.0.0.1');
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: IpOctetInput(controller: ctrl)),
          ),
        ),
      );

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(4));
      expect(find.text('10'), findsOneWidget);

      await tester.enterText(fields.first, '192.168.88.1');
      await tester.pump();
      expect(ctrl.text, '192.168.88.1');
    });

    for (final viewport in [
      const Size(412, 915), // Android Phone
      const Size(1280, 800), // Web Desktop
    ]) {
      testWidgets(
          'RouterLoginScreen renders MKCards layout cleanly at ${viewport.width.toInt()}x${viewport.height.toInt()}',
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
              routersStreamProvider.overrideWith((ref) => Stream.value(const [])),
            ],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: RouterLoginScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('بيانات الدخول'), findsOneWidget);
        expect(find.text('طريقة الاتصال'), findsOneWidget);
        expect(find.text('تسجيل الدخول'), findsOneWidget);
        expect(find.text('اختبار الاتصال'), findsOneWidget);
        expect(find.text('خيارات الدخول'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'DashboardScreen renders 3-col MKCards services & temp/devices cleanly at ${viewport.width.toInt()}x${viewport.height.toInt()}',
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
                (ref) async => const DashboardKpiData(
                  todaySalesAmount: 18500,
                  todayCardsCount: 24,
                  totalSalesAmount: 245000,
                  totalPaymentsAmount: 150000,
                  todayBytesUsed: 4 * 1024 * 1024 * 1024,
                  generatedLast30Days: 1200,
                  remainingCardsCount: 450,
                ),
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
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('الأجهزة المتصلة'), findsOneWidget);
        expect(find.text('الحرارة'), findsOneWidget);
        expect(find.text('الخدمات'), findsOneWidget);
        expect(find.text('نظام اليوزرمنجر'), findsOneWidget);
        expect(find.text('المصروفات'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('ExpensesScreen, ProfileScreen & HelpGuideScreen render cleanly',
        (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: ExpensesScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('المصروفات وصافي الربح'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: ProfileScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الملف الشخصي وصلاحيات الحساب'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HelpGuideScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الإرشاد والمساعدة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
