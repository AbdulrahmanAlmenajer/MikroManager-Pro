import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/cancellation_token.dart';
import '../../../core/widgets/task_progress_widget.dart';
import '../../access_points/domain/ap_notifier.dart';
import '../../subscribers/data/subscribers_repository.dart';
import '../../subscribers/domain/subscribers_notifier.dart';
import '../data/reports_repository.dart';

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  final db = ref.watch(databaseProvider);
  return ReportsRepository(db);
});

final salesSummaryProvider = FutureProvider<SalesSummary>((ref) async {
  final repo = ref.watch(reportsRepositoryProvider);
  return await repo.getSalesSummary();
});

final auditLogsProvider = FutureProvider<List<AuditLogsTableData>>((ref) async {
  final repo = ref.watch(reportsRepositoryProvider);
  return await repo.getAuditLogs();
});

final reportsProgressProvider =
    StateProvider<TaskProgressState?>((ref) => null);

final reportsCancellationTokenProvider =
    StateProvider<CancellationToken?>((ref) => null);

// Filter state for the User Manager Usage / GB / AP Report
final reportPeriodProvider =
    StateProvider<ReportPeriodFilter>((ref) => ReportPeriodFilter.today);

final reportCustomStartProvider = StateProvider<DateTime?>((ref) => null);

final reportCustomEndProvider = StateProvider<DateTime?>((ref) => null);

/// null = all access points
final reportApFilterProvider = StateProvider<String?>((ref) => null);

/// 'usermanager' (default primary) | 'hotspot' | 'all'
final reportSystemFilterProvider = StateProvider<String>((ref) => 'usermanager');

final reportSearchQueryProvider = StateProvider<String>((ref) => '');

final honestReportProvider =
    FutureProvider.autoDispose<HonestReportData>((ref) async {
  final session = ref.watch(sessionControllerProvider).session;
  final db = ref.watch(databaseProvider);
  final repo = ref.watch(reportsRepositoryProvider);
  final subscribersRepo = ref.watch(subscribersRepositoryProvider);
  final apRepo = ref.watch(apRepositoryProvider);

  if (session == null) {
    return repo.getHonestReportData(
      connectionId: 0,
      subscribers: const [],
    );
  }

  final cancelToken = CancellationToken();
  ref.onDispose(() {
    cancelToken.cancel();
  });

  // Yield first so sibling state providers can be updated safely.
  await Future<void>.delayed(Duration.zero);
  cancelToken.throwIfCancelled();
  ref.read(reportsCancellationTokenProvider.notifier).state = cancelToken;

  // Stage 1: Auto-discover broadcast points + pull UM & optional Hotspot data
  ref.read(reportsProgressProvider.notifier).state = const TaskProgressState(
    currentStage: 1,
    totalStages: 3,
    stageTitle: 'اكتشاف نقاط البث وسحب اليوزر منجر',
    detailText: 'جاري اكتشاف الأكسسات تلقائياً وجلب جلسات واستهلاك الكروت...',
    progressPercent: 0.30,
  );
  cancelToken.throwIfCancelled();

  List<ApDevicesTableData> knownAps = const [];
  try {
    knownAps = await apRepo.autoDiscoverAndSaveAps(
      session.connectionId,
      session.adapter,
    );
    ref.read(apNotifierProvider.notifier).loadDevices(session.connectionId);
  } catch (_) {
    try {
      knownAps = await apRepo.getAllAps(session.connectionId);
    } catch (_) {}
  }

  cancelToken.throwIfCancelled();

  // Fetch cached MAC -> AP links from local DB
  final Map<int, ApDevicesTableData> apById = {
    for (final a in knownAps) a.id: a,
  };
  final Map<String, ApDevicesTableData> cachedMacToAp = {};
  try {
    final matches = await (db.select(db.userApMatchesTable)
          ..where((t) => t.connectionId.equals(session.connectionId)))
        .get();
    for (final m in matches) {
      if (m.apId != null && apById.containsKey(m.apId)) {
        cachedMacToAp[m.userMac.toUpperCase()] = apById[m.apId]!;
      }
    }
  } catch (_) {}

  // Lightweight MAC -> Interface & IP -> MAC resolution from router
  var macToInterface = const <String, String>{};
  var ipToMac = const <String, String>{};
  try {
    final maps = await subscribersRepo.fetchNetworkTopologyMaps(session.adapter);
    macToInterface = maps.macToInterface;
    ipToMac = maps.ipToMac;
  } catch (_) {}

  cancelToken.throwIfCancelled();

  // Auto-seed User Manager profile prices from RouterOS if not locally priced yet
  final existingPrices = await repo.getProfilePrices(session.connectionId);
  final Map<String, double> combinedPrices = Map<String, double>.from(existingPrices);
  try {
    final umProfiles = await session.adapter.getUserManagerProfiles();
    for (final p in umProfiles) {
      final pName = p['name']?.toString() ?? '';
      final pPrice = double.tryParse(p['price']?.toString() ?? '0') ?? 0.0;
      if (pName.isNotEmpty && pPrice > 0 && !combinedPrices.containsKey(pName)) {
        combinedPrices[pName] = pPrice;
        await repo.setProfilePrice(
          connectionId: session.connectionId,
          profileName: pName,
          price: pPrice,
        );
      }
    }
  } catch (_) {}

  cancelToken.throwIfCancelled();

  final List<SubscriberModel> allSubscribers = [];
  // Primary system: User Manager
  try {
    final um = await subscribersRepo.getUserManSubscribers(
      session.adapter,
      knownAps: knownAps,
      macToInterface: macToInterface,
      ipToMac: ipToMac,
      cachedMacToAp: cachedMacToAp,
    );
    allSubscribers.addAll(um);
  } catch (_) {}

  cancelToken.throwIfCancelled();

  // Secondary system: Hotspot (lightweight fallback)
  try {
    final hs = await subscribersRepo.getHotspotSubscribers(
      session.adapter,
      knownAps: knownAps,
      macToInterface: macToInterface,
      cachedMacToAp: cachedMacToAp,
    );
    allSubscribers.addAll(hs);
  } catch (_) {}

  cancelToken.throwIfCancelled();

  // Stage 2: Persist usage observations, GB totals, AP attributions & aggregate
  ref.read(reportsProgressProvider.notifier).state = const TaskProgressState(
    currentStage: 2,
    totalStages: 3,
    stageTitle: 'تحليل الاستهلاك ونقاط البث',
    detailText: 'حساب الجيجا المستهلكة والأسعار وربط كل كرت بنقطة البث...',
    progressPercent: 0.70,
  );

  await repo.recordUsageObservations(
    connectionId: session.connectionId,
    subscribers: allSubscribers,
    profilePrices: combinedPrices,
  );

  // Persist newly matched MAC -> AP associations for future history continuity
  try {
    final List<UserApMatchesTableCompanion> newMatches = [];
    for (final s in allSubscribers) {
      final mac = (s.macAddress ?? '').toUpperCase();
      if (mac.isNotEmpty && s.apId != null && !cachedMacToAp.containsKey(mac)) {
        newMatches.add(
          UserApMatchesTableCompanion.insert(
            connectionId: session.connectionId,
            userMac: mac,
            apId: Value(s.apId),
            confidence: 'likely',
            evidence: 'مطابقة تلقائية عبر الشبكة (${s.apName ?? ""})',
          ),
        );
        cachedMacToAp[mac] = apById[s.apId] ??
            ApDevicesTableData(
              id: s.apId!,
              connectionId: session.connectionId,
              name: s.apName ?? 'AP',
              ip: '',
              vendor: 'MikroTik',
              isAutoDiscovered: true,
              accessState: 'unknown',
            );
      }
    }
    if (newMatches.isNotEmpty) {
      await db.batch((b) => b.insertAll(db.userApMatchesTable, newMatches));
    }
  } catch (_) {}

  cancelToken.throwIfCancelled();

  final String? resellerPrefix =
      session.role == UserRole.reseller ? session.username : null;

  final result = await repo.getHonestReportData(
    connectionId: session.connectionId,
    subscribers: allSubscribers,
    resellerPrefix: resellerPrefix,
  );

  cancelToken.throwIfCancelled();

  // Stage 3: Complete
  ref.read(reportsProgressProvider.notifier).state = null;
  return result;
});

