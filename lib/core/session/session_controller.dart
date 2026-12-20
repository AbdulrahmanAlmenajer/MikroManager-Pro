import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../network/demo_routeros_adapter.dart';
import '../network/routeros_adapter.dart';
import '../network/routeros_exceptions.dart';
import '../security/secure_storage_service.dart';
import '../../features/dashboard/domain/dashboard_notifier.dart';
import '../../features/reports/domain/reports_notifier.dart';
import '../../features/routers/domain/routers_notifier.dart';
import '../../features/routers/data/routers_repository.dart';
import 'router_session.dart';

/// When enabled at login, skips heavy historical session dumps for instant
/// low-CPU router login (ideal for 20k+ card routers when only printing cards).
final fastSyncModeProvider = StateProvider<bool>((ref) => false);

enum SessionStatus {
  unauthenticated,
  connecting,
  authenticated,
  error,
}

class SessionState {
  final SessionStatus status;
  final RouterSession? session;
  final String? errorMessage;
  final int failedAttempts;
  final DateTime? lockedUntil;

  const SessionState({
    this.status = SessionStatus.unauthenticated,
    this.session,
    this.errorMessage,
    this.failedAttempts = 0,
    this.lockedUntil,
  });

  bool get isAuthenticated =>
      status == SessionStatus.authenticated && session != null;
  bool get isConnecting => status == SessionStatus.connecting;
  bool get isLocked {
    if (lockedUntil == null) return false;
    return DateTime.now().isBefore(lockedUntil!);
  }

  int get remainingLockSeconds {
    if (lockedUntil == null) return 0;
    final diff = lockedUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  SessionState copyWith({
    SessionStatus? status,
    RouterSession? session,
    String? errorMessage,
    int? failedAttempts,
    DateTime? lockedUntil,
    bool clearSession = false,
  }) {
    return SessionState(
      status: status ?? this.status,
      session: clearSession ? null : (session ?? this.session),
      errorMessage: errorMessage,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockedUntil: lockedUntil ?? this.lockedUntil,
    );
  }
}

class SessionController extends StateNotifier<SessionState> {
  final Ref _ref;
  final RoutersRepository _routersRepo;

  SessionController(this._ref, this._routersRepo) : super(const SessionState());

