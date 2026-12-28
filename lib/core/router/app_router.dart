import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../constants/app_colors.dart';
import '../constants/theme_provider.dart';
import '../session/router_session.dart';
import '../session/session_controller.dart';
import 'route_guard.dart';
import '../../features/auth/presentation/router_login_screen.dart';
import '../../features/dashboard/domain/dashboard_notifier.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/dashboard/presentation/interfaces_traffic_screen.dart';
import '../../features/subscribers/presentation/subscribers_screen.dart';
import '../../features/subscribers/presentation/card_inquiry_screen.dart';
import '../../features/vouchers/presentation/pdf_archive_screen.dart';
import '../../features/hotspot/presentation/hotspot_screen.dart';
import '../../features/hotspot/presentation/active_users_screen.dart';
import '../../features/vouchers/presentation/voucher_generator_screen.dart';
import '../../features/vouchers/presentation/print_preview_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/userman/presentation/userman_screen.dart';
import '../../features/userman/presentation/userman_hub_screen.dart';
import '../../features/userman/presentation/expired_cleanup_wizard_screen.dart';
import '../../features/userman/presentation/um_diagnostic_screen.dart';
import '../../features/routers/presentation/routers_screen.dart';
import '../../features/telegram_bot/presentation/telegram_settings_screen.dart';
import '../../features/access_points/presentation/ap_devices_screen.dart';
import '../../features/backup/presentation/backup_screen.dart';
import '../../features/topology/presentation/network_topology_screen.dart';
import '../../features/settings/presentation/wireguard_helper_screen.dart';
import '../../features/settings/presentation/profile_screen.dart';
import '../../features/settings/presentation/help_guide_screen.dart';
import '../../features/expenses/presentation/expenses_screen.dart';
import '../../features/resellers/presentation/resellers_screen.dart';
import '../../features/hotspot/presentation/hotspot_login_preview_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ref.watch(sessionRefreshNotifierProvider);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final sessionState = ref.read(sessionControllerProvider);
      final isAuthenticated = sessionState.isAuthenticated;
      final isLoggingIn = state.matchedLocation == '/login';

      // لا يُسمح بفتح أي مسار قبل تسجيل الدخول بالراوتر
      if (!isAuthenticated) {
        return isLoggingIn ? null : '/login';
      }

      // إذا تم تسجيل الدخول بنجاح وحاول فتح صفحة الدخول، يتم نقله للرئيسية
      if (isLoggingIn) {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      // شاشة تسجيل الدخول خارج الـ Shell
      GoRoute(
        path: '/login',
        builder: (context, state) => const RouterLoginScreen(),
      ),

      // واجهات شريط التنقل السفلي الرئيسي (4 تبويبات)
      ShellRoute(
        builder: (context, state, child) => MainShellNavigation(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => const ReportsScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: '/routers',
            builder: (context, state) => const RoutersScreen(),
          ),
        ],
      ),

      // مسارات الشاشات الفرعية والخدمات
      GoRoute(
        path: '/vouchers',
        redirect: (context, state) => '/vouchers/generate?isUserManager=true',
      ),
      GoRoute(
        path: '/more',
        redirect: (context, state) => '/dashboard',
      ),
      GoRoute(
        path: '/vouchers/generate',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final isUm = (extra?['isUserManager'] as bool?) ??
              (state.uri.queryParameters['isUserManager'] != 'false');
          final profile = (extra?['profile'] as String?) ??
              state.uri.queryParameters['profile'];
          return VoucherGeneratorScreen(
            initialIsUserManager: isUm,
            initialProfile: profile,
          );
        },
      ),
      GoRoute(
        path: '/subscribers',
        builder: (context, state) => const SubscribersScreen(),
      ),
      GoRoute(
        path: '/hotspot',
        builder: (context, state) => const HotspotScreen(),
      ),
      GoRoute(
        path: '/active-users',
        builder: (context, state) => const ActiveUsersScreen(),
      ),
      GoRoute(
        path: '/card-inquiry',
        builder: (context, state) => CardInquiryScreen(
          initialCardName: state.uri.queryParameters['card'],
        ),
      ),
      GoRoute(
        path: '/userman-hub',
        builder: (context, state) => const UsermanHubScreen(),
      ),
      GoRoute(
        path: '/userman/cleanup',
        builder: (context, state) => const ExpiredCleanupWizardScreen(),
      ),
      GoRoute(
        path: '/userman',
        builder: (context, state) {
          final tab = int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0;
          return UsermanScreen(initialTab: tab);
        },
      ),
      GoRoute(
        path: '/userman/print',
        redirect: (context, state) {
          final profile = state.uri.queryParameters['profile'] ?? '';
          return '/vouchers/generate?isUserManager=true&profile=$profile';
        },
      ),
      GoRoute(
        path: '/um-diagnostic',
        builder: (context, state) => const UmDiagnosticScreen(),
      ),
      GoRoute(
        path: '/print-preview',
        builder: (context, state) => const PrintPreviewScreen(),
      ),
      GoRoute(
        path: '/telegram',
        builder: (context, state) => const TelegramSettingsScreen(),
      ),
      GoRoute(
        path: '/interfaces',
        builder: (context, state) => const InterfacesTrafficScreen(),
      ),
      GoRoute(
        path: '/access-points',
        builder: (context, state) => const ApDevicesScreen(),
      ),
      GoRoute(
        path: '/topology',
        builder: (context, state) => const NetworkTopologyScreen(),
      ),
      GoRoute(
        path: '/backup',
        builder: (context, state) => const BackupScreen(),
      ),
      GoRoute(
        path: '/wireguard',
        builder: (context, state) => const WireguardHelperScreen(),
      ),
      GoRoute(
        path: '/hotspot-preview',
        builder: (context, state) => const HotspotLoginPreviewScreen(),
      ),
      GoRoute(
        path: '/templates',
        redirect: (context, state) => '/vouchers/generate?isUserManager=true',
      ),
      GoRoute(
        path: '/template-editor',
        redirect: (context, state) => '/vouchers/generate?isUserManager=true',
      ),
      GoRoute(
        path: '/pdf-archive',
        builder: (context, state) => const PdfArchiveScreen(),
      ),
      GoRoute(
        path: '/expenses',
        builder: (context, state) => const ExpensesScreen(),
      ),
      GoRoute(
        path: '/resellers',
        builder: (context, state) => const ResellersScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/help',
        builder: (context, state) => const HelpGuideScreen(),
      ),
    ],
  );
});