/// Instant derived provider for filtering by Day/Week/Month/Custom/AP/Search
/// Executes strictly in local memory with 0 router CPU load.
final periodUsageReportProvider =
    Provider.autoDispose<AsyncValue<PeriodUsageReport>>((ref) {
  final honestAsync = ref.watch(honestReportProvider);
  final period = ref.watch(reportPeriodProvider);
  final customStart = ref.watch(reportCustomStartProvider);
  final customEnd = ref.watch(reportCustomEndProvider);
  final apFilter = ref.watch(reportApFilterProvider);
  final systemFilter = ref.watch(reportSystemFilterProvider);
  final search = ref.watch(reportSearchQueryProvider);

  return honestAsync.whenData((report) {
    return ReportsRepository.buildPeriodUsageReport(
      observations: report.allObservations,
      profilePrices: report.profilePrices,
      activeUsernames: report.activeUsernames,
      period: period,
      customStart: customStart,
      customEnd: customEnd,
      systemFilter: systemFilter,
      apFilter: apFilter,
      searchQuery: search,
    );
  });
});

final profilePricesListProvider =
    FutureProvider.autoDispose<List<ProfilePricesTableData>>((ref) async {
  final session = ref.watch(sessionControllerProvider).session;
  final repo = ref.watch(reportsRepositoryProvider);
  if (session == null) return [];
  return await repo.getAllProfilePriceRecords(session.connectionId);
});

final paymentsListProvider =
    FutureProvider.autoDispose<List<PaymentsTableData>>((ref) async {
  final session = ref.watch(sessionControllerProvider).session;
  final repo = ref.watch(reportsRepositoryProvider);
  if (session == null) return [];
  return await repo.getPayments(session.connectionId);
});

final cardSalesListProvider =
    FutureProvider.autoDispose<List<CardSalesTableData>>((ref) async {
  final session = ref.watch(sessionControllerProvider).session;
  final repo = ref.watch(reportsRepositoryProvider);
  if (session == null) return [];
  return await repo.getCardSales(session.connectionId);
});
