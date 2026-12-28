import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../vouchers/domain/unified_card_model.dart';
import '../../vouchers/presentation/quick_share_card_sheet.dart';
import '../domain/um_profile_model.dart';
import '../domain/userman_notifier.dart';

class UsermanScreen extends ConsumerStatefulWidget {
  final int initialTab;
  const UsermanScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<UsermanScreen> createState() => _UsermanScreenState();
}

class _UsermanScreenState extends ConsumerState<UsermanScreen>
    with SingleTickerProviderStateMixin {
  static const int _pageSize = 50;
  late TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _selectedProfileFilter;
  String _statusFilter = 'all';
  int _currentPage = 0;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 4),
    );
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(usermanControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة اليوزر منجر'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.emeraldLight,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(
              icon: const Icon(Icons.people_alt_outlined, size: 20),
              text: 'الكروت (${state.users.length})',
            ),
            Tab(
              icon: const Icon(Icons.folder_special_outlined, size: 20),
              text: 'الباقات (${state.parsedProfiles.length})',
            ),
            Tab(
              icon: const Icon(Icons.flash_on_outlined, size: 20),
              text: 'الجلسات (${state.sessions.length})',
            ),
            const Tab(
              icon: Icon(Icons.print_outlined, size: 20),
              text: 'الطباعة والتصميم',
            ),
            const Tab(
              icon: Icon(Icons.analytics_outlined, size: 20),
              text: 'التقارير',
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.print_outlined),
            tooltip: 'توليد وطباعة كروت User Manager',
            onPressed: () {
              final session = ref.read(sessionControllerProvider).session;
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
          IconButton(
            icon: const Icon(Icons.health_and_safety_outlined),
            tooltip: 'فاحص صحة User Manager',
            onPressed: () => context.push('/um-diagnostic'),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث البيانات',
            onPressed: () =>
                ref.read(usermanControllerProvider.notifier).refreshAll(),
          ),
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton.extended(
              onPressed: () {
                final session = ref.read(sessionControllerProvider).session;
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
                _showAddUserDialog(context, state.profiles);
              },
              backgroundColor: AppColors.cyanAccent,
              icon: const Icon(Icons.person_add, color: Colors.white),
              label: const Text('إضافة مشترك',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
      body: state.isLoading
          ? const ShimmerCardList(itemCount: 6, itemHeight: 78)
          : state.errorMessage != null &&
                  state.users.isEmpty &&
                  state.parsedProfiles.isEmpty
              ? _buildErrorView(state.errorMessage!)
              : Column(
                  children: [
                    if (state.errorMessage != null &&
                        state.errorMessage!.isNotEmpty)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: AppColors.warning.withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                size: 18, color: AppColors.warning),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                state.errorMessage!,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    // Search & Filters bar (only on Users, Profiles, Sessions tabs)
                    if (_tabController.index <= 2)
                      Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              decoration: InputDecoration(
                                hintText: _tabController.index == 1
                                    ? 'بحث في البروفايلات...'
                                    : 'بحث في المشتركين أو الجلسات...',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear),
                                        onPressed: () {
                                          setState(() {
                                            _searchCtrl.clear();
                                            _searchQuery = '';
                                          });
                                          ref
                                              .read(usermanControllerProvider
                                                  .notifier)
                                              .setSearchQuery('');
                                        },
                                      )
                                    : null,
                                isDense: true,
                              ),
                              onChanged: (val) {
                                setState(() {
                                  _searchQuery = val.trim().toLowerCase();
                                });
                                ref
                                    .read(usermanControllerProvider.notifier)
                                    .setSearchQuery(val);
                              },
                            ),
                          ),
                          if (_tabController.index == 0 &&
                              state.parsedProfiles.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            DropdownButton<String?>(
                              value: _selectedProfileFilter,
                              hint: const Text('كل البروفايلات',
                                  style: TextStyle(fontSize: 12)),
                              underline: const SizedBox(),
                              items: [
                                const DropdownMenuItem(
                                    value: null, child: Text('الكل')),
                                ...state.parsedProfiles.map(
                                  (p) => DropdownMenuItem(
                                    value: p.name,
                                    child: Text(p.displayName,
                                        style: const TextStyle(fontSize: 13)),
                                  ),
                                ),
                              ],
                              onChanged: (val) {
                                setState(() => _selectedProfileFilter = val);
                                ref
                                    .read(usermanControllerProvider.notifier)
                                    .setProfileFilter(val);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildUsersTab(state),
                          _buildProfilesTab(state),
                          _buildSessionsTab(state),
                          _buildPrintAndDesignTab(context),
                          _buildReportsTab(context),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildErrorView(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.manage_accounts_outlined,
                size: 64, color: AppColors.danger.withValues(alpha: 0.7)),
            const SizedBox(height: 16),
            Text('تعذر تحميل بيانات User Manager',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: Theme.of(context).colorScheme.onSurface)),
            const SizedBox(height: 8),
            Text(error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () =>
                  ref.read(usermanControllerProvider.notifier).refreshAll(),
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrintAndDesignTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildUmOperationCard(
          context,
          icon: Icons.add_card_rounded,
          title: 'توليد وطباعة كروت اليوزر منجر',
          subtitle: 'اختيار الباقة والكمية والسعر وإنشاء دفعة جديدة',
          color: AppColors.cyanAccent,
          onTap: () =>
              context.push('/vouchers/generate?isUserManager=true'),
        ),
        _buildUmOperationCard(
          context,
          icon: Icons.palette_rounded,
          title: 'مصمم وقوالب الكروت',
          subtitle: 'تحكم بالمقاس والألوان والخطوط والحقول والمعاينة المباشرة',
          color: const Color(0xFF8B5CF6),
          onTap: () => context.push('/templates'),
        ),
        _buildUmOperationCard(
          context,
          icon: Icons.archive_rounded,
          title: 'أرشيف PDF',
          subtitle: 'إعادة فتح ومشاركة وطباعة دفعات الكروت السابقة',
          color: AppColors.danger,
          onTap: () => context.push('/pdf-archive'),
        ),
      ],
    );
  }

  Widget _buildReportsTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildUmOperationCard(
          context,
          icon: Icons.analytics_rounded,
          title: 'تفاصيل استهلاك اليوزر منجر',
          subtitle: 'التاريخ والوقت والمدة والتنزيل والرفع ونقطة البث لكل كرت',
          color: const Color(0xFF0284C7),
          onTap: () => context.push('/reports'),
        ),
        _buildUmOperationCard(
          context,
          icon: Icons.manage_search_rounded,
          title: 'فحص وتشخيص الكروت',
          subtitle: 'حالة الكرت وانتهاء الصلاحية واستهلاكه وأقفال الماك',
          color: AppColors.success,
          onTap: () => context.push('/card-inquiry'),
        ),
      ],
    );
  }

  Widget _buildUmOperationCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          foregroundColor: color,
          child: Icon(icon),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(subtitle),
        ),
        trailing: const Icon(Icons.chevron_left_rounded),
        onTap: onTap,
      ),
    );
  }

  Widget _buildUsersTab(UsermanState state) {
    final filtered = state.filteredUsers;
    final totalPages =
        filtered.isEmpty ? 1 : ((filtered.length - 1) ~/ _pageSize) + 1;
    final safePage = _currentPage.clamp(0, totalPages - 1);
    final startIdx = safePage * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, filtered.length);
    final pageItems =
        filtered.isEmpty ? const <UnifiedCardModel>[] : filtered.sublist(startIdx, endIdx);

    return Column(
      children: [
        // Status Filter Chips + Multi-select toggle
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            children: [
              for (final entry in const [
                ('all', 'الكل'),
                ('active', 'النشطة'),
                ('unused', 'الجاهزة'),
                ('expired', 'المنتهية'),
                ('disabled', 'المعطلة'),
              ])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                    selected: _statusFilter == entry.$1,
                    onSelected: (_) {
                      setState(() {
                        _statusFilter = entry.$1;
                        _currentPage = 0;
                        _selectedIds.clear();
                      });
                      ref
                          .read(usermanControllerProvider.notifier)
                          .setStatusFilter(entry.$1);
                    },
                  ),
                ),
              const SizedBox(width: 4),
              FilterChip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  _selectionMode
                      ? Icons.check_box_rounded
                      : Icons.checklist_rounded,
                  size: 16,
                ),
                label: Text(
                  _selectionMode
                      ? 'إلغاء التحديد (${_selectedIds.length})'
                      : 'تحديد متعدد',
                  style: const TextStyle(fontSize: 12),
                ),
                selected: _selectionMode,
                onSelected: (v) {
                  setState(() {
                    _selectionMode = v;
                    if (!v) _selectedIds.clear();
                  });
                },
              ),
            ],
          ),
        ),

        // Bulk Action Bar when multi-select is active
        if (_selectionMode)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 2, 14, 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Text(
                  'محدد: ${_selectedIds.length}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
                const SizedBox(width: 8),
                TextButton(
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                  onPressed: () {
                    setState(() {
                      if (_selectedIds.length == pageItems.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds.addAll(pageItems.map((e) => e.id));
                      }
                    });
                  },
                  child: Text(
                    _selectedIds.length == pageItems.length
                        ? 'إلغاء تحديد الصفحة'
                        : 'تحديد الصفحة (${pageItems.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _selectedIds.isEmpty
                      ? null
                      : () async {
                          final selectedCards = filtered
                              .where((u) => _selectedIds.contains(u.id))
                              .toList();
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('حذف الكروت المحددة'),
                              content: Text(
                                  'سيتم حذف ${selectedCards.length} كرت من User Manager. هل تريد المتابعة؟'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('إلغاء'),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.danger),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('حذف الآن'),
                                ),
                              ],
                            ),
                          );
                          if (ok != true || !mounted) return;
                          final deleted = await ref
                              .read(usermanControllerProvider.notifier)
                              .removeUsersBulk(selectedCards);
                          if (!mounted) return;
                          setState(() {
                            _selectedIds.clear();
                            _selectionMode = false;
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('تم حذف $deleted كرت بنجاح'),
                              backgroundColor: AppColors.success,
                            ),
                          );
                        },
                  icon: const Icon(Icons.delete_sweep_rounded, size: 17),
                  label: const Text('حذف المحدد',
                      style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),

        // Main Paginated List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _searchQuery.isNotEmpty ||
                                _selectedProfileFilter != null ||
                                _statusFilter != 'all'
                            ? Icons.search_off_outlined
                            : Icons.person_off_outlined,
                        size: 64,
                        color: AppColors.textSecondary.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _searchQuery.isNotEmpty ||
                                _selectedProfileFilter != null ||
                                _statusFilter != 'all'
                            ? 'لا توجد بطاقات مطابقة للفلاتر الحالية'
                            : 'لا توجد بطاقات مسجلة في User Manager',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      if (_searchQuery.isNotEmpty ||
                          _selectedProfileFilter != null ||
                          _statusFilter != 'all') ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              _searchCtrl.clear();
                              _searchQuery = '';
                              _selectedProfileFilter = null;
                              _statusFilter = 'all';
                              _currentPage = 0;
                            });
                            ref
                                .read(usermanControllerProvider.notifier)
                                .setSearchQuery('');
                            ref
                                .read(usermanControllerProvider.notifier)
                                .setProfileFilter(null);
                            ref
                                .read(usermanControllerProvider.notifier)
                                .setStatusFilter('all');
                          },
                          icon: const Icon(Icons.clear),
                          label: const Text('مسح الفلاتر'),
                        ),
                      ],
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () =>
                      ref.read(usermanControllerProvider.notifier).refreshAll(),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 80),
                    itemCount: pageItems.length,
                    itemBuilder: (context, index) {
                      final user = pageItems[index];
                      final id = user.id;
                      final username = user.username;
                      final profile = user.profile;
                      final uptime = user.uptime ?? '-';
                      final comment = user.comment;
                      final isSelected = _selectedIds.contains(id);

                      final statusColor = switch (user.status) {
                        CardStatus.active => AppColors.success,
                        CardStatus.expired => AppColors.warning,
                        CardStatus.disabled => AppColors.danger,
                        _ => AppColors.cyanAccent,
                      };

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          onLongPress: () {
                            setState(() {
                              _selectionMode = true;
                              _selectedIds.add(id);
                            });
                          },
                          onTap: _selectionMode
                              ? () {
                                  setState(() {
                                    if (isSelected) {
                                      _selectedIds.remove(id);
                                    } else {
                                      _selectedIds.add(id);
                                    }
                                  });
                                }
                              : null,
                          leading: _selectionMode
                              ? Checkbox(
                                  value: isSelected,
                                  onChanged: (v) {
                                    setState(() {
                                      if (v == true) {
                                        _selectedIds.add(id);
                                      } else {
                                        _selectedIds.remove(id);
                                      }
                                    });
                                  },
                                )
                              : CircleAvatar(
                                  backgroundColor:
                                      statusColor.withValues(alpha: 0.15),
                                  child: Icon(
                                    user.status == CardStatus.active
                                        ? Icons.flash_on
                                        : (user.status == CardStatus.disabled
                                            ? Icons.block
                                            : (user.status == CardStatus.expired
                                                ? Icons.timer_off_outlined
                                                : Icons.person)),
                                    color: statusColor,
                                  ),
                                ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(username,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.5)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  user.status.labelArabic,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            'البروفايل: $profile | الاستهلاك: $uptime'
                            '${comment != null && comment.isNotEmpty ? "\nملاحظة: $comment" : ""}',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.textSecondary),
                          ),
                          trailing: _selectionMode
                              ? null
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.share_outlined,
                                          color: AppColors.primary, size: 20),
                                      tooltip: 'مشاركة / بيع سريع للكرت',
                                      onPressed: () =>
                                          QuickShareCardSheet.show(
                                        context,
                                        username: username,
                                        password: user.password,
                                        profile: profile,
                                        price: user.price,
                                        cardType: 'usermanager',
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline,
                                          color: AppColors.danger),
                                      tooltip: 'حذف المشترك',
                                      onPressed: () => _confirmDeleteUser(
                                          context, id, username),
                                    ),
                                  ],
                                ),
                        ),
                      );
                    },
                  ),
                ),
        ),

        // Fast Pagination Bar (50 per page)
        if (filtered.length > _pageSize)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.25),
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                  onPressed: safePage > 0
                      ? () => setState(() => _currentPage = safePage - 1)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                  label: const Text('السابق', style: TextStyle(fontSize: 12)),
                ),
                Text(
                  'صفحة ${safePage + 1} / $totalPages  •  (${startIdx + 1}-$endIdx من ${filtered.length})',
                  style: const TextStyle(
                      fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                  onPressed: safePage < totalPages - 1
                      ? () => setState(() => _currentPage = safePage + 1)
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded, size: 18),
                  label: const Text('التالي', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // =========================================================================
  // Tab 2: User Manager Profiles Tab (المهمة 3)
  // =========================================================================

  Widget _buildProfilesTab(UsermanState state) {
    final profiles = state.filteredProfiles;

    if (profiles.isEmpty) {
      final isSearching = _searchQuery.isNotEmpty;
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSearching
                  ? Icons.search_off_outlined
                  : Icons.folder_off_outlined,
              size: 64,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              isSearching
                  ? 'لا توجد بروفايلات مطابقة لبحثك "$_searchQuery"'
                  : (state.diagnosticDetails ??
                      'لا توجد بروفايلات مسجلة في User Manager'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () =>
                      ref.read(usermanControllerProvider.notifier).refreshAll(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحديث من الراوتر'),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEC4899),
                    side: const BorderSide(color: Color(0xFFEC4899)),
                  ),
                  onPressed: () => context.push('/um-diagnostic'),
                  icon: const Icon(Icons.health_and_safety, size: 18),
                  label: const Text('فحص صحة UM'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(usermanControllerProvider.notifier).refreshAll(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: profiles.length,
        itemBuilder: (context, index) {
          final profile = profiles[index];
          return _buildProfileCard(context, profile);
        },
      ),
    );
  }

  Widget _buildProfileCard(BuildContext context, UmProfileModel profile) {
    final validityText =
        profile.validity != null && profile.validity!.isNotEmpty
            ? profile.validity!
            : 'غير محددة';
    final priceText = profile.price > 0
        ? '${profile.price.toStringAsFixed(0)} YER'
        : 'غير مسعر';

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Name & Price
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.cyanAccent.withValues(alpha: 0.15),
                  child: const Icon(Icons.tune, color: AppColors.cyanAccent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.displayName,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      if (profile.nameForUsers != null &&
                          profile.nameForUsers != profile.name)
                        Text(
                          'الاسم الأصلي: ${profile.name}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                // Price chip (clickable to edit price)
                InkWell(
                  onTap: () => _showEditPriceDialog(context, profile),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: profile.price > 0
                          ? AppColors.success.withValues(alpha: 0.15)
                          : AppColors.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: profile.price > 0
                            ? AppColors.success
                            : AppColors.warning,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          priceText,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: profile.price > 0
                                ? AppColors.success
                                : AppColors.warning,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.edit, size: 14),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),

            // Profile Specs Grid
            Row(
              children: [
                _buildProfileMetric(
                  icon: Icons.timer_outlined,
                  label: 'الصلاحية',
                  value: validityText,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.emeraldLight
                      : AppColors.primary,
                ),
                _buildProfileMetric(
                  icon: Icons.group_outlined,
                  label: 'المشتركون',
                  value: '${profile.usersCount} كرت',
                  color: AppColors.cyanAccent,
                ),
                _buildProfileMetric(
                  icon: Icons.flash_on_outlined,
                  label: 'نشط حالياً',
                  value: '${profile.activeSessionsCount}',
                  color: AppColors.success,
                ),
                _buildProfileMetric(
                  icon: Icons.devices_outlined,
                  label: 'الأجهزة',
                  value: '${profile.sharedUsers}',
                  color: AppColors.textSecondary,
                ),
              ],
            ),

            if (profile.rateLimit != null && profile.rateLimit!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.speed,
                        size: 14, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Text(
                      'تحديد السرعة: ${profile.rateLimit}',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],

            if (profile.owner != null && profile.owner!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'المالك (Customer): ${profile.owner}',
                style: const TextStyle(
                    fontSize: 11, color: AppColors.textSecondary),
              ),
            ],

            const SizedBox(height: 14),

            // Action Buttons Bar
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.cyanAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      context.push(
                          '/vouchers/generate?isUserManager=true&profile=${profile.name}');
                    },
                    icon: const Icon(Icons.print, size: 16),
                    label: const Text('طباعة كروت',
                        style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _selectedProfileFilter = profile.name;
                        _tabController.index = 0;
                      });
                      ref
                          .read(usermanControllerProvider.notifier)
                          .setProfileFilter(profile.name);
                    },
                    icon: const Icon(Icons.people_outline, size: 16),
                    label: const Text('عرض الكروت',
                        style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.info_outline),
                  tooltip: 'تفاصيل إضافية',
                  onPressed: () => _showProfileDetailsSheet(context, profile),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileMetric({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(
                  fontSize: 10, color: AppColors.textSecondary)),
          Text(
            value,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _showEditPriceDialog(BuildContext context, UmProfileModel profile) {
    final priceCtrl = TextEditingController(
      text: profile.price > 0 ? profile.price.toStringAsFixed(0) : '',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تحديد سعر البروفايل: ${profile.displayName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'أدخل السعر المحلي لكرت هذا البروفايل بالريال (يستخدم في تقارير المبيعات وطباعة الكروت):',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'سعر الكرت (YER)',
                prefixIcon: Icon(Icons.attach_money),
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
              final newPrice = double.tryParse(priceCtrl.text.trim()) ?? 0.0;
              await ref
                  .read(usermanControllerProvider.notifier)
                  .updateProfilePrice(profile.name, newPrice);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ السعر'),
          ),
        ],
      ),
    );
  }

  void _showProfileDetailsSheet(BuildContext context, UmProfileModel profile) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune, color: AppColors.cyanAccent, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'تفاصيل بروفايل: ${profile.displayName}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            _buildDetailRow('معرف البروفايل (ID):', profile.id),
            _buildDetailRow('الاسم في النظام:', profile.name),
            if (profile.nameForUsers != null)
              _buildDetailRow('الاسم للمستخدمين:', profile.nameForUsers!),
            _buildDetailRow('مدة الصلاحية:', profile.validity ?? 'غير محددة'),
            _buildDetailRow(
                'السعر المسجل:', '${profile.price.toStringAsFixed(0)} YER'),
            _buildDetailRow(
                'عدد المستخدمين المشتركين:', '${profile.usersCount} كرت'),
            _buildDetailRow('الجلسات النشطة حالياً:',
                '${profile.activeSessionsCount} جلسة'),
            _buildDetailRow(
                'الأجهزة المتزامنة (Shared Users):', '${profile.sharedUsers}'),
            if (profile.startsWhen != null)
              _buildDetailRow(
                  'بدء الصلاحية (Starts When):', profile.startsWhen!),
            if (profile.rateLimit != null)
              _buildDetailRow('تحديد السرعة:', profile.rateLimit!),
            if (profile.owner != null)
              _buildDetailRow('المالك / Customer:', profile.owner!),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.cyanAccent,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  context.push(
                      '/vouchers/generate?isUserManager=true&profile=${profile.name}');
                },
                icon: const Icon(Icons.print, color: Colors.white),
                label: const Text('طباعة كروت هذا البروفايل',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 13)),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildSessionsTab(UsermanState state) {
    final filtered = state.sessions.where((s) {
      final user = (s['user'] ?? s['username'] ?? '').toString().toLowerCase();
      final ip =
          (s['user-ip'] ?? s['nas-ip-address'] ?? '').toString().toLowerCase();
      final mac = (s['calling-station-id'] ?? '').toString().toLowerCase();
      final vlan = (s['nas-port-id'] ?? s['server'] ?? '')
          .toString()
          .toLowerCase();
      return user.contains(_searchQuery) ||
          ip.contains(_searchQuery) ||
          mac.contains(_searchQuery) ||
          vlan.contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      final isSearching = _searchQuery.isNotEmpty;
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSearching
                  ? Icons.search_off_outlined
                  : Icons.flash_off_outlined,
              size: 64,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              isSearching
                  ? 'لا توجد جلسات حية مطابقة لبحثك "$_searchQuery"'
                  : 'لا توجد جلسات نشطة حالياً في User Manager',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            if (isSearching) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _searchCtrl.clear();
                    _searchQuery = '';
                  });
                },
                icon: const Icon(Icons.clear),
                label: const Text('مسح البحث'),
              ),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(usermanControllerProvider.notifier).refreshAll(),
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          final session = filtered[index];
          final id = session['.id']?.toString() ?? '';
          final username =
              (session['user'] ?? session['username'] ?? 'مجهول').toString();
          final ip = (session['user-ip'] ?? session['user-address'] ?? '-')
              .toString();
          final mac = (session['calling-station-id'] ?? '-').toString();
          final vlan = (session['nas-port-id'] ?? session['server'] ?? '')
              .toString()
              .trim();
          final uptime = (session['uptime'] ?? '-').toString();

          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.success,
                radius: 18,
                child: Icon(Icons.flash_on, color: Colors.white, size: 20),
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  if (vlan.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        vlan,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                'IP: $ip  |  MAC: $mac\nالمدة: $uptime',
                style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
              trailing: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => _confirmKickSession(context, id, username),
                child: const Text('إنهاء الجلسة',
                    style:
                        TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
          );
        },
      ),
    );
  }

  void _confirmDeleteUser(BuildContext context, String id, String username) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد حذف المشترك'),
        content:
            Text('هل أنت متأكد من حذف المشترك "$username" من User Manager؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              await ref
                  .read(usermanControllerProvider.notifier)
                  .removeUser(id, username);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حذف المشترك'),
          ),
        ],
      ),
    );
  }

  void _confirmKickSession(BuildContext context, String id, String username) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد إنهاء الجلسة'),
        content: Text('هل أنت متأكد من قطع الجلسة الحية للمشترك "$username"؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              await ref
                  .read(usermanControllerProvider.notifier)
                  .kickSession(id, username);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('إنهاء الجلسة الآن'),
          ),
        ],
      ),
    );
  }

  void _showAddUserDialog(
      BuildContext context, List<Map<String, dynamic>> profiles) {
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final commentCtrl = TextEditingController();
    String? selectedProfile =
        profiles.isNotEmpty ? profiles.first['name']?.toString() : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إضافة مشترك جديد (User Manager)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(
                      labelText: 'اسم المشترك *',
                      prefixIcon: Icon(Icons.person)),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(
                      labelText: 'كلمة المرور *', prefixIcon: Icon(Icons.lock)),
                ),
                const SizedBox(height: 12),
                if (profiles.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                        labelText: 'البروفايل', prefixIcon: Icon(Icons.tune)),
                    value: selectedProfile,
                    items: profiles.map((p) {
                      final name = p['name']?.toString() ?? 'default';
                      return DropdownMenuItem(value: name, child: Text(name));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedProfile = val);
                      }
                    },
                  ),
                  () {
                    final profMap = profiles.firstWhere(
                      (p) => p['name'] == selectedProfile,
                      orElse: () => {},
                    );
                    final owner = profMap['owner']?.toString();
                    if (owner != null && owner.isNotEmpty) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            const Icon(Icons.badge_outlined,
                                size: 16, color: AppColors.cyanAccent),
                            const SizedBox(width: 6),
                            Text(
                              'مالك البروفايل: $owner',
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  }(),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: commentCtrl,
                  decoration: const InputDecoration(
                      labelText: 'ملاحظة (Comment)',
                      prefixIcon: Icon(Icons.notes)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                if (userCtrl.text.trim().isEmpty ||
                    passCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('اسم المشترك وكلمة المرور مطلوبان')),
                  );
                  return;
                }

                final profMap = profiles.firstWhere(
                  (p) => p['name'] == selectedProfile,
                  orElse: () => {},
                );
                final owner = profMap['owner']?.toString();

                await ref.read(usermanControllerProvider.notifier).addUser(
                      username: userCtrl.text.trim(),
                      password: passCtrl.text.trim(),
                      profile: selectedProfile,
                      customer: owner,
                      comment: commentCtrl.text.trim().isNotEmpty
                          ? commentCtrl.text.trim()
                          : null,
                    );

                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('إضافة المشترك'),
            ),
          ],
        ),
      ),
    );
  }
}