  Future<bool> login({
    required String host,
    required int port,
    required String username,
    required String password,
    bool useSsl = false,
    bool acceptSelfSigned = false,
    bool useRest = false,
    bool rememberMe = true,
    bool cleanDbOnLogin = true,
    bool fastSyncMode = false,
    String? label,
    int? existingConnectionId,
  }) async {
    // 1. Check lock
    if (state.isLocked) {
      state = state.copyWith(
        status: SessionStatus.error,
        errorMessage:
            'تم تجاوز عدد المحاولات المسموح بها. الرجاء الانتظار ${state.remainingLockSeconds} ثانية.',
      );
      return false;
    }

    state =
        state.copyWith(status: SessionStatus.connecting, errorMessage: null);

    try {
      final pinnedSha256 =
          useSsl ? await SecureStorageService.getRouterCertificatePin(host) : null;

      // 2. Connect via RouterOsAdapter
      final adapter = RouterOsAdapter.create(
        host: host,
        port: port,
        username: username,
        password: password,
        useSsl: useSsl,
        acceptSelfSigned: acceptSelfSigned,
        pinnedSha256: pinnedSha256,
        useRest: useRest,
      );

      final isConnected = await adapter.connect();
      if (!isConnected) {
        _handleFailedAttempt(
            'تعذر تسجيل الدخول: تحقق من صحة اسم المستخدم وكلمة المرور وتفعيل المنفذ $port على الراوتر.');
        return false;
      }

      final observedPin = adapter.certificateSha256;
      if (useSsl && acceptSelfSigned && pinnedSha256 == null &&
          observedPin != null) {
        await SecureStorageService.saveRouterCertificatePin(host, observedPin);
      }

      // 3. System resource check & version detection
      final res = await adapter.getSystemResource();
      final versionStr = res['version']?.toString() ?? '6.0';
      final boardName = res['board-name']?.toString() ?? 'MikroTik Router';
      final cpu = res['cpu']?.toString() ?? 'MIPS';

      // Parse major version (6 or 7)
      int majorVer = 6;
      final verMatch = RegExp(r'^(\d+)').firstMatch(versionStr);
      if (verMatch != null) {
        majorVer = int.tryParse(verMatch.group(1)!) ?? 6;
      }

      // 4. Derive user group, exact RouterOS policies, and role safely.
      // Never assume write/admin permissions if policy verification fails.
      UserRole userRole = UserRole.readOnly;
      String userGroupName = 'read';
      Set<String> grantedPolicies = const {'read'};

      try {
        final users =
            await adapter.executeSentence(['/user/print', '?name=$username']);
        if (users.isSuccess && users.data.isNotEmpty) {
          userGroupName =
              (users.data.first['group']?.toString().trim().toLowerCase() ??
                  'read');

          final groups = await adapter
              .executeSentence(['/user/group/print', '?name=$userGroupName']);
          if (groups.isSuccess && groups.data.isNotEmpty) {
            final rawPolicy = groups.data.first['policy']?.toString() ?? '';
            grantedPolicies = RouterSession.parsePolicies(rawPolicy);
            if (grantedPolicies.contains('policy')) {
              userRole = UserRole.admin;
            } else if (grantedPolicies.contains('write')) {
              userRole = UserRole.engineer;
            } else {
              userRole = UserRole.readOnly;
            }
          } else {
            // Group details restricted: infer strictly from known built-in group names
            if (userGroupName == 'full') {
              userRole = UserRole.admin;
              grantedPolicies = const {'read', 'write', 'policy'};
            } else if (userGroupName == 'write') {
              userRole = UserRole.engineer;
              grantedPolicies = const {'read', 'write'};
            } else {
              userRole = UserRole.readOnly;
              grantedPolicies = const {'read'};
            }
          }
        } else {
          // Account cannot even query /user/print -> treat as read-only for safety
          userRole = UserRole.readOnly;
          userGroupName = 'read';
          grantedPolicies = const {'read'};
        }
      } on RouterOsException catch (_) {
        // Role/policy query denied -> keep safe read-only default
        userRole = UserRole.readOnly;
        userGroupName = 'read';
        grantedPolicies = const {'read'};
      }

      // 5. Save or update connection in local database if rememberMe is enabled
      int connectionId = existingConnectionId ?? 0;
      if (existingConnectionId != null) {
        await _routersRepo.updateRouter(
          id: existingConnectionId,
          name: label ?? 'راوتر ($host)',
          ipAddress: host,
          apiPort: port,
          username: username,
          password: password,
          useSsl: useSsl,
          useRestApi: useRest,
        );
        await _routersRepo.setActiveRouter(existingConnectionId);
        connectionId = existingConnectionId;
      } else if (rememberMe) {
        final id = await _routersRepo.addRouter(
          name: (label != null && label.trim().isNotEmpty)
              ? label.trim()
              : 'راوتر ($host)',
          ipAddress: host,
          apiPort: port,
          username: username,
          password: password,
          useSsl: useSsl,
          useRestApi: useRest,
        );
        await _routersRepo.setActiveRouter(id);
        connectionId = id;
      } else {
        await SecureStorageService.saveRouterPassword(0, password);
      }

      // 5.5 Prepare local database & purge stale/old synced rows for this connection
      // (preserves saved routers, templates, batches, prices, payments, and PDF archives).
      if (cleanDbOnLogin) {
        try {
          await _ref
              .read(databaseProvider)
              .prepareAndCleanSyncTablesForLogin(connectionId);
        } catch (_) {}
      }
      _ref.read(fastSyncModeProvider.notifier).state = fastSyncMode;

      final session = RouterSession(
        connectionId: connectionId,
        host: host,
        port: port,
        username: username,
        useSsl: useSsl,
        majorVersion: majorVer,
        versionString: versionStr,
        boardName: boardName,
        cpu: cpu,
        userGroup: userGroupName,
        role: userRole,
        grantedPolicies: grantedPolicies,
        adapter: adapter,
      );

      state = SessionState(
        status: SessionStatus.authenticated,
        session: session,
        failedAttempts: 0,
        lockedUntil: null,
      );

      // Also sync active router in routersControllerProvider
      final allRouters = await _routersRepo.getAllRouters();
      final active =
          allRouters.where((r) => r.id == connectionId).firstOrNull ??
              allRouters.firstOrNull;
      if (active != null) {
        _ref
            .read(routersControllerProvider.notifier)
            .selectActiveRouter(active);
      }

      // Reset cached report & dashboard KPIs so fresh router data is fetched cleanly
      _ref.invalidate(honestReportProvider);
      _ref.invalidate(dashboardKpiProvider);

      return true;
    } on RouterOsException catch (e) {
      _handleFailedAttempt(e.message);
      return false;
    } catch (e) {
      _handleFailedAttempt('حدث خطأ أثناء الاتصال بالراوتر: ${e.toString()}');
      return false;
    }
  }

