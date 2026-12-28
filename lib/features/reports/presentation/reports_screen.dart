import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/database/app_database.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/excel_export_helper.dart';
import '../../../core/utils/pdf_generator_helper.dart';
import '../../../core/widgets/operation_progress_overlay.dart';
import '../../../core/utils/mikrotik_date_parser.dart';
import '../data/reports_repository.dart';
import '../domain/reports_notifier.dart';

const _reportPdfNavy = PdfColor.fromInt(0xFF17365D);
const _reportPdfPaleBlue = PdfColor.fromInt(0xFFF0F6FC);

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  static const int _pageSize = 50;
  int _currentPage = 0;
  bool _tableViewMode = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final honestReportAsync = ref.watch(honestReportProvider);
    final periodReportAsync = ref.watch(periodUsageReportProvider);
    final paymentsAsync = ref.watch(paymentsListProvider);
    final auditLogsAsync = ref.watch(auditLogsProvider);
    final progressState = ref.watch(reportsProgressProvider);
    final reportWarnings = ref.watch(reportsWarningsProvider);

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          ref.read(reportsCancellationTokenProvider)?.cancel();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 12,
          title: const Text(
            'تقارير اليوزر منجر والمبيعات',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
          ),
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: const [
              Tab(
                icon: Icon(Icons.bar_chart_rounded, size: 20),
                text: 'الاستخدام والبث',
              ),
              Tab(
                icon: Icon(Icons.account_balance_wallet_outlined, size: 20),
                text: 'التحصيل والأسعار',
              ),
              Tab(
                icon: Icon(Icons.history_edu_outlined, size: 20),
                text: 'سجل العمليات',
              ),
            ],
          ),
          actions: [
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(5),
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
              tooltip: 'تصدير PDF للتقرير المحدد',
              onPressed: () {
                periodReportAsync.whenData(
                  (rep) => _exportFilteredPdfReport(context, rep),
                );
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(5),
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              icon: const Icon(Icons.grid_on_rounded, size: 20),
              tooltip: 'تصدير Excel (.xlsx) للتقرير المحدد',
              onPressed: () {
                periodReportAsync.whenData(
                  (rep) => _exportFilteredExcelReport(
                    context,
                    rep,
                    paymentsAsync.valueOrNull ?? const [],
                  ),
                );
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(5),
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              icon: const Icon(Icons.table_chart_outlined, size: 20),
              tooltip: 'تصدير CSV للتقرير المحدد',
              onPressed: () {
                periodReportAsync.whenData(
                  (rep) => _exportFilteredCsvReport(context, rep),
                );
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(5),
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              icon: const Icon(Icons.refresh_rounded, size: 20),
              tooltip: 'تحديث من الراوتر واكتشاف نقاط البث',
              onPressed: () {
                ref.invalidate(honestReportProvider);
                ref.invalidate(paymentsListProvider);
                ref.invalidate(auditLogsProvider);
                ref.invalidate(profilePricesListProvider);
              },
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Stack(
          children: [
            Column(
              children: [
                if (reportWarnings.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      'التقرير جزئي: ${reportWarnings.join(' ')}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildUsageReportTab(honestReportAsync, periodReportAsync),
                      _buildFinancialsAndPricesTab(
                          honestReportAsync, paymentsAsync),
                      _buildAuditLogsTab(auditLogsAsync),
                    ],
                  ),
                ),
              ],
            ),
            if (progressState != null)
              Positioned.fill(
                child: OperationProgressOverlay(
                  title: progressState.stageTitle.isNotEmpty
                      ? progressState.stageTitle
                      : 'بدأت مزامنة البيانات في الخلفية.',
                  subtitle: progressState.detailText ?? 'جارِ تجهيز البيانات...',
                  hint:
                      'يرجى الانتظار وعدم إغلاق التطبيق حتى تنتهي مزامنة التقارير.',
                  progress: progressState.progressPercent,
                  cancelLabel: 'إيقاف المزامنة',
                  onCancel: () {
                    ref.read(reportsCancellationTokenProvider)?.cancel();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // Tab 1: User Manager Usage, Period Filters, Broadcast Points (APs) & GB
  // =========================================================================

  Widget _buildUsageReportTab(
    AsyncValue<HonestReportData> honestAsync,
    AsyncValue<PeriodUsageReport> periodAsync,
  ) {
    final progressState = ref.watch(reportsProgressProvider);
    final numFmt = NumberFormat('#,##0');

    return honestAsync.when(
      loading: () => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: OperationProgressCard(
            title: progressState?.stageTitle ??
                'بدأت مزامنة البيانات في الخلفية.',
            subtitle: progressState?.detailText ??
                'جاري تحليل جلسات اليوزر منجر والأجهزة والفيلانات...',
            progress: progressState?.progressPercent,
            cancelLabel: 'إيقاف المزامنة',
            onCancel: () =>
                ref.read(reportsCancellationTokenProvider)?.cancel(),
          ),
        ),
      ),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline,
                  size: 48, color: AppColors.danger),
              const SizedBox(height: 12),
              Text('تعذر تحميل التقرير: $e', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => ref.invalidate(honestReportProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
      data: (honest) {
        if (periodAsync.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline,
                      size: 48, color: AppColors.danger),
                  const SizedBox(height: 12),
                  Text('تعذر معالجة بيانات الفترة: ${periodAsync.error}',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => ref.invalidate(honestReportProvider),
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }
        final periodReport = periodAsync.valueOrNull;
        if (periodReport == null) {
          return const Center(child: CircularProgressIndicator());
        }

        final selectedViewMode = ref.watch(reportViewModeProvider);
        final selectedPeriod = ref.watch(reportPeriodProvider);
        final customStart = ref.watch(reportCustomStartProvider);
        final customEnd = ref.watch(reportCustomEndProvider);
        final apFilter = ref.watch(reportApFilterProvider);
        final systemFilter = ref.watch(reportSystemFilterProvider);
        final searchQuery = ref.watch(reportSearchQueryProvider);
        final syncMeta = ref.watch(reportsSyncMetaProvider);
        final brandPreset = ref.watch(brandPresetProvider);

        // Compute unfiltered list for this period to discover all available AP / VLAN names in dropdown
        final allForPeriod = ReportsRepository.buildPeriodUsageReport(
          observations: honest.allObservations,
          profilePrices: honest.profilePrices,
          activeUsernames: honest.activeUsernames,
          period: selectedPeriod,
          customStart: customStart,
          customEnd: customEnd,
          systemFilter: systemFilter,
          apFilter: null,
        );

        final viewDataset = ReportsRepository.buildViewDataset(
          honest: honest,
          periodReport: periodReport,
          viewMode: selectedViewMode,
          systemFilter: systemFilter,
          apFilter: apFilter,
          searchQuery: searchQuery,
        );

        final apNames = {
          ...allForPeriod.byAccessPoint.map((a) => a.apName),
          ...viewDataset.byDevice.map((d) => d.apName),
        }.toList();

        final profileTotals =
            <String, ({int count, double sales, int bytes})>{};
        for (final item in periodReport.items) {
          final current =
              profileTotals[item.profile] ?? (count: 0, sales: 0.0, bytes: 0);
          profileTotals[item.profile] = (
            count: current.count + 1,
            sales: current.sales + item.price,
            bytes: current.bytes + item.totalBytes,
          );
        }
        final sortedProfileTotals = profileTotals.entries.toList()
          ..sort((a, b) => b.value.sales.compareTo(a.value.sales));

        final groupTimelineByMonth = periodReport.startDate == null ||
            periodReport.endDate == null ||
            periodReport.endDate!.difference(periodReport.startDate!).inDays >
                62;
        final timelineTotals = <DateTime, ({int count, double sales})>{};
        for (final item in periodReport.items) {
          final date = groupTimelineByMonth
              ? DateTime(item.usedAt.year, item.usedAt.month)
              : DateTime(item.usedAt.year, item.usedAt.month, item.usedAt.day);
          final current = timelineTotals[date] ?? (count: 0, sales: 0.0);
          timelineTotals[date] = (
            count: current.count + 1,
            sales: current.sales + item.price,
          );
        }
        final sortedTimeline = timelineTotals.entries.toList()
          ..sort((a, b) => b.key.compareTo(a.key));

        final displayedItems = viewDataset.rows;
        final totalPages = displayedItems.isEmpty
            ? 1
            : ((displayedItems.length - 1) ~/ _pageSize) + 1;
        final safePage = _currentPage.clamp(0, totalPages - 1);
        final pageStart = safePage * _pageSize;
        final pageEnd = (pageStart + _pageSize).clamp(0, displayedItems.length);
        final pageRows = displayedItems.isEmpty
            ? const <CardUsageReportItem>[]
            : displayedItems.sublist(pageStart, pageEnd);

        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final headerTeal = brandPreset.primary;

        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            ref.invalidate(honestReportProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 92),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                // Unpriced Profiles Warning Banner
                if (honest.stock.unpricedProfiles.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.6)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: AppColors.warning, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'فئات غير مسعرة: ${honest.stock.unpricedProfiles.join("، ")}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _tabController.animateTo(1),
                          child: const Text('تسعير'),
                        ),
                      ],
                    ),
                  ),

                // 1. Dual Dropdown Selectors (Report Type + Period) & System Filter
                _buildReportDropdownsBar(
                  selectedViewMode: selectedViewMode,
                  selectedPeriod: selectedPeriod,
                  customStart: customStart,
                  customEnd: customEnd,
                  accentColor: headerTeal,
                ),
                const SizedBox(height: 8),
                _buildPeriodAndSystemBar(
                  selectedPeriod: selectedPeriod,
                  systemFilter: systemFilter,
                  customStart: customStart,
                  customEnd: customEnd,
                ),
                const SizedBox(height: 10),

                // 2. Search & Access Point / Hotspot VLAN Filter Row
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'بحث: كرت، تسلسلي، فيلان، IP، ماك...',
                          prefixIcon: const Icon(Icons.search, size: 19),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 17),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    ref
                                        .read(
                                            reportSearchQueryProvider.notifier)
                                        .state = '';
                                    setState(() => _currentPage = 0);
                                  },
                                )
                              : null,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 10),
                        ),
                        onChanged: (v) {
                          ref.read(reportSearchQueryProvider.notifier).state =
                              v.trim();
                          setState(() => _currentPage = 0);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String?>(
                        initialValue:
                            (apFilter != null && apNames.contains(apFilter))
                                ? apFilter
                                : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'الجهاز / الفيلان',
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('كل الأجهزة / الفيلانات',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12)),
                          ),
                          ...apNames.map(
                            (name) => DropdownMenuItem<String?>(
                              value: name,
                              child: Text(name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          ref.read(reportApFilterProvider.notifier).state = val;
                          setState(() => _currentPage = 0);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 3. Verified Financial & Usage Summary Cards (2x2 on phone, 4-col on desktop)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 680;
                    final cards = [
                      _buildStatCard(
                        'إجمالي المبلغ',
                        '${numFmt.format(viewDataset.totalRevenue.round())} ر.ي',
                        selectedViewMode.labelArabic,
                        Icons.payments_rounded,
                        AppColors.addGreen,
                      ),
                      _buildStatCard(
                        'إجمالي السحب',
                        '\u200E${MikrotikDateParser.formatDataSize(viewDataset.totalBytes)}\u200F',
                        _periodTitle(selectedPeriod, customStart, customEnd),
                        Icons.data_usage_rounded,
                        const Color(0xFF0284C7),
                      ),
                      _buildStatCard(
                        'عدد الكروت / المستخدمين',
                        '${numFmt.format(displayedItems.length)} كرت',
                        'المتصلون الآن: ${numFmt.format(honest.activeUsernames.length)}',
                        Icons.confirmation_number_rounded,
                        headerTeal,
                      ),
                      _buildStatCard(
                        'الأجهزة / الفيلانات',
                        '${numFmt.format(viewDataset.byDevice.length)} جهاز',
                        'التحصيل: ${numFmt.format(honest.payments.totalPayments.round())} ر.ي',
                        Icons.cell_tower_rounded,
                        const Color(0xFFD97706),
                      ),
                    ];
                    return GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: isWide ? 4 : 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: isWide ? 1.55 : 1.7,
                      children: cards,
                    );
                  },
                ),
                const SizedBox(height: 12),

                // 3.5 Top Active Device / Hotspot VLAN Highlight + Full Breakdown Table
                if (viewDataset.byDevice.isNotEmpty) ...[
                  _buildDevicesVlanReportSection(
                    byDevice: viewDataset.byDevice,
                    topDevice: viewDataset.topDevice,
                    apFilter: apFilter,
                    headerTeal: headerTeal,
                    isDark: isDark,
                    numFmt: numFmt,
                  ),
                  const SizedBox(height: 12),
                ],

                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          size: 16, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          [
                            if (syncMeta != null)
                              'المزامنة: ${numFmt.format(syncMeta.usersCount)} كرت • ${numFmt.format(syncMeta.sessionsCount)} جلسة',
                            if (periodReport.undatedItems.isNotEmpty)
                              'توجد ${numFmt.format(periodReport.undatedItems.length)} بطاقة بدون تاريخ جلسة من الراوتر لم تُحسب ضمن هذه الفترة'
                            else
                              'الأرقام محسوبة من جلسات وبيانات الراوتر الفعلية للفترة المحددة',
                          ].join(' • '),
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.textTheme.bodySmall?.color ??
                                AppColors.textSecondary,
                          ),
                        ),
                      ),
                      if (periodReport.undatedItems.isNotEmpty &&
                          selectedPeriod != ReportPeriodFilter.all)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            ref.read(reportPeriodProvider.notifier).state =
                                ReportPeriodFilter.all;
                            setState(() => _currentPage = 0);
                          },
                          child: const Text(
                            'عرض الكل',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 4. Compact Stock Overview Strip
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          isDark ? const Color(0xFF1E293B) : AppColors.border,
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      _buildMiniStockBadge('جاهز بالراوتر',
                          '${honest.stock.unusedCards}', AppColors.addGreen),
                      _buildMiniStockBadge(
                          'متصل نشط',
                          '${honest.stock.activeCards}',
                          const Color(0xFF0284C7)),
                      _buildMiniStockBadge(
                          'منتهي',
                          '${honest.stock.expiredCards}',
                          AppColors.textSecondary),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (sortedTimeline.isNotEmpty) ...[
                  Text(
                    groupTimelineByMonth
                        ? 'ملخص المبيعات الشهري'
                        : 'ملخص المبيعات اليومي',
                    style: TextStyle(
                      color: isDark ? Colors.white : AppColors.navyPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final entry in sortedTimeline)
                          ListTile(
                            dense: true,
                            leading: Icon(
                              groupTimelineByMonth
                                  ? Icons.calendar_view_month
                                  : Icons.calendar_today,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            title: Text(
                              groupTimelineByMonth
                                  ? DateFormat('yyyy/MM').format(entry.key)
                                  : DateFormat('yyyy/MM/dd').format(entry.key),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text('${entry.value.count} بطاقة'),
                            trailing: Text(
                              '${entry.value.sales.toStringAsFixed(0)} ر.ي',
                              style: const TextStyle(
                                color: AppColors.addGreen,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                if (sortedProfileTotals.isNotEmpty) ...[
                  Text(
                    'المبيعات حسب الباقة',
                    style: TextStyle(
                      color: isDark ? Colors.white : AppColors.navyPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < sortedProfileTotals.length; i++)
                          ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor:
                                  AppColors.primary.withValues(alpha: 0.1),
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(
                              sortedProfileTotals[i].key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${sortedProfileTotals[i].value.count} بطاقة • ${MikrotikDateParser.formatGigabytes(sortedProfileTotals[i].value.bytes)} بيانات مسجلة',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Text(
                              '${sortedProfileTotals[i].value.sales.toStringAsFixed(0)} ر.ي',
                              style: const TextStyle(
                                color: AppColors.addGreen,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 5. Breakdown by Broadcast Point (نقاط البث)
                if (allForPeriod.byAccessPoint.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.cell_tower_rounded,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 6),
                          Text(
                            'تقرير نقاط البث (${allForPeriod.byAccessPoint.length})',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ],
                      ),
                      if (apFilter != null)
                        TextButton(
                          onPressed: () {
                            ref.read(reportApFilterProvider.notifier).state =
                                null;
                          },
                          child: const Text('إظهار الكل',
                              style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: allForPeriod.byAccessPoint.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final ap = allForPeriod.byAccessPoint[idx];
                        final isSelected = apFilter == ap.apName;
                        return InkWell(
                          onTap: () {
                            ref.read(reportApFilterProvider.notifier).state =
                                isSelected ? null : ap.apName;
                            setState(() => _currentPage = 0);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 165,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.primary.withValues(alpha: 0.12)
                                  : (isDark
                                      ? const Color(0xFF0F172A)
                                      : Colors.white),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : (isDark
                                        ? const Color(0xFF334155)
                                        : AppColors.border),
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.wifi_tethering,
                                      size: 14,
                                      color: isSelected
                                          ? AppColors.primary
                                          : AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        ap.apName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '${ap.cardsCount} كرت • ${ap.totalSales.toStringAsFixed(0)} ر.ي',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.addGreen,
                                  ),
                                ),
                                Text(
                                  'بيانات مسجلة: ${ap.formattedGb}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: Color(0xFF0284C7),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 6. Detailed Cards / Sessions Table (Teal Header like reference) or Cards View
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${selectedViewMode.labelArabic} (${numFmt.format(displayedItems.length)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        padding: WidgetStateProperty.all(
                          const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      segments: const [
                        ButtonSegment<bool>(
                          value: true,
                          icon: Icon(Icons.table_rows_rounded, size: 15),
                          label: Text('جدول', style: TextStyle(fontSize: 11)),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          icon: Icon(Icons.view_agenda_outlined, size: 15),
                          label: Text('بطاقات', style: TextStyle(fontSize: 11)),
                        ),
                      ],
                      selected: {_tableViewMode},
                      onSelectionChanged: (v) =>
                          setState(() => _tableViewMode = v.first),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                if (displayedItems.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 32, horizontal: 16),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 48,
                              color: AppColors.textSecondary
                                  .withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'لا توجد بيانات مطابقة للفترة أو الفلتر المحدد.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_tableViewMode)
                  _buildTealReportDataTable(
                    rows: pageRows,
                    headerColor: headerTeal,
                    isDark: isDark,
                    numFmt: numFmt,
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: pageRows.length,
                    itemBuilder: (context, idx) {
                      final item = pageRows[idx];
                      return _buildUsedCardTile(item, isDark);
                    },
                  ),

                // Paginated Navigation Footer (50 rows per page)
                if (displayedItems.length > _pageSize)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact),
                            onPressed: safePage > 0
                                ? () =>
                                    setState(() => _currentPage = safePage - 1)
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded,
                                size: 18),
                            label: const Text('السابق',
                                style: TextStyle(fontSize: 12)),
                          ),
                          Text(
                            '${safePage + 1} / $totalPages  •  (${pageStart + 1}-$pageEnd من ${displayedItems.length})',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact),
                            onPressed: safePage < totalPages - 1
                                ? () =>
                                    setState(() => _currentPage = safePage + 1)
                                : null,
                            icon: const Icon(Icons.chevron_left_rounded,
                                size: 18),
                            label: const Text('التالي',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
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

  Widget _buildReportDropdownsBar({
    required ReportViewMode selectedViewMode,
    required ReportPeriodFilter selectedPeriod,
    required DateTime? customStart,
    required DateTime? customEnd,
    required Color accentColor,
  }) {
    final periodItems = <(ReportPeriodFilter, String)>[
      (ReportPeriodFilter.today, 'اليوم'),
      (ReportPeriodFilter.yesterday, 'أمس'),
      (ReportPeriodFilter.thisWeek, 'هذا الأسبوع'),
      (ReportPeriodFilter.thisMonth, 'هذا الشهر'),
      (ReportPeriodFilter.lastMonth, 'الشهر الماضي'),
      (ReportPeriodFilter.thisYear, 'هذه السنة'),
      (ReportPeriodFilter.customRange, 'من تاريخ إلى تاريخ'),
      (ReportPeriodFilter.all, 'الكل'),
    ];
    final currentPeriod = periodItems.any((e) => e.$1 == selectedPeriod)
        ? selectedPeriod
        : ReportPeriodFilter.customRange;

    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<ReportViewMode>(
            initialValue: selectedViewMode,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'نوع التقرير',
              prefixIcon: Icon(Icons.assessment_outlined,
                  size: 16, color: accentColor),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 30, minHeight: 30),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            ),
            items: ReportViewMode.values
                .map(
                  (m) => DropdownMenuItem(
                    value: m,
                    child: Text(
                      m.labelArabic,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val == null) return;
              ref.read(reportViewModeProvider.notifier).state = val;
              setState(() => _currentPage = 0);
              if (val == ReportViewMode.salesPayments) {
                _tabController.animateTo(1);
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonFormField<ReportPeriodFilter>(
            initialValue: currentPeriod,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'الفترة الزمنية',
              prefixIcon: Icon(Icons.date_range_rounded,
                  size: 16, color: accentColor),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 30, minHeight: 30),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            ),
            items: periodItems
                .map(
                  (e) => DropdownMenuItem(
                    value: e.$1,
                    child: Text(
                      e.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) async {
              if (val == null) return;
              if (val == ReportPeriodFilter.customRange) {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                  initialDateRange: (customStart != null && customEnd != null)
                      ? DateTimeRange(start: customStart, end: customEnd)
                      : DateTimeRange(
                          start:
                              DateTime.now().subtract(const Duration(days: 7)),
                          end: DateTime.now(),
                        ),
                );
                if (picked != null && mounted) {
                  ref.read(reportCustomStartProvider.notifier).state =
                      picked.start;
                  ref.read(reportCustomEndProvider.notifier).state = picked.end;
                  ref.read(reportPeriodProvider.notifier).state =
                      ReportPeriodFilter.customRange;
                  setState(() => _currentPage = 0);
                }
                return;
              }
              ref.read(reportPeriodProvider.notifier).state = val;
              setState(() => _currentPage = 0);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDevicesVlanReportSection({
    required List<ApUsageBreakdown> byDevice,
    required ApUsageBreakdown? topDevice,
    required String? apFilter,
    required Color headerTeal,
    required bool isDark,
    required NumberFormat numFmt,
  }) {
    final totalAllCards =
        byDevice.fold<int>(0, (acc, d) => acc + d.cardsCount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Active Device / Hotspot VLAN Highlight Card
        if (topDevice != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  headerTeal.withValues(alpha: isDark ? 0.28 : 0.12),
                  const Color(0xFFD97706)
                      .withValues(alpha: isDark ? 0.18 : 0.08),
                ],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: headerTeal.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706).withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.emoji_events_rounded,
                      color: Color(0xFFD97706), size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'أكثر جهاز / فيلان شغال',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        topDevice.apName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${numFmt.format(topDevice.cardsCount)} كرت • ${numFmt.format(topDevice.totalSales.round())} ر.ي',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.addGreen,
                      ),
                    ),
                    Text(
                      'السحب: ${MikrotikDateParser.formatDataSize(topDevice.totalBytes)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

        // Devices / Hotspot VLANs Summary Table
        Row(
          children: [
            Icon(Icons.lan_rounded, size: 17, color: headerTeal),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'تقرير الأجهزة والفيلانات / الهوتسبوت (${byDevice.length})',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
            if (apFilter != null)
              TextButton(
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact),
                onPressed: () {
                  ref.read(reportApFilterProvider.notifier).state = null;
                  setState(() => _currentPage = 0);
                },
                child: const Text('إلغاء الفلتر',
                    style: TextStyle(fontSize: 11.5)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(headerTeal),
                headingRowHeight: 40,
                dataRowMinHeight: 38,
                dataRowMaxHeight: 44,
                columnSpacing: 18,
                horizontalMargin: 12,
                columns: const [
                  DataColumn(
                    label: Text('الجهاز / الفيلان (Hotspot)',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  DataColumn(
                    label: Text('الكروت المسجلة',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  DataColumn(
                    label: Text('السحب (MB / GB)',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  DataColumn(
                    label: Text('إجمالي المبلغ',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  DataColumn(
                    label: Text('الحصة',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                ],
                rows: List.generate(byDevice.length, (i) {
                  final d = byDevice[i];
                  final pct = totalAllCards > 0
                      ? ((d.cardsCount / totalAllCards) * 100)
                          .toStringAsFixed(1)
                      : '0.0';
                  final selected = apFilter == d.apName;
                  return DataRow(
                    selected: selected,
                    onSelectChanged: (_) {
                      ref.read(reportApFilterProvider.notifier).state =
                          selected ? null : d.apName;
                      setState(() => _currentPage = 0);
                    },
                    color: WidgetStateProperty.all(
                      selected
                          ? headerTeal.withValues(alpha: 0.14)
                          : (i.isOdd
                              ? (isDark
                                  ? const Color(0xFF1E293B)
                                      .withValues(alpha: 0.45)
                                  : const Color(0xFFF8FAFC))
                              : null),
                    ),
                    cells: [
                      DataCell(Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (i == 0 && d.apName != 'غير محدد')
                            const Padding(
                              padding: EdgeInsetsDirectional.only(end: 4),
                              child: Icon(Icons.star_rounded,
                                  size: 14, color: Color(0xFFD97706)),
                            ),
                          Text(d.apName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 12)),
                        ],
                      )),
                      DataCell(Text('${numFmt.format(d.cardsCount)} كرت',
                          style: const TextStyle(fontSize: 12))),
                      DataCell(Text(
                          MikrotikDateParser.formatDataSize(d.totalBytes),
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0284C7)))),
                      DataCell(Text(
                          '${numFmt.format(d.totalSales.round())} ر.ي',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.addGreen))),
                      DataCell(Text('$pct%',
                          style: const TextStyle(fontSize: 11.5))),
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Rich Teal-Header Data Table matching the reference screenshot with all 11
  /// operator columns (username, serial, VLAN/Hotspot, profile, price, uptime,
  /// remaining time, download+upload, first login date/time, IP, MAC).
  Widget _buildTealReportDataTable({
    required List<CardUsageReportItem> rows,
    required Color headerColor,
    required bool isDark,
    required NumberFormat numFmt,
  }) {
    final dateFmt = DateFormat('yyyy/MM/dd HH:mm');
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(headerColor),
            headingRowHeight: 42,
            dataRowMinHeight: 40,
            dataRowMaxHeight: 46,
            columnSpacing: 16,
            horizontalMargin: 12,
            columns: const [
              DataColumn(
                  label: Text('اسم المستخدم',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('الرقم التسلسلي',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('الجهاز / الفيلان',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('البروفايل',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('السعر',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('الوقت المستخدم',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('الوقت المتبقي',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('التحميل + الرفع',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('أول تسجيل دخول',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('الآيبي (IP)',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              DataColumn(
                  label: Text('الماك (MAC)',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
            ],
            rows: List.generate(rows.length, (i) {
              final r = rows[i];
              final usedDateStr = r.usedAt.millisecondsSinceEpoch > 0
                  ? dateFmt.format(r.usedAt)
                  : '-';
              return DataRow(
                color: WidgetStateProperty.all(
                  i.isOdd
                      ? (isDark
                          ? const Color(0xFF1E293B).withValues(alpha: 0.45)
                          : const Color(0xFFF8FAFC))
                      : null,
                ),
                cells: [
                  DataCell(Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: r.isCurrentlyActive
                              ? AppColors.addGreen
                              : (r.isExpired
                                  ? AppColors.danger
                                  : AppColors.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        r.cardName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ],
                  )),
                  DataCell(Text(r.serialNumber ?? '-',
                      style: const TextStyle(
                          fontSize: 11.5, fontFamily: 'monospace'))),
                  DataCell(Text(r.apName,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600))),
                  DataCell(Text(r.profile,
                      style: const TextStyle(fontSize: 12))),
                  DataCell(Text('${numFmt.format(r.price.round())} ر.ي',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.addGreen))),
                  DataCell(Text(
                      r.uptimeText?.isNotEmpty == true
                          ? r.uptimeText!
                          : '00:00:00',
                      style: const TextStyle(
                          fontSize: 12, fontFamily: 'monospace'))),
                  DataCell(Text(r.remainingTimeText ?? 'غير محدد',
                      style: const TextStyle(
                          fontSize: 12, fontFamily: 'monospace'))),
                  DataCell(Text(
                      MikrotikDateParser.formatDataSize(r.totalBytes),
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0284C7)))),
                  DataCell(Text(usedDateStr,
                      style: const TextStyle(
                          fontSize: 11.5, fontFamily: 'monospace'))),
                  DataCell(Text(r.userIp ?? '-',
                      style: const TextStyle(
                          fontSize: 11.5, fontFamily: 'monospace'))),
                  DataCell(Text(r.userMac ?? '-',
                      style: const TextStyle(
                          fontSize: 11.5, fontFamily: 'monospace'))),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodAndSystemBar({
    required ReportPeriodFilter selectedPeriod,
    required String systemFilter,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final chipBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final onSurface = theme.colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // System selector on a compact single row
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildFilterChip(
                label: 'يوزر منجر (الرئيسي)',
                selected: systemFilter == 'usermanager',
                onTap: () {
                  ref.read(reportSystemFilterProvider.notifier).state =
                      'usermanager';
                  setState(() => _currentPage = 0);
                },
              ),
              const SizedBox(width: 6),
              _buildFilterChip(
                label: 'هوتسبوت',
                selected: systemFilter == 'hotspot',
                onTap: () {
                  ref.read(reportSystemFilterProvider.notifier).state =
                      'hotspot';
                  setState(() => _currentPage = 0);
                },
              ),
              const SizedBox(width: 6),
              _buildFilterChip(
                label: 'الكل',
                selected: systemFilter == 'all',
                onTap: () {
                  ref.read(reportSystemFilterProvider.notifier).state = 'all';
                  setState(() => _currentPage = 0);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Date Period selector chips in a single clean horizontal strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildPeriodChip('اليوم', ReportPeriodFilter.today, selectedPeriod),
              const SizedBox(width: 6),
              _buildPeriodChip(
                  'أمس', ReportPeriodFilter.yesterday, selectedPeriod),
              const SizedBox(width: 6),
              _buildPeriodChip(
                  'هذا الأسبوع', ReportPeriodFilter.thisWeek, selectedPeriod),
              const SizedBox(width: 6),
              _buildPeriodChip(
                  'هذا الشهر', ReportPeriodFilter.thisMonth, selectedPeriod),
              const SizedBox(width: 6),
              _buildPeriodChip(
                  'الشهر الماضي', ReportPeriodFilter.lastMonth, selectedPeriod),
              const SizedBox(width: 6),
              _buildPeriodChip(
                  'هذه السنة', ReportPeriodFilter.thisYear, selectedPeriod),
              const SizedBox(width: 6),
              ActionChip(
                avatar: Icon(
                  Icons.calendar_today,
                  size: 15,
                  color: selectedPeriod == ReportPeriodFilter.customDay
                      ? Colors.white
                      : AppColors.primary,
                ),
                label: Text(
                  selectedPeriod == ReportPeriodFilter.customDay &&
                          customStart != null
                      ? DateFormat('yyyy/MM/dd').format(customStart)
                      : 'تحديد يوم',
                  style: TextStyle(
                    fontSize: 12,
                    color: selectedPeriod == ReportPeriodFilter.customDay
                        ? Colors.white
                        : onSurface,
                    fontWeight: selectedPeriod == ReportPeriodFilter.customDay
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
                backgroundColor:
                    selectedPeriod == ReportPeriodFilter.customDay
                        ? AppColors.primary
                        : chipBg,
                side: BorderSide(
                  color: selectedPeriod == ReportPeriodFilter.customDay
                      ? AppColors.primary
                      : (isDark ? const Color(0xFF334155) : AppColors.border),
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: customStart ?? DateTime.now(),
                    firstDate: DateTime(2022),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null) {
                    ref.read(reportCustomStartProvider.notifier).state = picked;
                    ref.read(reportPeriodProvider.notifier).state =
                        ReportPeriodFilter.customDay;
                    setState(() => _currentPage = 0);
                  }
                },
              ),
              const SizedBox(width: 6),
              ActionChip(
                avatar: Icon(
                  Icons.date_range,
                  size: 15,
                  color: selectedPeriod == ReportPeriodFilter.customRange
                      ? Colors.white
                      : AppColors.primary,
                ),
                label: Text(
                  selectedPeriod == ReportPeriodFilter.customRange &&
                          customStart != null &&
                          customEnd != null
                      ? '${DateFormat('MM/dd').format(customStart)} - ${DateFormat('MM/dd').format(customEnd)}'
                      : 'فترة مخصصة',
                  style: TextStyle(
                    fontSize: 12,
                    color: selectedPeriod == ReportPeriodFilter.customRange
                        ? Colors.white
                        : onSurface,
                    fontWeight: selectedPeriod == ReportPeriodFilter.customRange
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
                backgroundColor:
                    selectedPeriod == ReportPeriodFilter.customRange
                        ? AppColors.primary
                        : chipBg,
                side: BorderSide(
                  color: selectedPeriod == ReportPeriodFilter.customRange
                      ? AppColors.primary
                      : (isDark ? const Color(0xFF334155) : AppColors.border),
                ),
                onPressed: () async {
                  final range = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2022),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                    initialDateRange:
                        (customStart != null && customEnd != null)
                            ? DateTimeRange(start: customStart, end: customEnd)
                            : DateTimeRange(
                                start: DateTime.now()
                                    .subtract(const Duration(days: 7)),
                                end: DateTime.now(),
                              ),
                  );
                  if (range != null) {
                    ref.read(reportCustomStartProvider.notifier).state =
                        range.start;
                    ref.read(reportCustomEndProvider.notifier).state =
                        range.end;
                    ref.read(reportPeriodProvider.notifier).state =
                        ReportPeriodFilter.customRange;
                    setState(() => _currentPage = 0);
                  }
                },
              ),
              const SizedBox(width: 6),
              _buildPeriodChip('الكل', ReportPeriodFilter.all, selectedPeriod),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        color: selected ? Colors.white : theme.colorScheme.onSurface,
      ),
      side: BorderSide(
        color: selected
            ? AppColors.primary
            : (isDark ? const Color(0xFF334155) : AppColors.border),
      ),
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildPeriodChip(
      String label, ReportPeriodFilter value, ReportPeriodFilter current) {
    final isSelected = value == current;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: AppColors.primary,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        color: isSelected ? Colors.white : theme.colorScheme.onSurface,
      ),
      side: BorderSide(
        color: isSelected
            ? AppColors.primary
            : (isDark ? const Color(0xFF334155) : AppColors.border),
      ),
      onSelected: (v) {
        if (v) {
          ref.read(reportPeriodProvider.notifier).state = value;
          setState(() => _currentPage = 0);
        }
      },
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildMiniStockBadge(String label, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }

  Widget _buildUsedCardTile(CardUsageReportItem item, bool isDark) {
    final isUm = item.cardType == 'usermanager';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: isUm
                      ? const Color(0xFF8B5CF6).withValues(alpha: 0.14)
                      : const Color(0xFF0284C7).withValues(alpha: 0.14),
                  child: Icon(
                    isUm ? Icons.manage_accounts_rounded : Icons.wifi_rounded,
                    size: 18,
                    color: isUm
                        ? const Color(0xFF8B5CF6)
                        : const Color(0xFF0284C7),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.cardName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          if (item.isCurrentlyActive) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color:
                                    AppColors.addGreen.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'متصل',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.addGreen,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        '${item.profile} • ${DateFormat('yyyy/MM/dd HH:mm').format(item.usedAt)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${item.price.toStringAsFixed(0)} ر.ي',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: AppColors.addGreen,
                      ),
                    ),
                    Text(
                      item.formattedGb,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cell_tower_rounded,
                          size: 12, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        'نقطة البث: ${item.apName}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.uptimeText != null && item.uptimeText!.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'المدة: ${item.uptimeText}',
                      style: const TextStyle(
                          fontSize: 10.5, color: AppColors.textSecondary),
                    ),
                  ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF172554)
                        : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'تنزيل: ${MikrotikDateParser.formatDataSize(isUm ? item.bytesIn : item.bytesOut)}',
                    style: const TextStyle(
                        fontSize: 10.5, color: Color(0xFF2563EB)),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF3B1D0F)
                        : const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'رفع: ${MikrotikDateParser.formatDataSize(isUm ? item.bytesOut : item.bytesIn)}',
                    style: const TextStyle(
                        fontSize: 10.5, color: Color(0xFFEA580C)),
                  ),
                ),
                if (item.dateIsApproximate)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'تاريخ تقريبي',
                      style: TextStyle(fontSize: 10, color: AppColors.warning),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _periodTitle(ReportPeriodFilter p, DateTime? start, DateTime? end) {
    switch (p) {
      case ReportPeriodFilter.today:
        return 'اليوم';
      case ReportPeriodFilter.yesterday:
        return 'أمس';
      case ReportPeriodFilter.thisWeek:
        return 'هذا الأسبوع';
      case ReportPeriodFilter.thisMonth:
        return 'هذا الشهر';
      case ReportPeriodFilter.lastMonth:
        return 'الشهر الماضي';
      case ReportPeriodFilter.thisYear:
        return 'هذه السنة';
      case ReportPeriodFilter.customDay:
        return start != null
            ? DateFormat('yyyy/MM/dd').format(start)
            : 'يوم محدد';
      case ReportPeriodFilter.customRange:
        return (start != null && end != null)
            ? '${DateFormat('MM/dd').format(start)}-${DateFormat('MM/dd').format(end)}'
            : 'فترة مخصصة';
      case ReportPeriodFilter.all:
        return 'كل السجل';
    }
  }

  // =========================================================================
  // Tab 2: Financials (Payments & Reconciliation) + Profile Prices
  // =========================================================================

  Widget _buildFinancialsAndPricesTab(
    AsyncValue<HonestReportData> reportAsync,
    AsyncValue<List<PaymentsTableData>> paymentsAsync,
  ) {
    return reportAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ في تحميل المالية: $e')),
      data: (report) {
        final payments = report.payments;
        final prices = report.profilePrices;
        final unpriced = report.stock.unpricedProfiles;
        final allProfiles = {...prices.keys, ...unpriced}.toList()..sort();

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Quick Add Payment Action Button (no inner FAB collision with bottom nav)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.addGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () => _showAddPaymentDialog(context),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: const Text('تسجيل تحصيل مالي جديد',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 12),
              // Financial Reconciliation
              Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('إجمالي التحصيل المسجل',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary)),
                              const SizedBox(height: 4),
                              Text(
                                '${payments.totalPayments.toStringAsFixed(0)} ر.ي',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: AppColors.addGreen,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('الفرق عن مبيعات 30 يوم',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary)),
                              const SizedBox(height: 4),
                              Text(
                                '${payments.balance >= 0 ? "+" : ""}${payments.balance.toStringAsFixed(0)} ر.ي',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: payments.balance >= 0
                                      ? AppColors.addGreen
                                      : AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Profile Prices Section
                const Text(
                  'تسعير الباقات (لحساب إجمالي المبيعات تلقائياً)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                if (allProfiles.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                          child: Text('لا توجد باقات مكتشفة بالراوتر حالياً.')),
                    ),
                  )
                else
                  ...allProfiles.map((profile) {
                    final price = prices[profile];
                    final isUnpriced = price == null || price == 0.0;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isUnpriced
                              ? AppColors.warning.withValues(alpha: 0.18)
                              : AppColors.primary.withValues(alpha: 0.14),
                          child: Icon(
                            isUnpriced
                                ? Icons.warning_amber_rounded
                                : Icons.sell_outlined,
                            color: isUnpriced
                                ? AppColors.warning
                                : AppColors.primary,
                            size: 20,
                          ),
                        ),
                        title: Text(profile,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                          isUnpriced
                              ? 'غير مسعر بعد'
                              : '${price.toStringAsFixed(0)} ر.ي للكرت',
                          style: TextStyle(
                            fontSize: 12,
                            color: isUnpriced
                                ? AppColors.warning
                                : AppColors.textSecondary,
                          ),
                        ),
                        trailing: OutlinedButton(
                          onPressed: () => _showEditPriceDialog(
                              context, profile, price ?? 0.0),
                          child: Text(isUnpriced ? 'تسعير' : 'تعديل'),
                        ),
                      ),
                    );
                  }),

                const SizedBox(height: 18),
                const Text(
                  'سجل الدفعات والتحصيلات المستلمة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                paymentsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('خطأ: $e'),
                  data: (list) {
                    if (list.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(
                            child: Text('لا توجد دفعات تحصيل مسجلة بعد.',
                                style:
                                    TextStyle(color: AppColors.textSecondary)),
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: list
                          .map(
                            (item) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppColors.addGreen
                                      .withValues(alpha: 0.15),
                                  child: const Icon(Icons.monetization_on,
                                      color: AppColors.addGreen),
                                ),
                                title: Text(
                                  '${item.amount.toStringAsFixed(0)} ر.ي',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15),
                                ),
                                subtitle: Text(
                                  '${item.note ?? "بدون ملاحظات"} • ${DateFormat('yyyy/MM/dd HH:mm').format(item.receivedAt)}',
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: AppColors.danger),
                                  onPressed: () =>
                                      _confirmDeletePayment(context, item.id),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          );
      },
    );
  }

  // =========================================================================
  // Tab 3: Audit Logs
  // =========================================================================

  Widget _buildAuditLogsTab(
      AsyncValue<List<AuditLogsTableData>> auditLogsAsync) {
    return auditLogsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ في تحميل سجل العمليات: $e')),
      data: (logs) {
        if (logs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.history_edu,
                    size: 64,
                    color: AppColors.textSecondary.withValues(alpha: 0.5)),
                const SizedBox(height: 12),
                const Text('لا توجد عمليات مسجلة في السجل',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
          );
        }

        final dateFormat = DateFormat('yyyy/MM/dd HH:mm:ss');

        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: logs.length,
          itemBuilder: (context, index) {
            final log = logs[index];
            final timeStr = dateFormat.format(log.performedAt);

            Color badgeColor;
            IconData iconData;
            switch (log.action) {
              case 'kick':
                badgeColor = AppColors.danger;
                iconData = Icons.power_settings_new;
                break;
              case 'delete':
                badgeColor = AppColors.warning;
                iconData = Icons.delete_outline;
                break;
              case 'generate':
                badgeColor = AppColors.addGreen;
                iconData = Icons.flash_on;
                break;
              default:
                badgeColor = AppColors.primary;
                iconData = Icons.info_outline;
            }

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: badgeColor.withValues(alpha: 0.15),
                  child: Icon(iconData, color: badgeColor, size: 20),
                ),
                title: Text(log.description,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13.5)),
                subtitle: Text('بواسطة: ${log.performedBy}  |  $timeStr',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textSecondary)),
                trailing: Chip(
                  label: Text(log.action,
                      style: TextStyle(
                          fontSize: 10,
                          color: badgeColor,
                          fontWeight: FontWeight.bold)),
                  backgroundColor: badgeColor.withValues(alpha: 0.1),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatCard(String title, String mainValue, String subValue,
      IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 5),
            Text(
              mainValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 13.5, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              subValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 9.5, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // Dialogs
  // =========================================================================

  void _showAddPaymentDialog(BuildContext context) {
    final amountController = TextEditingController();
    final noteController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل تحصيل مالي جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'المبلغ المستلم (ر.ي)',
                prefixIcon: Icon(Icons.attach_money),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(
                labelText: 'ملاحظات / اسم المسلم',
                prefixIcon: Icon(Icons.note),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount = double.tryParse(amountController.text.trim());
              if (amount != null && amount > 0) {
                final session = ref.read(sessionControllerProvider).session;
                final connectionId = session?.connectionId ?? 0;
                await ref.read(reportsRepositoryProvider).addPayment(
                      connectionId: connectionId,
                      amount: amount,
                      note: noteController.text.trim().isEmpty
                          ? null
                          : noteController.text.trim(),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
                ref.invalidate(honestReportProvider);
                ref.invalidate(paymentsListProvider);
              }
            },
            child: const Text('حفظ التحصيل'),
          ),
        ],
      ),
    );
  }

  void _confirmDeletePayment(BuildContext context, int paymentId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف التحصيل'),
        content: const Text('هل أنت متأكد من حذف هذا التحصيل المالي؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () async {
              await ref
                  .read(reportsRepositoryProvider)
                  .deletePayment(paymentId);
              if (ctx.mounted) Navigator.pop(ctx);
              ref.invalidate(honestReportProvider);
              ref.invalidate(paymentsListProvider);
            },
            child: const Text('حذف'),
          ),
        ],
      ),
    );
  }

  void _showEditPriceDialog(
      BuildContext context, String profile, double currentPrice) {
    final priceController = TextEditingController(
        text: currentPrice > 0 ? currentPrice.toStringAsFixed(0) : '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تسعير الفئة: $profile'),
        content: TextField(
          controller: priceController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'السعر للكرت الواحد (ر.ي)',
            prefixIcon: Icon(Icons.monetization_on),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final price = double.tryParse(priceController.text.trim()) ?? 0.0;
              final session = ref.read(sessionControllerProvider).session;
              final connectionId = session?.connectionId ?? 0;
              await ref.read(reportsRepositoryProvider).setProfilePrice(
                    connectionId: connectionId,
                    profileName: profile,
                    price: price,
                  );
              if (ctx.mounted) Navigator.pop(ctx);
              ref.invalidate(honestReportProvider);
              ref.invalidate(profilePricesListProvider);
            },
            child: const Text('حفظ السعر'),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Arabic RTL PDF & CSV Export for Filtered Usage Report
  // =========================================================================

  Future<void> _exportFilteredPdfReport(
      BuildContext context, PeriodUsageReport report) async {
    await PdfGeneratorHelper.ensureFontsLoaded();
    final theme = PdfGeneratorHelper.resolvedTheme;
    final pdf = pw.Document(theme: theme, compress: true);

    final periodLabel = _periodTitle(
      ref.read(reportPeriodProvider),
      ref.read(reportCustomStartProvider),
      ref.read(reportCustomEndProvider),
    );
    final profileTotals = <String, ({int count, double sales, int bytes})>{};
    for (final item in report.items) {
      final current =
          profileTotals[item.profile] ?? (count: 0, sales: 0.0, bytes: 0);
      profileTotals[item.profile] = (
        count: current.count + 1,
        sales: current.sales + item.price,
        bytes: current.bytes + item.totalBytes,
      );
    }
    final sortedProfiles = profileTotals.entries.toList()
      ..sort((a, b) => b.value.sales.compareTo(a.value.sales));
    final groupByMonth = report.startDate == null ||
        report.endDate == null ||
        report.endDate!.difference(report.startDate!).inDays > 62;
    final dailyTotals = <DateTime, ({int count, double sales})>{};
    for (final item in report.items) {
      final date = groupByMonth
          ? DateTime(item.usedAt.year, item.usedAt.month)
          : DateTime(item.usedAt.year, item.usedAt.month, item.usedAt.day);
      final current = dailyTotals[date] ?? (count: 0, sales: 0.0);
      dailyTotals[date] = (
        count: current.count + 1,
        sales: current.sales + item.price,
      );
    }
    final sortedDays = dailyTotals.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 30),
        textDirection: pw.TextDirection.rtl,
        build: (pw.Context ctx) {
          return [
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: _reportPdfNavy,
                borderRadius: pw.BorderRadius.circular(10),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('تقرير مبيعات واستهلاك الشبكة',
                          style: pw.TextStyle(
                              color: PdfColors.white,
                              fontSize: 17,
                              fontWeight: pw.FontWeight.bold)),
                      pw.Text(periodLabel,
                          style: const pw.TextStyle(
                              color: PdfColors.white, fontSize: 10)),
                    ],
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    '${report.startDate == null ? 'من البداية' : DateFormat('yyyy/MM/dd').format(report.startDate!)} — ${report.endDate == null ? 'حتى الآن' : DateFormat('yyyy/MM/dd').format(report.endDate!)}',
                    style: const pw.TextStyle(
                        color: PdfColors.white, fontSize: 10),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: pw.BoxDecoration(
                color: _reportPdfPaleBlue,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _pdfMetric('البطاقات المستخدمة', '${report.totalCardsUsed}'),
                  _pdfMetric('المبيعات التقديرية',
                      '${report.totalRevenue.toStringAsFixed(0)} ر.ي'),
                  _pdfMetric('البيانات المسجلة', report.formattedTotalGb),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Text('المبيعات والاستهلاك حسب الباقة',
                style: pw.TextStyle(
                    color: _reportPdfNavy,
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            if (sortedProfiles.isEmpty)
              pw.Text('لا توجد بيانات استخدام لهذه الفترة.')
            else
              pw.TableHelper.fromTextArray(
                headers: [
                  'الباقة',
                  'عدد البطاقات',
                  'المبيعات التقديرية',
                  'الاستهلاك'
                ],
                data: sortedProfiles
                    .map((entry) => [
                          entry.key,
                          '${entry.value.count}',
                          '${entry.value.sales.toStringAsFixed(0)} ر.ي',
                          MikrotikDateParser.formatGigabytes(entry.value.bytes),
                        ])
                    .toList(),
                headerDecoration: const pw.BoxDecoration(color: _reportPdfNavy),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 9),
                cellAlignment: pw.Alignment.center,
                oddRowDecoration:
                    const pw.BoxDecoration(color: _reportPdfPaleBlue),
              ),
            if (report.byAccessPoint.isNotEmpty) ...[
              pw.SizedBox(height: 16),
              pw.Text('التفصيل حسب نقطة البث',
                  style: pw.TextStyle(
                      color: _reportPdfNavy,
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headers: ['نقطة البث', 'عدد البطاقات', 'المبيعات', 'الاستهلاك'],
                data: report.byAccessPoint
                    .map((a) => [
                          a.apName,
                          '${a.cardsCount}',
                          '${a.totalSales.toStringAsFixed(0)} ر.ي',
                          a.formattedGb,
                        ])
                    .toList(),
                headerDecoration: const pw.BoxDecoration(color: _reportPdfNavy),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 9),
                cellAlignment: pw.Alignment.center,
                oddRowDecoration:
                    const pw.BoxDecoration(color: _reportPdfPaleBlue),
              ),
            ],
            pw.SizedBox(height: 16),
            pw.Text(
                groupByMonth
                    ? 'الملخص الشهري حسب تاريخ أول رصد'
                    : 'الملخص اليومي حسب تاريخ أول رصد',
                style: pw.TextStyle(
                    color: _reportPdfNavy,
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            if (sortedDays.isEmpty)
              pw.Text('لا توجد بيانات مرصودة خلال هذه الفترة.')
            else
              pw.TableHelper.fromTextArray(
                headers: [
                  groupByMonth ? 'الشهر' : 'التاريخ',
                  'البطاقات التي بدأ رصدها',
                  'المبيعات التقديرية',
                ],
                data: sortedDays
                    .map((entry) => [
                          groupByMonth
                              ? DateFormat('yyyy/MM').format(entry.key)
                              : DateFormat('yyyy/MM/dd').format(entry.key),
                          '${entry.value.count}',
                          '${entry.value.sales.toStringAsFixed(0)} ر.ي',
                        ])
                    .toList(),
                headerDecoration: const pw.BoxDecoration(color: _reportPdfNavy),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 9),
                cellAlignment: pw.Alignment.center,
                oddRowDecoration:
                    const pw.BoxDecoration(color: _reportPdfPaleBlue),
              ),
            pw.SizedBox(height: 8),
            pw.Text(
              'تفاصيل كروت اليوزر منجر',
              style: pw.TextStyle(
                  color: _reportPdfNavy,
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: [
                'الكرت',
                'البروفايل',
                'التاريخ',
                'المدة',
                'تنزيل',
                'رفع',
                'الإجمالي',
                'نقطة البث',
                'الحالة',
              ],
              data: [
                ...report.items,
                ...report.undatedItems,
              ].take(200).map((item) => [
                    item.cardName,
                    item.profile,
                    DateFormat('yyyy/MM/dd HH:mm').format(item.usedAt),
                    item.uptimeText ?? '-',
                    MikrotikDateParser.formatDataSize(
                        item.cardType == 'usermanager'
                            ? item.bytesIn
                            : item.bytesOut),
                    MikrotikDateParser.formatDataSize(
                        item.cardType == 'usermanager'
                            ? item.bytesOut
                            : item.bytesIn),
                    item.formattedGb,
                    item.apName,
                    item.isCurrentlyActive ? 'متصل' : 'غير متصل',
                  ]).toList(),
              headerDecoration: const pw.BoxDecoration(color: _reportPdfNavy),
              headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 8),
              cellStyle: const pw.TextStyle(fontSize: 7),
              cellAlignment: pw.Alignment.center,
              oddRowDecoration:
                  const pw.BoxDecoration(color: _reportPdfPaleBlue),
            ),
            pw.SizedBox(height: 8),
            pw.Text(
              'تنبيه: البيانات المسجلة هي عدادات الاستخدام التراكمية الحالية للبطاقات المرصودة، وليست قياساً يومياً مستقلاً. استُبعد ${report.undatedItems.length} بطاقة من إجماليات الفترة لعدم توفر تاريخ استخدام دقيق. تفاصيل جميع البطاقات متاحة في ملف CSV.',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => pdf.save(),
      name: 'MikroManager_UM_Usage_Report.pdf',
    );
  }

  pw.Widget _pdfMetric(String label, String value) => pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(label,
              style: const pw.TextStyle(fontSize: 9, color: _reportPdfNavy)),
          pw.SizedBox(height: 4),
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: _reportPdfNavy)),
        ],
      );

  Future<void> _exportFilteredExcelReport(
    BuildContext context,
    PeriodUsageReport report,
    List<PaymentsTableData> payments,
  ) async {
    try {
      final period = ref.read(reportPeriodProvider);
      final customStart = ref.read(reportCustomStartProvider);
      final customEnd = ref.read(reportCustomEndProvider);
      final title = _periodTitle(period, customStart, customEnd);
      final bytes = ExcelExportHelper.buildPeriodReportWorkbookBytes(
        periodReport: report,
        periodTitle: title,
        payments: payments,
      );
      final ts = DateTime.now().millisecondsSinceEpoch;
      await ExcelExportHelper.shareBytesFile(
        bytes: bytes,
        fileName: 'MikroManager_Report_$ts.xlsx',
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        subject: 'تقرير MikroManager Pro ($title)',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر تصدير ملف Excel: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _exportFilteredCsvReport(
      BuildContext context, PeriodUsageReport report) async {
    final buffer = StringBuffer();
    buffer.writeln(
        'Username,System,Profile,AccessPoint,UsedAt,DateIsApproximate,DownloadedBytes,UploadedBytes,TotalBytes,FormattedData,Uptime,MAC,IP,IsActive,Price');
    for (final i in [...report.items, ...report.undatedItems]) {
      final row = [
        i.cardName,
        i.cardType,
        i.profile,
        i.apName,
        i.usedAt.toIso8601String(),
        i.dateIsApproximate ? 'true' : 'false',
        '${i.bytesOut}',
        '${i.bytesIn}',
        '${i.totalBytes}',
        i.formattedGb,
        i.uptimeText ?? '',
        i.userMac ?? '',
        i.userIp ?? '',
        i.isCurrentlyActive ? 'true' : 'false',
        i.price.toStringAsFixed(0),
      ].map(_csvCell).join(',');
      buffer.writeln(row);
    }
    buffer.writeln([
      'TOTAL',
      '${report.totalCardsUsed}',
      '',
      '',
      '',
      '',
      '${report.totalBytesUsed}',
      report.formattedTotalGb,
      report.totalRevenue.toStringAsFixed(0),
    ].map(_csvCell).join(','));

    final bytes = Uint8List.fromList(utf8.encode(buffer.toString()));
    await Printing.sharePdf(
        bytes: bytes, filename: 'mikromanager_usage_report.csv');
  }

  String _csvCell(String value) => '"${value.replaceAll('"', '""')}"';
}
