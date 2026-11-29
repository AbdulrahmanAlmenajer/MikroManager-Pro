import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/database/database_provider.dart';
import 'package:mikro_manager_pro/features/routers/domain/routers_notifier.dart';
import 'package:mikro_manager_pro/features/vouchers/presentation/voucher_generator_screen.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('both card systems are selectable on a phone width',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          routersStreamProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MaterialApp(home: VoucherGeneratorScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final hotspotChoice = find.byKey(const ValueKey('system-hotspot'));
    final userManagerChoice = find.byKey(const ValueKey('system-usermanager'));
    final hotspotProfile = find.byKey(const ValueKey('hotspot-profile-dropdown'));
    final userManagerProfile = find.byKey(const ValueKey('userman-profile-dropdown'));
    expect(hotspotChoice, findsOneWidget);
    expect(userManagerChoice, findsOneWidget);
    expect(tester.getRect(hotspotChoice).right,
        lessThanOrEqualTo(tester.view.physicalSize.width / 3));
    expect(tester.getRect(userManagerChoice).left, greaterThanOrEqualTo(0));
    expect(hotspotProfile, findsOneWidget);
    expect(userManagerProfile, findsNothing);

    await tester.tap(userManagerChoice);
    await tester.pumpAndSettle();
    expect(userManagerProfile, findsOneWidget);
    expect(hotspotProfile, findsNothing);

    await tester.tap(hotspotChoice);
    await tester.pumpAndSettle();
    expect(hotspotProfile, findsOneWidget);
    expect(userManagerProfile, findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
