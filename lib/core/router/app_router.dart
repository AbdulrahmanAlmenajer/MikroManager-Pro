import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../constants/app_colors.dart';
import '../session/router_session.dart';
import '../session/session_controller.dart';
import 'route_guard.dart';
import '../../features/auth/presentation/router_login_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/dashboard/presentation/interfaces_traffic_screen.dart';
import '../../features/subscribers/presentation/subscribers_screen.dart';
import '../../features/subscribers/presentation/card_inquiry_screen.dart';
import '../../features/vouchers/presentation/pdf_archive_screen.dart';
import '../../features/hotspot/presentation/hotspot_screen.dart';
import '../../features/vouchers/presentation/voucher_generator_screen.dart';
import '../../features/vouchers/presentation/print_preview_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/userman/presentation/userman_screen.dart';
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
        path: '/card-inquiry',
        builder: (context, state) => CardInquiryScreen(
          initialCardName: state.uri.queryParameters['card'],
        ),
      ),
      GoRoute(
        path: '/userman',
        builder: (context, state) => const UsermanScreen(),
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

class MainShellNavigation extends ConsumerWidget {
  final Widget child;
  const MainShellNavigation({super.key, required this.child});

  int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location.startsWith('/dashboard')) return 0;
    if (location.startsWith('/reports')) return 1;
    if (location.startsWith('/settings')) return 2;
    if (location.startsWith('/routers')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedIndex = _calculateSelectedIndex(context);
    final session = ref.watch(sessionControllerProvider).session;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      extendBody: true,
      body: child,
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
                    ),
                    _buildNavItem(
                      context,
                      1,
                      Icons.analytics_rounded,
                      Icons.analytics_outlined,
                      'التقارير',
                      '/reports',
                      selectedIndex == 1,
                    ),
                    // Centered circular (+) add cards button
                    Material(
                      color: const Color(0xFF0E6E74),
                      shape: const CircleBorder(),
                      elevation: 4,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          if (session != null && !session.canAddVouchers) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  RouterSession.deniedMessageFor(
                                      RouterActionPermission.addCards),
                                ),
                                backgroundColor: AppColors.danger,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            return;
                          }
                          context.push('/vouchers/generate?isUserManager=true');
                        },
                        child: const SizedBox(
                          width: 52,
                          height: 52,
                          child: Icon(Icons.add_rounded,
                              color: Colors.white, size: 30),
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
                    ),
                    _buildNavItem(
                      context,
                      3,
                      Icons.router_rounded,
                      Icons.router_outlined,
                      'الراوترات',
                      '/routers',
                      selectedIndex == 3,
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

  Widget _buildNavItem(
    BuildContext context,
    int index,
    IconData activeIcon,
    IconData inactiveIcon,
    String label,
    String route,
    bool isSelected,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor =
        isDark ? AppColors.emeraldLight : const Color(0xFF0E6E74);
    final color = isSelected
        ? activeColor
        : (isDark ? Colors.white60 : AppColors.textSecondary);

    return InkWell(
      onTap: () => context.go(route),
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
