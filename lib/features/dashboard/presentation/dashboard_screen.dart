import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/app_exit_service.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/mikrotik_date_parser.dart';
import '../../routers/domain/routers_notifier.dart';
import '../domain/dashboard_notifier.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashState = ref.watch(dashboardControllerProvider);
    final routerState = ref.watch(routersControllerProvider);
    final session = ref.watch(sessionControllerProvider).session;
    final kpiAsync = ref.watch(dashboardKpiProvider);
    final brandPreset = ref.watch(brandPresetProvider);
    final activeRouter = routerState.activeRouter;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          AppExitService.handleDoubleTapBack(context, ref);
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: _buildCleanTopBar(
            context, ref, dashState, session, brandPreset, isDark),
        body: RefreshIndicator(
          color: brandPreset.primary,
          onRefresh: () async {
            await ref
                .read(dashboardControllerProvider.notifier)
                .refreshMetrics();
            ref.invalidate(dashboardKpiProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 106),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Dynamic Gradient Router Hero Card
                    _buildRouterHeroCard(
                      context,
                      ref,
                      dashState,
                      activeRouter,
                      session,
                      brandPreset,
                    ),
                    const SizedBox(height: 12),

                    if (dashState.errorMessage != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.error_outline,
                                size: 18, color: AppColors.danger),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                dashState.errorMessage!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 2. KPI 2x2 Summary Cards
                    _buildKpiSummaryGrid(context, kpiAsync, isDark),
                    const SizedBox(height: 12),

                    // 3. Smart Info / Action Banner (Read-only notice or Quick Bot/Guide)
                    _buildSmartBanner(context, session, isDark),
                    const SizedBox(height: 14),

                    // 4. Section Title: الخدمات
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'الخدمات',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => context.push('/active-users'),
                            icon: const Icon(Icons.wifi_tethering_rounded,
                                size: 15, color: AppColors.addGreen),
                            label: const Text('الأكتف',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.addGreen)),
                          ),
                          const SizedBox(width: 4),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              if (session != null && !session.canPrintVouchers) {
                                _showDenied(context,
                                    RouterActionPermission.printCards);
                                return;
                              }
                              context.push(
                                  '/vouchers/generate?isUserManager=true');
                            },
                            icon: const Icon(Icons.print_rounded, size: 15),
                            label: const Text('طباعة كروت',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 5. 3-Column Services Grid (12 clean pastel-icon cards)
                    _buildServicesGrid(context, ref, session, isDark),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildCleanTopBar(
    BuildContext context,
    WidgetRef ref,
    DashboardState dashState,
    RouterSession? session,
    AppBrandPreset brandPreset,
    bool isDark,
  ) {
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final iconColor = isDark ? Colors.white70 : const Color(0xFF334155);
    final connected = dashState.isConnected || session != null;

    return AppBar(
      backgroundColor: bg,
      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
      elevation: 0.6,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 8,
      title: Row(
        children: [
          // Connection Status Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: (connected ? AppColors.addGreen : AppColors.danger)
                  .withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (connected ? AppColors.addGreen : AppColors.danger)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: connected ? AppColors.addGreen : AppColors.danger,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  connected ? 'متصل' : 'غير متصل',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: connected ? AppColors.addGreen : AppColors.danger,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            flex: 2,
            child: Text(
              session?.username ?? 'admin',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            flex: 3,
            child: Text(
              'MikroManager',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: isDark ? brandPreset.secondary : brandPreset.primary,
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          icon: Icon(
            Icons.palette_outlined,
            size: 19,
            color: isDark ? brandPreset.secondary : brandPreset.primary,
          ),
          tooltip: 'تغيير ألوان التطبيق',
          onPressed: () => _showBrandThemeSheet(context, ref, brandPreset),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          icon: Icon(
            isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            size: 19,
            color: iconColor,
          ),
          tooltip: 'تبديل الوضع الداكن / الفاتح',
          onPressed: () {
            final cur = ref.read(themeModeProvider);
            ref.read(themeModeProvider.notifier).setThemeMode(
                  cur == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
                );
          },
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          icon: const Icon(Icons.logout_rounded,
              size: 19, color: AppColors.danger),
          tooltip: 'تبديل الراوتر / تسجيل الخروج',
          onPressed: () async {
            await ref.read(sessionControllerProvider.notifier).logout();
          },
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          icon: const Icon(Icons.power_settings_new_rounded,
              size: 19, color: AppColors.danger),
          tooltip: 'خروج آمن من التطبيق',
          onPressed: () => AppExitService.confirmAndExit(context, ref),
        ),
        const SizedBox(width: 2),
      ],
    );
  }

  void _showBrandThemeSheet(
    BuildContext context,
    WidgetRef ref,
    AppBrandPreset currentPreset,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final selected = sheetRef.watch(brandPresetProvider);
            final themeMode = sheetRef.watch(themeModeProvider);
            final darkActive = themeMode == ThemeMode.dark;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.palette_rounded, color: selected.primary),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'تخصيص ألوان ومظهر التطبيق',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        SegmentedButton<bool>(
                          style: ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            padding: WidgetStateProperty.all(
                              const EdgeInsets.symmetric(horizontal: 10),
                            ),
                          ),
                          segments: const [
                            ButtonSegment<bool>(
                              value: false,
                              icon: Icon(Icons.light_mode_rounded, size: 16),
                              label: Text('فاتح', style: TextStyle(fontSize: 11)),
                            ),
                            ButtonSegment<bool>(
                              value: true,
                              icon: Icon(Icons.dark_mode_rounded, size: 16),
                              label: Text('داكن', style: TextStyle(fontSize: 11)),
                            ),
                          ],
                          selected: {darkActive},
                          onSelectionChanged: (val) {
                            sheetRef
                                .read(themeModeProvider.notifier)
                                .setThemeMode(
                                  val.first ? ThemeMode.dark : ThemeMode.light,
                                );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: AppBrandPreset.values.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.55,
                      ),
                      itemBuilder: (_, idx) {
                        final preset = AppBrandPreset.values[idx];
                        final isSelected = preset == selected;
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            sheetRef
                                .read(brandPresetProvider.notifier)
                                .setPreset(preset);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: preset.gradientColors,
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? Colors.amberAccent
                                    : Colors.transparent,
                                width: isSelected ? 2.5 : 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: preset.primary.withValues(alpha: 0.25),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (isSelected)
                                  const Icon(Icons.check_circle_rounded,
                                      color: Colors.white, size: 18)
                                else
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.3),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                const SizedBox(height: 5),
                                Text(
                                  preset.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRouterHeroCard(
    BuildContext context,
    WidgetRef ref,
    DashboardState dashState,
    RoutersTableData? activeRouter,
    RouterSession? session,
    AppBrandPreset brandPreset,
  ) {
    final hostIp = session?.host ?? activeRouter?.ipAddress ?? '192.168.88.1';
    final isCloud = hostIp.contains('.sn.mynetname.net');

    double memPercent = 0.35;
    try {
      final free = double.tryParse(
              dashState.freeMemory.replaceAll(RegExp(r'[^0-9.]'), '')) ??
          0;
      final total = double.tryParse(
              dashState.totalMemory.replaceAll(RegExp(r'[^0-9.]'), '')) ??
          1;
      if (total > 0) {
        memPercent = ((total - free) / total).clamp(0.05, 1.0);
      }
    } catch (_) {}

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: brandPreset.gradientColors,
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: brandPreset.primary.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      padding: const EdgeInsets.all(13),
      child: Column(
        children: [
          // Header Strip: Refresh, Cloud/LAN badge, Connected Devices pill, IP
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  ref
                      .read(dashboardControllerProvider.notifier)
                      .refreshMetrics();
                  ref.invalidate(dashboardKpiProvider);
                },
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.refresh_rounded,
                      color: Colors.white, size: 17),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isCloud ? Icons.cloud_rounded : Icons.wifi_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isCloud ? 'كلاود' : 'محلي',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => context.push('/access-points'),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.amberAccent.withValues(alpha: 0.45),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Flexible(
                          child: Text(
                            'الأجهزة المتصلة',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white70, fontSize: 10.5),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${dashState.connectedDevicesCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                hostIp,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 2x3 Glass Metric Pills
          Row(
            children: [
              Expanded(
                child: _glassPill(
                  icon: Icons.verified_outlined,
                  label: 'إصدار الراوتر',
                  value: dashState.version,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _glassPill(
                  icon: Icons.access_time_rounded,
                  label: 'مدة التشغيل',
                  value: dashState.uptime,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: _glassPill(
                  icon: Icons.thermostat_rounded,
                  label: 'الحرارة',
                  value: dashState.temperature,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _glassPill(
                  icon: Icons.memory_rounded,
                  label: 'المعالج',
                  value: dashState.cpuLoad,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => context.push('/active-users'),
                  child: _glassPill(
                    icon: Icons.people_alt_rounded,
                    label: 'المستخدمون النشطون',
                    value: '${dashState.activeUsersCount}',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _glassPill(
                  icon: Icons.sd_storage_rounded,
                  label: 'الذاكرة',
                  value: dashState.freeMemory,
                  progress: memPercent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _glassPill({
    required IconData icon,
    required String label,
    required String value,
    double? progress,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.7,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: Colors.white70),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 3,
                backgroundColor: Colors.white24,
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKpiSummaryGrid(
    BuildContext context,
    AsyncValue<DashboardKpiData> kpiAsync,
    bool isDark,
  ) {
    final kpi = kpiAsync.valueOrNull ?? const DashboardKpiData();
    final numFmt = NumberFormat('#,##0');

    final cards = [
      _kpiCard(
        context: context,
        title: 'مبيعات اليوم',
        value: '${numFmt.format(kpi.todaySalesAmount.round())} ر.ي',
        subtitle: 'كروت اليوم: ${numFmt.format(kpi.todayCardsCount)}',
        icon: Icons.point_of_sale_rounded,
        accent: const Color(0xFF0E6E74),
        isDark: isDark,
        onTap: () => context.go('/reports'),
      ),
      _kpiCard(
        context: context,
        title: 'الكروت المولدة',
        value: numFmt.format(kpi.generatedLast30Days),
        subtitle: 'خلال 30 يوماً • المتبقي: ${numFmt.format(kpi.remainingCardsCount)}',
        icon: Icons.credit_card_rounded,
        accent: const Color(0xFFD97706),
        isDark: isDark,
        onTap: () => context.push('/vouchers/generate?isUserManager=true'),
      ),
      _kpiCard(
        context: context,
        title: 'إجمالي البيع',
        value: '${numFmt.format(kpi.totalSalesAmount.round())} ر.ي',
        subtitle: 'التحصيل: ${numFmt.format(kpi.totalPaymentsAmount.round())} ر.ي',
        icon: Icons.check_circle_rounded,
        accent: AppColors.addGreen,
        isDark: isDark,
        onTap: () => context.go('/reports'),
      ),
      _kpiCard(
        context: context,
        title: 'استهلاك اليوم الدقيق',
        value: MikrotikDateParser.formatGigabytes(kpi.todayBytesUsed),
        subtitle: 'بيانات الجلسات اليومية',
        icon: Icons.data_usage_rounded,
        accent: const Color(0xFF0284C7),
        isDark: isDark,
        onTap: () => context.go('/reports'),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 780 ? 4 : 2;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: cols,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: cols == 4 ? 1.85 : 1.75,
          children: cards,
        );
      },
    );
  }

  Widget _kpiCard({
    required BuildContext context,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required bool isDark,
    VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 19, color: accent),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white70 : AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.white54 : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmartBanner(
      BuildContext context, RouterSession? session, bool isDark) {
    final isReadOnly = session?.isReadOnly == true;
    final bg = isReadOnly
        ? AppColors.warning.withValues(alpha: 0.15)
        : (isDark ? const Color(0xFF292112) : const Color(0xFFFDF6E7));
    final border = isReadOnly
        ? AppColors.warning.withValues(alpha: 0.5)
        : const Color(0xFFD97706).withValues(alpha: 0.35);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFFD97706).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isReadOnly
                  ? Icons.lock_outline_rounded
                  : Icons.campaign_rounded,
              size: 18,
              color: const Color(0xFFB45309),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isReadOnly
                  ? 'حساب قراءة فقط (Read-Only): يمكنك عرض التقارير والمراقبة فقط.'
                  : 'راقب خطوط الشبكة والتنبيهات الفورية عبر بوت تيليجرام وWireGuard.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF451A03),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB47B2B),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () =>
                context.push(isReadOnly ? '/profile' : '/telegram'),
            child: const Text('عرض',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildServicesGrid(
    BuildContext context,
    WidgetRef ref,
    RouterSession? session,
    bool isDark,
  ) {
    final items = [
      _ServiceTileData(
        title: 'نظام اليوزرمنجر',
        icon: Icons.people_alt_rounded,
        color: const Color(0xFF0E6E74),
        onTap: () => context.push('/userman-hub'),
      ),
      _ServiceTileData(
        title: 'نظام الهوتسبوت',
        icon: Icons.wifi_rounded,
        color: const Color(0xFF0D9488),
        onTap: () => context.push('/hotspot'),
      ),
      _ServiceTileData(
        title: 'إدارة المايكروتك',
        icon: Icons.settings_input_component_rounded,
        color: const Color(0xFF2563EB),
        onTap: () => context.push('/interfaces'),
      ),
      _ServiceTileData(
        title: 'تصاميم الكروت',
        icon: Icons.palette_rounded,
        color: const Color(0xFF059669),
        onTap: () {
          if (session != null && !session.canPrintVouchers) {
            _showDenied(context, RouterActionPermission.printCards);
            return;
          }
          context.push('/vouchers/generate?isUserManager=true');
        },
      ),
      _ServiceTileData(
        title: 'نقاط البث والأكسسات',
        icon: Icons.cell_tower_rounded,
        color: const Color(0xFFD97706),
        onTap: () => context.push('/access-points'),
      ),
      _ServiceTileData(
        title: 'موزعين الكروت',
        icon: Icons.storefront_rounded,
        color: const Color(0xFFB45309),
        onTap: () => context.push('/resellers'),
      ),
      _ServiceTileData(
        title: 'الملف الشخصي',
        icon: Icons.person_rounded,
        color: const Color(0xFF0F766E),
        onTap: () => context.push('/profile'),
      ),
      _ServiceTileData(
        title: 'النسخ الاحتياطية',
        icon: Icons.backup_rounded,
        color: const Color(0xFFCA8A04),
        onTap: () => context.push('/backup'),
      ),
      _ServiceTileData(
        title: 'فحص واستعلام كرت',
        icon: Icons.qr_code_scanner_rounded,
        color: const Color(0xFF0284C7),
        onTap: () => context.push('/card-inquiry'),
      ),
      _ServiceTileData(
        title: 'الإرشاد والمساعدة',
        icon: Icons.support_agent_rounded,
        color: const Color(0xFF10B981),
        onTap: () => context.push('/help'),
      ),
      _ServiceTileData(
        title: 'المصروفات',
        icon: Icons.receipt_long_rounded,
        color: const Color(0xFFDC2626),
        onTap: () => context.push('/expenses'),
      ),
      _ServiceTileData(
        title: 'أدوات الشبكة',
        icon: Icons.hub_rounded,
        color: const Color(0xFF7C3AED),
        onTap: () => context.push('/topology'),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 6
            : (constraints.maxWidth >= 600 ? 4 : 3);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: cols >= 4 ? 1.15 : 1.05,
          ),
          itemBuilder: (context, idx) {
            final item = items[idx];
            return InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: item.onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                  boxShadow: [
                    if (!isDark)
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: item.color.withValues(alpha: 0.13),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(item.icon, size: 22, color: item.color),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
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
}

class _ServiceTileData {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ServiceTileData({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}
