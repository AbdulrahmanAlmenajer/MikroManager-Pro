import 'dart:async';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/services/background_operation_service.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/cancellation_token.dart';
import '../../../core/widgets/task_progress_widget.dart';
import '../../access_points/domain/ap_notifier.dart';
import '../../dashboard/domain/dashboard_notifier.dart';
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

class ReportsSyncMeta {
  final int usersCount;
  final int sessionsCount;
  final bool sessionsFallback;
  final String? sessionError;

  const ReportsSyncMeta({
    this.usersCount = 0,
    this.sessionsCount = 0,
    this.sessionsFallback = false,
    this.sessionError,
  });
}

final reportsSyncMetaProvider =
    StateProvider<ReportsSyncMeta?>((ref) => null);

final reportsWarningsProvider = StateProvider<List<String>>((ref) => const []);

final reportsCancellationTokenProvider =
    StateProvider<CancellationToken?>((ref) => null);

// Filter state for the User Manager Usage / GB / AP Report
final reportViewModeProvider =
    StateProvider<ReportViewMode>((ref) => ReportViewMode.usedCards);

final reportPeriodProvider =
    StateProvider<ReportPeriodFilter>((ref) => ReportPeriodFilter.today);

final reportCustomStartProvider = StateProvider<DateTime?>((ref) => null);

final reportCustomEndProvider = StateProvider<DateTime?>((ref) => null);

/// null = all access points
final reportApFilterProvider = StateProvider<String?>((ref) => null);

/// 'usermanager' | 'hotspot' | 'all' (default, includes both card systems)
final reportSystemFilterProvider =
    StateProvider<String>((ref) => 'usermanager');

final reportSearchQueryProvider = StateProvider<String>((ref) => '');