  /// Launches an interactive Demo Session with realistic simulated RouterOS v7 data.
  Future<bool> loginDemo({bool readOnly = false}) async {
    state =
        state.copyWith(status: SessionStatus.connecting, errorMessage: null);
    try {
      final adapter = DemoRouterOsAdapter();
      await adapter.connect();

      final existingRouters = await _routersRepo.getAllRouters();
      var demoRouter = existingRouters
          .where((r) => r.name.contains('المعاينة التجريبي'))
          .firstOrNull;

      int connectionId;
      if (demoRouter != null) {
        connectionId = demoRouter.id;
        await _routersRepo.setActiveRouter(connectionId);
      } else {
        connectionId = await _routersRepo.addRouter(
          name: 'راوتر المعاينة التجريبي (CCR2004)',
          ipAddress: '192.168.88.1',
          apiPort: 8728,
          username: 'admin',
          password: '',
          useSsl: false,
          useRestApi: false,
        );
        await _routersRepo.setActiveRouter(connectionId);
      }

      try {
        await _ref
            .read(databaseProvider)
            .prepareAndCleanSyncTablesForLogin(connectionId);
      } catch (_) {}

      await _seedDemoDatabaseIfEmpty(connectionId);
      _ref.read(fastSyncModeProvider.notifier).state = false;

      final session = RouterSession(
        connectionId: connectionId,
        host: '192.168.88.1',
        port: 8728,
        username: 'admin',
        useSsl: false,
        majorVersion: 7,
        versionString: '7.18.1 (stable)',
        boardName: 'CCR2004-1G-12S+2XS',
        cpu: 'ARM 64bit',
        userGroup: readOnly ? 'read' : 'full',
        role: readOnly ? UserRole.readOnly : UserRole.admin,
        grantedPolicies: readOnly
            ? const {'read'}
            : const {'read', 'write', 'policy'},
        adapter: adapter,
      );

      state = SessionState(
        status: SessionStatus.authenticated,
        session: session,
        failedAttempts: 0,
        lockedUntil: null,
      );

      final allRouters = await _routersRepo.getAllRouters();
      final active =
          allRouters.where((r) => r.id == connectionId).firstOrNull ??
              allRouters.firstOrNull;
      if (active != null) {
        _ref
            .read(routersControllerProvider.notifier)
            .selectActiveRouter(active);
      }
      return true;
    } catch (e) {
      _handleFailedAttempt('تعذر تشغيل وضع المعاينة: $e');
      return false;
    }
  }