class MainShellNavigation extends ConsumerStatefulWidget {
  final Widget child;
  const MainShellNavigation({super.key, required this.child});

  @override
  ConsumerState<MainShellNavigation> createState() =>
      _MainShellNavigationState();
}

class _MainShellNavigationState extends ConsumerState<MainShellNavigation> {
  bool _quickMenuOpen = false;

  int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location.startsWith('/dashboard')) return 0;
    if (location.startsWith('/reports')) return 1;
    if (location.startsWith('/settings')) return 2;
    if (location.startsWith('/routers')) return 3;
    return 0;
  }

  void _closeQuickMenu() {
    if (_quickMenuOpen) {
      setState(() => _quickMenuOpen = false);
    }
  }

  void _showDenied(BuildContext context, RouterActionPermission perm) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(RouterSession.deniedMessageFor(perm)),
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = _calculateSelectedIndex(context);
    final session = ref.watch(sessionControllerProvider).session;
    final brandPreset = ref.watch(brandPresetProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryAccent = isDark ? brandPreset.secondary : brandPreset.primary;

    // Live router disconnect notification across all tabs
    ref.listen<DashboardState>(dashboardControllerProvider, (prev, next) {
      if (prev != null && prev.isConnected && !next.isConnected) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.wifi_off_rounded, color: Colors.white, size: 19),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'انقطع الاتصال بالراوتر — يرجى التحقق من الشبكة أو إعادة الاتصال.',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 5),
              action: SnackBarAction(
                label: 'إعادة المحاولة',
                textColor: Colors.white,
                onPressed: () => ref
                    .read(dashboardControllerProvider.notifier)
                    .refreshMetrics(),
              ),
            ),
          );
      }
    });

    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          widget.child,
          if (_quickMenuOpen) ...[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeQuickMenu,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.28),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 92,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Material(
                    elevation: 14,
                    borderRadius: BorderRadius.circular(22),
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Primary full-width action: إضافة كروت
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: brandPreset.primary,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () {
                                _closeQuickMenu();
                                if (session != null &&
                                    !session.canAddVouchers) {
                                  _showDenied(
                                      context, RouterActionPermission.addCards);
                                  return;
                                }
                                context.push(
                                    '/vouchers/generate?isUserManager=true');
                              },
                              icon: const Icon(Icons.add_card_rounded, size: 20),
                              label: const Text(
                                'إضافة كروت جديدة',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          // 2x2 quick shortcuts matching operator workflow
                          Row(
                            children: [
                              Expanded(
                                child: _quickShortcutTile(
                                  context: context,
                                  icon: Icons.credit_card_rounded,
                                  label: 'إدارة الكروت',
                                  color: brandPreset.primary,
                                  isDark: isDark,
                                  onTap: () {
                                    _closeQuickMenu();
                                    context.push('/userman');
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _quickShortcutTile(
                                  context: context,
                                  icon: Icons.inventory_2_rounded,
                                  label: 'إدارة الباقات',
                                  color: const Color(0xFF0D9488),
                                  isDark: isDark,
                                  onTap: () {
                                    _closeQuickMenu();
                                    context.push('/userman?tab=1');
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _quickShortcutTile(
                                  context: context,
                                  icon: Icons.palette_rounded,
                                  label: 'تصاميم الكروت',
                                  color: const Color(0xFF059669),
                                  isDark: isDark,
                                  onTap: () {
                                    _closeQuickMenu();
                                    if (session != null &&
                                        !session.canPrintVouchers) {
                                      _showDenied(context,
                                          RouterActionPermission.printCards);
                                      return;
                                    }
                                    context.push(
                                        '/vouchers/generate?isUserManager=true');
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _quickShortcutTile(
                                  context: context,
                                  icon: Icons.picture_as_pdf_rounded,
                                  label: 'تقارير الدفعات',
                                  color: const Color(0xFFD97706),
                                  isDark: isDark,
                                  onTap: () {
                                    _closeQuickMenu();
                                    context.push('/pdf-archive');
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.09),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildNavItem(
                      context,
                      0,
                      Icons.home_rounded,
                      Icons.home_outlined,
                      'الرئيسية',
                      '/dashboard',
                      selectedIndex == 0,
                      primaryAccent,
                    ),
                    _buildNavItem(
                      context,
                      1,
                      Icons.analytics_rounded,
                      Icons.analytics_outlined,
                      'التقارير',
                      '/reports',
                      selectedIndex == 1,
                      primaryAccent,
                    ),
                    // Centered circular (+) quick action menu toggle
                    Material(
                      color: _quickMenuOpen
                          ? (isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFF1E293B))
                          : brandPreset.primary,
                      shape: const CircleBorder(),
                      elevation: 5,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          setState(() => _quickMenuOpen = !_quickMenuOpen);
                        },
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: AnimatedRotation(
                            turns: _quickMenuOpen ? 0.125 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: const Icon(Icons.add_rounded,
                                color: Colors.white, size: 30),
                          ),
                        ),
                      ),
                    ),
                    _buildNavItem(
                      context,
                      2,
                      Icons.settings_rounded,
                      Icons.settings_outlined,
                      'الإعدادات',
                      '/settings',
                      selectedIndex == 2,
                      primaryAccent,
                    ),
                    _buildNavItem(
                      context,
                      3,
                      Icons.router_rounded,
                      Icons.router_outlined,
                      'الراوترات',
                      '/routers',
                      selectedIndex == 3,
                      primaryAccent,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _quickShortcutTile({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF0F172A)
              : color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: color.withValues(alpha: isDark ? 0.35 : 0.20),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    int index,
    IconData activeIcon,
    IconData inactiveIcon,
    String label,
    String route,
    bool isSelected,
    Color activeColor,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isSelected
        ? activeColor
        : (isDark ? Colors.white60 : AppColors.textSecondary);

    return InkWell(
      onTap: () {
        _closeQuickMenu();
        context.go(route);
      },
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: isDark ? 0.16 : 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isSelected ? activeIcon : inactiveIcon, color: color, size: 21),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: color,
              ),
            ),
            if (isSelected)
              Container(
                margin: const EdgeInsets.only(top: 2),
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: activeColor,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