/// Cached in-memory report provider (persists across tab switches so navigating
/// between Dashboard and Reports never re-queries 20k+ router records unnecessarily).
/// Invalidated automatically on router session change or manual refresh.
final honestReportProvider = FutureProvider<HonestReportData>((ref) async {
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
  ref.read(reportsWarningsProvider.notifier).state = const [];
  ref.read(reportsCancellationTokenProvider.notifier).state = cancelToken;

  // Pause background dashboard polling while fetching heavy report tables
  // to minimize MikroTik CPU utilization.
  try {
    ref.read(dashboardControllerProvider.notifier).pausePolling();
  } catch (_) {}

  // Keep device awake & protect sockets via Android Foreground Service during heavy sync
  await BackgroundOperationService.start(
    title: 'جلب تقارير MikroManager Pro',
    detail: 'جاري الاتصال بالراوتر وتحليل البطاقات...',
    progressPercent: 1,
  );

  // Real stage weights reflecting actual router/DB workload (1% -> 100%, no fake timers).
  const totalStages = 8;
  void setProgress({
    required int stage,
    required String title,
    required String detail,
    required double percent,
    bool isCompleted = false,
    bool isCancelled = false,
    bool isError = false,
  }) {
    final clamped = percent.clamp(0.01, 1.0);
    ref.read(reportsProgressProvider.notifier).state = TaskProgressState(
      currentStage: stage,
      totalStages: totalStages,
      stageTitle: title,
      detailText: detail,
      progressPercent: clamped,
      isCompleted: isCompleted,
      isCancelled: isCancelled,
      isError: isError,
    );
    unawaited(BackgroundOperationService.updateProgress(
      title: 'تقارير MikroManager Pro — $title',
      detail: detail,
      progressPercent: (clamped * 100).round().clamp(1, 100),
    ));
  }

  try {
    setProgress(
      stage: 1,
      title: 'اكتشاف نقاط البث',
      detail: 'جارٍ قراءة نقاط البث المحفوظة والمحيطة...',
      percent: 0.01,
    );
    cancelToken.throwIfCancelled();

    List<ApDevicesTableData> knownAps = const [];
    final warnings = <String>[];
    try {
      // Prefer locally saved APs first if available to reduce unnecessary discovery load,
      // and only run auto-discovery if none are saved yet.
      knownAps = await apRepo.getAllAps(session.connectionId);
      if (knownAps.isEmpty) {
        knownAps = await apRepo.autoDiscoverAndSaveAps(
          session.connectionId,
          session.adapter,
        );
      }
      ref.read(apNotifierProvider.notifier).loadDevices(session.connectionId);
    } catch (_) {
      warnings
          .add('تعذر تحديث اكتشاف نقاط البث؛ عُرضت البيانات المحفوظة محلياً.');
      try {
        knownAps = await apRepo.getAllAps(session.connectionId);
      } catch (_) {
        warnings.add('تعذر تحميل قائمة نقاط البث المحفوظة.');
      }
    }
    setProgress(
      stage: 1,
      title: 'اكتشاف نقاط البث',
      detail: 'تم تحميل ${knownAps.length} نقطة بث',
      percent: 0.10,
    );

    cancelToken.throwIfCancelled();

    // Stage 2: Cached MAC -> AP links from local DB
    setProgress(
      stage: 2,
      title: 'تحميل روابط الأجهزة المحفوظة',
      detail: 'قراءة سجل الربط المحلي للبطاقات بنقاط البث...',
      percent: 0.12,
    );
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
    } catch (_) {
      warnings.add('تعذر تحميل روابط البطاقات بنقاط البث المحفوظة.');
    }
    setProgress(
      stage: 2,
      title: 'تحميل روابط الأجهزة المحفوظة',
      detail: 'تم تحميل ${cachedMacToAp.length} رابط محفوظ',
      percent: 0.18,
    );

    // Stage 3: Lightweight MAC -> Interface & IP -> MAC resolution from router
    cancelToken.throwIfCancelled();
    setProgress(
      stage: 3,
      title: 'قراءة خريطة الشبكة',
      detail: 'جارٍ مطابقة عناوين IP وMAC والمنافذ...',
      percent: 0.20,
    );
    var macToInterface = const <String, String>{};
    var ipToMac = const <String, String>{};
    try {
      final maps =
          await subscribersRepo.fetchNetworkTopologyMaps(session.adapter);
      macToInterface = maps.macToInterface;
      ipToMac = maps.ipToMac;
    } catch (_) {
      warnings
          .add('تعذر قراءة خريطة الشبكة؛ قد لا تظهر نقطة البث لبعض البطاقات.');
    }
    setProgress(
      stage: 3,
      title: 'قراءة خريطة الشبكة',
      detail: 'تمت قراءة ${macToInterface.length} عنوان MAC',
      percent: 0.28,
    );

    cancelToken.throwIfCancelled();

    // Stage 4: Auto-seed User Manager profile prices from RouterOS if not locally priced yet
    setProgress(
      stage: 4,
      title: 'قراءة أسعار الباقات',
      detail: 'جارٍ مقارنة أسعار الراوتر بالأسعار المحفوظة...',
      percent: 0.30,
    );
    final existingPrices = await repo.getProfilePrices(session.connectionId);
    final Map<String, double> combinedPrices =
        Map<String, double>.from(existingPrices);
    try {
      final umProfiles = await session.adapter.getUserManagerProfiles();
      for (final p in umProfiles) {
        final pName = p['name']?.toString() ?? '';
        final pPrice = double.tryParse(p['price']?.toString() ?? '0') ?? 0.0;
        if (pName.isNotEmpty &&
            pPrice > 0 &&
            !combinedPrices.containsKey(pName)) {
          combinedPrices[pName] = pPrice;
          await repo.setProfilePrice(
            connectionId: session.connectionId,
            profileName: pName,
            price: pPrice,
          );
        }
      }
    } catch (_) {
      warnings
          .add('تعذر جلب أسعار الباقات من الراوتر؛ استُخدمت الأسعار المحلية.');
    }
    setProgress(
      stage: 4,
      title: 'قراءة أسعار الباقات',
      detail: 'تمت مراجعة ${combinedPrices.length} باقة مسعّرة',
      percent: 0.38,
    );

    cancelToken.throwIfCancelled();

    // Stage 5: Primary system — User Manager (users + exact per-day session buckets)
    final List<SubscriberModel> allSubscribers = [];
    List<DailySessionBucket> sessionDailyBuckets = const [];
    bool sessionsWerePartial = false;
    setProgress(
      stage: 5,
      title: 'تحميل مستخدمي User Manager',
      detail: 'جارٍ جلب البطاقات والجلسات من الراوتر...',
      percent: 0.42,
    );
    try {
      final isFastSync = ref.read(fastSyncModeProvider);
      final bundle = await subscribersRepo.getUserManSubscribersWithSessions(
        session.adapter,
        knownAps: knownAps,
        macToInterface: macToInterface,
        ipToMac: ipToMac,
        cachedMacToAp: cachedMacToAp,
        fastSyncOnlyActiveSessions: isFastSync,
      );
      allSubscribers.addAll(bundle.subscribers);
      sessionDailyBuckets = bundle.dailySessionBuckets;
      sessionsWerePartial = bundle.sessionsFallbackToActiveOnly;
      ref.read(reportsSyncMetaProvider.notifier).state = ReportsSyncMeta(
        usersCount: bundle.subscribers.length,
        sessionsCount: bundle.fetchedSessionsCount,
        sessionsFallback: bundle.sessionsFallbackToActiveOnly,
        sessionError: bundle.sessionErrorMessage,
      );
      if (bundle.sessionsFallbackToActiveOnly) {
        final errDetail = bundle.sessionErrorMessage != null
            ? ' (${bundle.sessionErrorMessage})'
            : '';
        warnings.add(
            'تعذر جلب سجل الجلسات التاريخية كاملاً من الراوتر$errDetail؛ عُرضت الجلسات النشطة فقط (${bundle.fetchedSessionsCount} جلسة).');
      } else if (bundle.fetchedSessionsCount == 0 &&
          bundle.subscribers.isNotEmpty) {
        warnings.add(
            'الراوتر أعاد 0 جلسة من سجل الجلسات (ربما تم مسح الجلسات في اليوزر منجر أو لا توجد جلسات مسجلة).');
      }
    } catch (_) {
      warnings.add('تعذر تحميل بعض بيانات User Manager.');
    }
    setProgress(
      stage: 5,
      title: 'تحميل مستخدمي User Manager',
      detail: 'تم تحميل ${allSubscribers.length} سجل من User Manager',
      percent: 0.65,
    );

    cancelToken.throwIfCancelled();

    // Stage 6: Secondary system — Hotspot
    setProgress(
      stage: 6,
      title: 'تحميل مستخدمي Hotspot',
      detail: 'جارٍ جلب بيانات Hotspot...',
      percent: 0.68,
    );
    try {
      final hs = await subscribersRepo.getHotspotSubscribers(
        session.adapter,
        knownAps: knownAps,
        macToInterface: macToInterface,
        cachedMacToAp: cachedMacToAp,
      );
      allSubscribers.addAll(hs);
    } catch (_) {
      warnings.add('تعذر تحميل بعض بيانات Hotspot.');
    }
    setProgress(
      stage: 6,
      title: 'تحميل مستخدمي Hotspot',
      detail: 'إجمالي السجلات المقروءة: ${allSubscribers.length}',
      percent: 0.78,
    );

    cancelToken.throwIfCancelled();

    // Stage 7: Persist observations & daily usage snapshots in one SQLite batch
    setProgress(
      stage: 7,
      title: 'حفظ بيانات الاستخدام',
      detail: 'جارٍ تحديث سجل الاستخدام المحلي بدفعة واحدة...',
      percent: 0.82,
    );

    await repo.recordUsageObservations(
      connectionId: session.connectionId,
      subscribers: allSubscribers,
      profilePrices: combinedPrices,
      sessionDailyBuckets: sessionDailyBuckets,
      sessionsWerePartial: sessionsWerePartial,
    );

    // Persist newly matched MAC -> AP associations for future history continuity
    try {
      final List<UserApMatchesTableCompanion> newMatches = [];
      for (final s in allSubscribers) {
        final mac = (s.macAddress ?? '').toUpperCase();
        if (mac.isNotEmpty &&
            s.apId != null &&
            !cachedMacToAp.containsKey(mac)) {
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

    setProgress(
      stage: 7,
      title: 'حفظ بيانات الاستخدام',
      detail: 'تم تحديث السجل المحلي بنجاح',
      percent: 0.92,
    );

    cancelToken.throwIfCancelled();

    // Stage 8: Compute report aggregation
    setProgress(
      stage: 8,
      title: 'تجهيز التقرير المالي',
      detail: 'جارٍ تجميع الإجماليات والمبيعات حسب الفترة...',
      percent: 0.95,
    );

    final String? resellerPrefix =
        session.role == UserRole.reseller ? session.username : null;

    final result = await repo.getHonestReportData(
      connectionId: session.connectionId,
      subscribers: allSubscribers,
      resellerPrefix: resellerPrefix,
    );
    ref.read(reportsWarningsProvider.notifier).state = warnings;

    // Refresh Dashboard KPIs with the newly synced observations & usage
    ref.invalidate(dashboardKpiProvider);

    setProgress(
      stage: 8,
      title: 'اكتمل جلب التقرير بنجاح',
      detail: 'تم تحليل ${allSubscribers.length} بطاقة بدقة',
      percent: 1.0,
      isCompleted: true,
    );

    // Clear the completed banner cleanly after a brief moment
    Future<void>.delayed(const Duration(seconds: 2), () {
      try {
        final cur = ref.read(reportsProgressProvider);
        if (cur?.isCompleted == true) {
          ref.read(reportsProgressProvider.notifier).state = null;
        }
      } catch (_) {}
    });

    return result;
  } on OperationCancelledException {
    setProgress(
      stage: 1,
      title: 'تم إلغاء جلب التقرير',
      detail: 'توقفت العملية بناءً على طلب المستخدم',
      percent: 0.01,
      isCancelled: true,
    );
    rethrow;
  } catch (e) {
    setProgress(
      stage: 1,
      title: 'تعذر إكمال جلب التقرير',
      detail: e.toString(),
      percent: 0.01,
      isError: true,
    );
    rethrow;
  } finally {
    await BackgroundOperationService.stop();
    try {
      ref.read(dashboardControllerProvider.notifier).resumePolling();
    } catch (_) {}
  }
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

  return honestAsync.when(
    data: (report) {
      try {
        return AsyncValue.data(
          ReportsRepository.buildPeriodUsageReport(
            observations: report.allObservations,
            profilePrices: report.profilePrices,
            dailyBytesByDate: report.dailyBytesForSystem(systemFilter),
            activeUsernames: report.activeUsernames,
            period: period,
            customStart: customStart,
            customEnd: customEnd,
            systemFilter: systemFilter,
            apFilter: apFilter,
            searchQuery: search,
          ),
        );
      } catch (e, st) {
        return AsyncValue.error(e, st);
      }
    },
    loading: () => const AsyncValue.loading(),
    error: (e, st) => AsyncValue.error(e, st),
  );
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