  Future<void> _seedDemoDatabaseIfEmpty(int connectionId) async {
    final db = _ref.read(databaseProvider);
    final existingSales = await (db.select(db.cardSalesTable)
          ..where((t) => t.connectionId.equals(connectionId)))
        .get();
    if (existingSales.isNotEmpty) return;

    final prices = <String, double>{
      '1Hour-200': 200,
      'Daily-500': 500,
      'Weekly-1500': 1500,
      'UM-2GB-300': 300,
      'UM-5GB-500': 500,
      'UM-15GB-1000': 1000,
      'UM-Monthly-3000': 3000,
    };
    for (final entry in prices.entries) {
      await db.into(db.profilePricesTable).insert(
            ProfilePricesTableCompanion.insert(
              connectionId: connectionId,
              profileName: entry.key,
              price: entry.value,
              currency: const Value('YER'),
            ),
            mode: InsertMode.insertOrReplace,
          );
    }

    final sampleVouchers = List.generate(
      24,
      (i) => {
        'username': '${550200 + i}',
        'password': '${100 + i}',
        'profile': 'UM-5GB-500',
        'price': 500.0,
        'validity': '7 أيام',
        'networkName': 'شبكة المنجر الذهبية',
        'serialNumber': 'SN-${(i + 1).toString().padLeft(4, '0')}',
      },
    );

    await db.into(db.voucherBatchesTable).insert(
          VoucherBatchesTableCompanion.insert(
            routerId: connectionId,
            profileName: 'UM-5GB-500',
            quantity: 24,
            codeLength: const Value(6),
            vouchersJson: jsonEncode(sampleVouchers),
            unitPrice: const Value(500),
            totalAmount: const Value(12000),
            systemType: const Value('usermanV7'),
            serialPrefix: const Value('SN-'),
            serialStart: const Value(1),
            serialPadding: const Value(4),
            serialEnd: const Value(24),
            notes: const Value('دفعة كروت يوزرمنجر تجريبية'),
          ),
        );

    final now = DateTime.now();
    final demoSales = [
      ('demo-sale-1', 'usermanager', '550101', 'UM-Monthly-3000', 3000.0, 0),
      ('demo-sale-2', 'usermanager', '550102', 'UM-5GB-500', 500.0, 0),
      ('demo-sale-3', 'hotspot', '77100201', 'Daily-500', 500.0, 0),
      ('demo-sale-4', 'hotspot', '77100202', '1Hour-200', 200.0, 0),
      ('demo-sale-5', 'usermanager', '550105', 'UM-5GB-500', 500.0, 1),
    ];
    for (final s in demoSales) {
      await db.into(db.cardSalesTable).insert(
            CardSalesTableCompanion.insert(
              connectionId: connectionId,
              saleId: '${s.$1}-$connectionId',
              cardType: Value(s.$2),
              username: s.$3,
              profile: s.$4,
              price: Value(s.$5),
              soldAt: Value(now.subtract(Duration(days: s.$6))),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  void _handleFailedAttempt(String message) {
    final newAttempts = state.failedAttempts + 1;
    DateTime? lock;
    String finalMsg = message;

    if (newAttempts >= 5) {
      lock = DateTime.now().add(const Duration(seconds: 30));
      finalMsg =
          '$message\n(تم تجاوز الحد الأقصى للمحاولات؛ تم إيقاف زر الدخول لمدة 30 ثانية).';
    }

    state = state.copyWith(
      status: SessionStatus.error,
      errorMessage: finalMsg,
      failedAttempts: newAttempts,
      lockedUntil: lock,
      clearSession: true,
    );
  }

  Future<void> logout() async {
    try {
      state.session?.dispose();
      state.session?.adapter.disconnect();
    } on Object catch (e) {
      assert(false, 'Disconnect error during logout: $e');
    }

    state = const SessionState(
      status: SessionStatus.unauthenticated,
      session: null,
      errorMessage: null,
    );
    _ref.read(routersControllerProvider.notifier).logout();
  }
}

final sessionControllerProvider =
    StateNotifierProvider<SessionController, SessionState>((ref) {
  final repo = ref.watch(routersRepositoryProvider);
  return SessionController(ref, repo);
});
