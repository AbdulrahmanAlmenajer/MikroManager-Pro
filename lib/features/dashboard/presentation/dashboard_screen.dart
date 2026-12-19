import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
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
    final kpiAsync = ref.watch(dashboardKpiProvider);
    final activeRouter = routerState.activeRouter;
    final isTablet = MediaQuery.of(context).size.width >= 600;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          AppExitService.handleDoubleTapBack(context, ref);
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: const Text(
            'MikroManager Pro',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث المؤشرات',
              onPressed: () {
                ref
                    .read(dashboardControllerProvider.notifier)
                    .refreshMetrics();
                ref.invalidate(dashboardKpiProvider);
              },
            ),
            IconButton(
              icon: const Icon(Icons.power_settings_new_rounded,
                  color: Colors.white),
              tooltip: 'خروج آمن من التطبيق',
              onPressed: () => AppExitService.confirmAndExit(context, ref),
            ),
          ],
        ),
        body: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            await ref
                .read(dashboardControllerProvider.notifier)
                .refreshMetrics();
            ref.invalidate(dashboardKpiProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                // 1. Compact Emerald Status Card
                _buildCompactEmeraldStatusCard(
                    context, ref, dashState, activeRouter),
                const SizedBox(height: 14),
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
                  const SizedBox(height: 14),
                ],

                // 2. KPI Summary Cards 2x2
                _buildKpiSummaryGrid(context, kpiAsync),
                const SizedBox(height: 12),
                if (ref.watch(sessionControllerProvider).session?.isReadOnly ==
                    true) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 18, color: AppColors.warning),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'حساب MikroTik الحالي بصلاحية قراءة فقط (Read-Only): يمكنك عرض التقارير والمراقبة، ولا يُسمح بإضافة أو طباعة أو تعديل الكروت.',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 8),

                // 3. Section Title: الخدمات
                Row(
                  children: [
                    Icon(
                      Icons.grid_view_rounded,
                      size: 20,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.emeraldLight
                          : AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'الخدمات والعمليات',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Unified Services Grid
                _buildServicesGrid(context, ref, isTablet: isTablet),
                const SizedBox(height: 92),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // 1. Compact Emerald Status Card
  // =========================================================================

  Widget _buildCompactEmeraldStatusCard(
    BuildContext context,
    WidgetRef ref,
    DashboardState dashState,
    RoutersTableData? activeRouter,
  ) {
    final isConnected = dashState.isConnected;
    final isCloud = (activeRouter?.ipAddress ?? '').contains('.sn.mynetname.net');

    // Parse memory percentage for progress bar
    double memPercent = 0.5;
    try {
      final free = double.tryParse(dashState.freeMemory.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
      final total = double.tryParse(dashState.totalMemory.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 1;
      if (total > 0) {
        memPercent = ((total - free) / total).clamp(0.0, 1.0);
      }
    } catch (_) {}

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF0D7A5F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F766E).withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Badge, IP & Connected count, Connection status
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isCloud ? Icons.cloud_outlined : Icons.wifi_outlined,
                      size: 13,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isCloud ? 'سحابي (Cloud)' : 'محلي (LAN)',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${dashState.activeUsersCount} متصل • ${activeRouter?.ipAddress ?? "192.168.88.1"}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isConnected ? const Color(0xFF34D399) : const Color(0xFFF87171),
                  boxShadow: [
                    BoxShadow(
                      color: (isConnected
                              ? const Color(0xFF34D399)
                              : const Color(0xFFF87171))
                          .withValues(alpha: 0.7),
                      blurRadius: 6,
                      spreadRadius: 1.5,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Colors.white24),
          const SizedBox(height: 10),

          // 3 Organized Rows
          // Row 1: RouterOS version & Uptime
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildEmeraldInfoTile(
                title: 'إصدار الراوتر',
                value: dashState.version.isNotEmpty ? 'RouterOS ${dashState.version}' : 'RouterOS',
                icon: Icons.developer_board_rounded,
              ),
              _buildEmeraldInfoTile(
                title: 'مدة التشغيل',
                value: dashState.uptime.isNotEmpty ? dashState.uptime : '-',
                icon: Icons.access_time_rounded,
                alignEnd: true,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Row 2: Router Board Model & CPU Load
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildEmeraldInfoTile(
                title: 'طراز الراوتر',
                value: dashState.boardName.isNotEmpty
                    ? dashState.boardName
                    : 'MikroTik',
                icon: Icons.dns_rounded,
              ),
              _buildEmeraldInfoTile(
                title: 'المعالج (CPU)',
                value: dashState.cpuLoad.isNotEmpty ? dashState.cpuLoad : '0%',
                icon: Icons.memory_rounded,
                alignEnd: true,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Row 3: Active users & RAM
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildEmeraldInfoTile(
                title: 'المستخدمون النشطون',
                value: '${dashState.activeUsersCount} مشترك',
                icon: Icons.people_alt_rounded,
              ),
              _buildEmeraldInfoTile(
                title: 'الذاكرة (RAM)',
                value: dashState.freeMemory.isNotEmpty
                    ? '\u200E${dashState.freeMemory}\u200F متاح'
                    : '-',
                icon: Icons.storage_rounded,
                alignEnd: true,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Thin RAM Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: memPercent,
              minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF34D399)),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildEmeraldInfoTile({
    required String title,
    required String value,
    required IconData icon,
    bool alignEnd = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (!alignEnd) ...[
          Icon(icon, size: 14, color: Colors.white70),
          const SizedBox(width: 4),
        ],
        Column(
          crossAxisAlignment:
              alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 10,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
        if (alignEnd) ...[
          const SizedBox(width: 4),
          Icon(icon, size: 14, color: Colors.white70),
        ],
      ],
    );
  }

  // =========================================================================
  // 2. KPI Summary Cards 2x2
  // =========================================================================

  Widget _buildKpiSummaryGrid(BuildContext context, AsyncValue<DashboardKpiData> kpiAsync) {
    final kpi = kpiAsync.value ?? const DashboardKpiData();

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.2,
      children: [
        _buildKpiCard(
          context,
          title: 'دخل اليوم',
          value: '${kpi.todaySalesAmount.toStringAsFixed(0)} ر.ي',
          subtitle: kpi.todayCardsCount > 0 ? '${kpi.todayCardsCount} كرت' : null,
          icon: Icons.account_balance_wallet_rounded,
          color: AppColors.addGreen,
          onTap: () => context.go('/reports'),
        ),
        _buildKpiCard(
          context,
          title: 'سحب اليوم',
          value: '\u200E${MikrotikDateParser.formatDataSize(kpi.todayBytesUsed)}\u200F',
          icon: Icons.data_usage_rounded,
          color: const Color(0xFF0284C7),
          onTap: () => context.go('/reports'),
        ),
        _buildKpiCard(
          context,
          title: 'الكروت المولدة (30 يوم)',
          value: '${kpi.generatedLast30Days}',
          icon: Icons.layers_rounded,
          color: const Color(0xFF6366F1),
          onTap: () => context.push('/vouchers/generate?isUserManager=true'),
        ),
        _buildKpiCard(
          context,
          title: 'إجمالي المبيعات',
          value: '${kpi.totalSalesAmount.toStringAsFixed(0)} ر.ي',
          icon: Icons.inventory_2_outlined,
          color: const Color(0xFFD97706),
          onTap: () => context.go('/reports'),
        ),
      ],
    );
  }

  Widget _buildKpiCard(
    BuildContext context, {
    required String title,
    required String value,
    String? subtitle,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        theme.textTheme.bodySmall?.color ?? AppColors.textSecondary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? Colors.white12 : AppColors.border,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: secondaryColor,
                      ),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: secondaryColor,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // 3. Unified 3-Column Services Grid
  // =========================================================================

  Widget _buildServicesGrid(
    BuildContext context,
    WidgetRef ref, {
    required bool isTablet,
  }) {
    final session = ref.watch(sessionControllerProvider).session;
    final tasks = [
      _ServiceItem(
        title: 'طباعة كروت',
        icon: Icons.print_rounded,
        color: AppColors.addGreen,
        onTap: () {
          if (session != null && !session.canPrintVouchers) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  RouterSession.deniedMessageFor(
                      RouterActionPermission.printCards),
                ),
                backgroundColor: AppColors.danger,
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }
          context.push('/vouchers/generate?isUserManager=true');
        },
      ),
      _ServiceItem(
        title: 'نظام اليوزرمنجر',
        icon: Icons.manage_accounts_rounded,
        color: const Color(0xFF8B5CF6),
        onTap: () => context.push('/userman'),
      ),
      _ServiceItem(
        title: 'نقاط البث (الأكسسات)',
        icon: Icons.cell_tower_rounded,
        color: const Color(0xFF0D9488),
        onTap: () => context.push('/access-points'),
      ),
      _ServiceItem(
        title: 'فحص واستعلام كرت',
        icon: Icons.qr_code_scanner_rounded,
        color: const Color(0xFF10B981),
        onTap: () => context.push('/card-inquiry'),
      ),
      _ServiceItem(
        title: 'نظام الهوتسبوت (ثانوي)',
        icon: Icons.wifi_tethering_rounded,
        color: const Color(0xFF0284C7),
        onTap: () => context.push('/hotspot'),
      ),
      _ServiceItem(
        title: 'المتصلين الآن',
        icon: Icons.people_alt_rounded,
        color: const Color(0xFF0369A1),
        onTap: () => context.push('/subscribers'),
      ),
      _ServiceItem(
        title: 'أدوات الشبكة والنسخ',
        icon: Icons.hub_rounded,
        color: const Color(0xFFD97706),
        onTap: () => _showMikrotikManagementSheet(context),
      ),
    ];

    final crossAxisCount = isTablet ? 3 : 2;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tasks.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.1,
      ),
      itemBuilder: (context, index) {
        final item = tasks[index];
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final onSurface = theme.colorScheme.onSurface;

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: item.onTap,
            borderRadius: BorderRadius.circular(16),
            child: Ink(
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.white12 : AppColors.border,
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: item.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(item.icon, size: 22, color: item.color),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                          height: 1.2,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: isDark ? Colors.white38 : AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // =========================================================================
  // Mikrotik Management Sub-Sheet
  // =========================================================================

  void _showMikrotikManagementSheet(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: theme.cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'أدوات الشبكة والنسخ المتقدمة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildSheetTile(
                    sheetCtx: ctx,
                    parentCtx: context,
                    icon: Icons.swap_vert_circle_rounded,
                    color: const Color(0xFF6366F1),
                    title: 'حركة المنافذ والترافيك اللحظي',
                    subtitle: 'مراقبة استهلاك المنافذ وسرعات التحميل',
                    route: '/interfaces',
                  ),
                  _buildSheetTile(
                    sheetCtx: ctx,
                    parentCtx: context,
                    icon: Icons.health_and_safety_rounded,
                    color: const Color(0xFF10B981),
                    title: 'فاحص صحة User Manager',
                    subtitle: 'فحص منافذ RADIUS وصلاحيات المالك',
                    route: '/um-diagnostic',
                  ),
                  _buildSheetTile(
                    sheetCtx: ctx,
                    parentCtx: context,
                    icon: Icons.picture_as_pdf_rounded,
                    color: const Color(0xFF2563EB),
                    title: 'أرشيف كروت PDF المحفوظة',
                    subtitle: 'استعراض وإعادة طباعة ملفات الكروت السابقة',
                    route: '/pdf-archive',
                  ),
                  _buildSheetTile(
                    sheetCtx: ctx,
                    parentCtx: context,
                    icon: Icons.backup_rounded,
                    color: const Color(0xFFD97706),
                    title: 'النسخ الاحتياطي للراوتر',
                    subtitle: 'أخذ نسخ احتياطية وتصدير ملفات الإعدادات',
                    route: '/backup',
                  ),
                  _buildSheetTile(
                    sheetCtx: ctx,
                    parentCtx: context,
                    icon: Icons.account_tree_rounded,
                    color: const Color(0xFF0D9488),
                    title: 'مخطط الشبكة التوبولوجي',
                    subtitle: 'خريطة بصرية للراوتر ونقاط الوصول والمتصلين',
                    route: '/topology',
                  ),
                  _buildSheetTile(
                    sheetCtx: ctx,
                    parentCtx: context,
                    icon: Icons.send_rounded,
                    color: const Color(0xFF0284C7),
                    title: 'إشعارات وتنبيهات بوت تليجرام',
                    subtitle: 'إرسال تقارير المبيعات وانقطاعات الراوتر',
                    route: '/telegram',
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSheetTile({
    required BuildContext sheetCtx,
    required BuildContext parentCtx,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String route,
  }) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.14),
        child: Icon(icon, color: color),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
      onTap: () {
        Navigator.pop(sheetCtx);
        parentCtx.push(route);
      },
    );
  }
}

class _ServiceItem {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  _ServiceItem({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}
