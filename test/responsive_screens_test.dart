import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/database/database_provider.dart';
import 'package:mikro_manager_pro/core/network/demo_routeros_adapter.dart';
import 'package:mikro_manager_pro/features/access_points/data/ap_repository.dart';
import 'package:mikro_manager_pro/features/access_points/domain/ap_notifier.dart';
import 'package:mikro_manager_pro/features/access_points/presentation/ap_devices_screen.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
  });

  tearDown(() async {
    await db.close();
  });

  test('ApRepository.computeConnectedUsersPerAp counts live users per AP and total',
      () async {
    final repo = ApRepository(db);
    final adapter = DemoRouterOsAdapter();
    await adapter.connect();

    final devices = await repo.autoDiscoverAndSaveAps(1, adapter);
    expect(devices, isNotEmpty);

    final stats = await repo.computeConnectedUsersPerAp(
      connectionId: 1,
      adapter: adapter,
      devices: devices,
    );

    expect(stats.totalActiveUsers, greaterThan(0));
    expect(stats.usersByApId.keys.length, devices.length);
  });

  for (final size in [const Size(412, 915), const Size(1280, 800)]) {
    testWidgets(
        'ApDevicesScreen renders summary, IP & per-AP connected users cleanly at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const ap1 = ApDevicesTableData(
        id: 1,
        connectionId: 1,
        name: 'Sector-North-LiteAP',
        ip: '192.168.88.2',
        vendor: 'Ubiquiti',
        interfaceName: 'ether2',
        isAutoDiscovered: true,
        accessState: 'ok',
      );
      const ap2 = ApDevicesTableData(
        id: 2,
        connectionId: 1,
        name: 'Tower-East-RocketM5',
        ip: '192.168.89.2',
        vendor: 'Ubiquiti',
        interfaceName: 'ether3',
        isAutoDiscovered: true,
        accessState: 'ok',
      );

      final fakeNotifier = _FixedApNotifier(
        ApRepository(db),
        const ApState(
          devices: [ap1, ap2],
          connectedUsersByApId: {1: 14, 2: 9},
          totalActiveUsers: 23,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            apNotifierProvider.overrideWith((ref) => fakeNotifier),
          ],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: ApDevicesScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 جهاز'), findsOneWidget);
      expect(find.text('23 مستخدم'), findsOneWidget);
      expect(find.text('IP: 192.168.88.2'), findsOneWidget);
      expect(find.text('IP: 192.168.89.2'), findsOneWidget);
      expect(find.text('المتصلين: 14 مستخدم'), findsOneWidget);
      expect(find.text('المتصلين: 9 مستخدم'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _FixedApNotifier extends ApNotifier {
  _FixedApNotifier(super.repo, ApState initial) {
    state = initial;
  }
}
