import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/database/app_database.dart';
import '../../../core/session/session_controller.dart';
import '../data/resellers_repository.dart';

final _resellersStreamProvider =
    StreamProvider.family<List<ResellersTableData>, int>((ref, connId) {
  return ref.watch(resellersRepositoryProvider).watchResellers(connId);
});

final _resellerBalancesProvider =
    FutureProvider.family<List<ResellerBalance>, int>((ref, resellerId) {
  return ref.watch(resellersRepositoryProvider).getResellerBalances(resellerId);
});

final _resellerAllocationsStreamProvider =
    StreamProvider.family<List<ResellerAllocationsTableData>, int>(
        (ref, resellerId) {
  return ref.watch(resellersRepositoryProvider).watchAllocations(resellerId);
});

final _resellerSettlementsStreamProvider =
    StreamProvider.family<List<ResellerSettlementsTableData>, int>(
        (ref, resellerId) {
  return ref.watch(resellersRepositoryProvider).watchSettlements(resellerId);
});

/// Resellers & Shop Credit Ledger Screen (موزعين الكروت ودفتر حساب البقالات).
class ResellersScreen extends ConsumerStatefulWidget {
  const ResellersScreen({super.key});

  @override
  ConsumerState<ResellersScreen> createState() => _ResellersScreenState();
}

class _ResellersScreenState extends ConsumerState<ResellersScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider).session;
    final connectionId = session?.connectionId ?? 1;
    final brandPreset = ref.watch(brandPresetProvider);
    final resellersAsync = ref.watch(_resellersStreamProvider(connectionId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('موزعين الكروت ودفتر البقالات'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: brandPreset.primary,
        foregroundColor: Colors.white,
        onPressed: () => _showAddResellerDialog(context, connectionId),
        icon: const Icon(Icons.store_mall_directory_rounded),
        label: const Text('إضافة موزع / بقالة',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: resellersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('تعذر تحميل قائمة الموزعين: $e')),
        data: (resellers) {
          final filtered = _query.isEmpty
              ? resellers
              : resellers.where((r) {
                  final q = _query.toLowerCase();
                  return r.name.toLowerCase().contains(q) ||
                      r.phone.toLowerCase().contains(q) ||
                      r.notes.toLowerCase().contains(q);
                }).toList();

          return Column(
            children: [
              // Summary Header Card
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: brandPreset.gradientColors,
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.storefront_rounded,
                                color: Colors.white, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'إدارة حسابات نقاط البيع والموزعين',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'إجمالي الموزعين والبقالات المسجلة: ${resellers.length}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Search Field
              if (resellers.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'بحث باسم البقالة أو الموزع أو الرقم...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                )
                              : null,
                          isDense: true,
                        ),
                        onChanged: (v) => setState(() => _query = v.trim()),
                      ),
                    ),
                  ),
                ),

              // List
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.store_outlined,
                                size: 64,
                                color: AppColors.textSecondary
                                    .withValues(alpha: 0.45),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                resellers.isEmpty
                                    ? 'لا يوجد موزعون أو بقالات مسجلة بعد'
                                    : 'لا توجد نتائج مطابقة للبحث',
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'أضف نقطة بيع لتسجيل عهد الكروت والتحصيلات النقدية وحساب المتبقي تلقائياً.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 96),
                        itemCount: filtered.length,
                        itemBuilder: (context, idx) {
                          final reseller = filtered[idx];
                          return Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 960),
                              child: _ResellerLedgerCard(
                                reseller: reseller,
                                isDark: isDark,
                                accent: brandPreset.primary,
                                onAllocate: () => _showAllocateDialog(
                                    context, reseller),
                                onSettle: () =>
                                    _showSettlementDialog(context, reseller),
                                onViewLedger: () =>
                                    _showLedgerSheet(context, reseller),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showAddResellerDialog(
      BuildContext context, int connectionId) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.store_mall_directory_rounded, color: AppColors.primary),
            SizedBox(width: 8),
            Text('إضافة موزع / بقالة'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'اسم الموزع أو البقالة *',
                  hintText: 'مثال: بقالة الأمانة',
                  prefixIcon: Icon(Icons.store_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم الجوال (اختياري)',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'العنوان أو ملاحظات (اختياري)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (saved == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(resellersRepositoryProvider).addReseller(
            connectionId: connectionId,
            name: nameCtrl.text.trim(),
            phone: phoneCtrl.text.trim(),
            notes: notesCtrl.text.trim(),
          );
    }
    nameCtrl.dispose();
    phoneCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _showAllocateDialog(
      BuildContext context, ResellersTableData reseller) async {
    final profileCtrl = TextEditingController(text: '200');
    final qtyCtrl = TextEditingController(text: '50');
    final priceCtrl = TextEditingController(text: '200');
    String currency = 'YER';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('تسليم عهدة كروت — ${reseller.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: profileCtrl,
                  decoration: const InputDecoration(
                    labelText: 'فئة / باقة الكروت',
                    prefixIcon: Icon(Icons.inventory_2_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        decoration: const InputDecoration(
                          labelText: 'الكمية',
                          prefixIcon: Icon(Icons.layers_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'سعر الكرت',
                          prefixIcon: Icon(Icons.payments_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: currency,
                  decoration: const InputDecoration(
                    labelText: 'العملة',
                    prefixIcon: Icon(Icons.currency_exchange_rounded),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'YER', child: Text('ريال يمني (YER)')),
                    DropdownMenuItem(value: 'SAR', child: Text('ريال سعودي (SAR)')),
                    DropdownMenuItem(value: 'USD', child: Text('دولار (USD)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => currency = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تسجيل العهدة'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
      final unitPrice = double.tryParse(priceCtrl.text.trim()) ?? 0;
      if (qty > 0 && unitPrice > 0) {
        await ref.read(resellersRepositoryProvider).allocateVouchers(
              resellerId: reseller.id,
              batchId: 'MANUAL-${DateTime.now().millisecondsSinceEpoch}',
              profile: profileCtrl.text.trim().isEmpty
                  ? 'كروت'
                  : profileCtrl.text.trim(),
              quantity: qty,
              currency: currency,
              unitPrice: unitPrice,
            );
        ref.invalidate(_resellerBalancesProvider(reseller.id));
      }
    }
    profileCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
  }

  Future<void> _showSettlementDialog(
      BuildContext context, ResellersTableData reseller) async {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String currency = 'YER';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('تحصيل دفعة نقدية — ${reseller.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'المبلغ المستلم *',
                    prefixIcon: Icon(Icons.attach_money_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: currency,
                  decoration: const InputDecoration(
                    labelText: 'العملة',
                    prefixIcon: Icon(Icons.currency_exchange_rounded),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'YER', child: Text('ريال يمني (YER)')),
                    DropdownMenuItem(value: 'SAR', child: Text('ريال سعودي (SAR)')),
                    DropdownMenuItem(value: 'USD', child: Text('دولار (USD)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => currency = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة (اختياري)',
                    hintText: 'مثال: تسديد نقدي مساءً',
                    prefixIcon: Icon(Icons.note_outlined),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppColors.addGreen),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تسجيل التحصيل'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
      if (amount > 0) {
        await ref.read(resellersRepositoryProvider).addSettlement(
              resellerId: reseller.id,
              currency: currency,
              amountPaid: amount,
              notes: notesCtrl.text.trim(),
            );
        ref.invalidate(_resellerBalancesProvider(reseller.id));
      }
    }
    amountCtrl.dispose();
    notesCtrl.dispose();
  }

  void _showLedgerSheet(BuildContext context, ResellersTableData reseller) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ResellerStatementSheet(reseller: reseller),
    );
  }
}

class _ResellerLedgerCard extends ConsumerWidget {
  final ResellersTableData reseller;
  final bool isDark;
  final Color accent;
  final VoidCallback onAllocate;
  final VoidCallback onSettle;
  final VoidCallback onViewLedger;

  const _ResellerLedgerCard({
    required this.reseller,
    required this.isDark,
    required this.accent,
    required this.onAllocate,
    required this.onSettle,
    required this.onViewLedger,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balancesAsync = ref.watch(_resellerBalancesProvider(reseller.id));
    final fmt = NumberFormat('#,##0');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: accent.withValues(alpha: 0.14),
                  foregroundColor: accent,
                  child: const Icon(Icons.storefront_rounded),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reseller.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      if (reseller.phone.isNotEmpty ||
                          reseller.notes.isNotEmpty)
                        Text(
                          [
                            if (reseller.phone.isNotEmpty) reseller.phone,
                            if (reseller.notes.isNotEmpty) reseller.notes,
                          ].join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5, color: AppColors.textSecondary),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'كشف الحساب',
                  icon: const Icon(Icons.receipt_long_rounded),
                  onPressed: onViewLedger,
                ),
              ],
            ),
            const SizedBox(height: 10),
            balancesAsync.when(
              loading: () => const LinearProgressIndicator(minHeight: 3),
              error: (_, __) => const SizedBox.shrink(),
              data: (balances) {
                if (balances.isEmpty) {
                  return const Text(
                    'لا توجد حركات مالية مسجلة لهذا الموزع بعد.',
                    style:
                        TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: balances.map((b) {
                    final debt = b.remainingDebt;
                    final isDue = debt > 0;
                    final badgeColor =
                        isDue ? AppColors.danger : AppColors.addGreen;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: badgeColor.withValues(alpha: 0.35)),
                      ),
                      child: Text(
                        '${b.currency}: المسلّم ${fmt.format(b.totalAllocated.round())} • '
                        'المحصّل ${fmt.format(b.totalSettled.round())} • '
                        'المتبقي ${fmt.format(debt.round())}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const Divider(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: onAllocate,
                    icon: const Icon(Icons.add_card_rounded, size: 17),
                    label: const Text('تسليم عهدة',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.addGreen,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: onSettle,
                    icon: const Icon(Icons.payments_rounded, size: 17),
                    label: const Text('تحصيل دفعة',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ResellerStatementSheet extends ConsumerWidget {
  final ResellersTableData reseller;
  const _ResellerStatementSheet({required this.reseller});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allocAsync =
        ref.watch(_resellerAllocationsStreamProvider(reseller.id));
    final settAsync =
        ref.watch(_resellerSettlementsStreamProvider(reseller.id));
    final fmt = NumberFormat('#,##0');
    final dateFmt = DateFormat('yyyy/MM/dd HH:mm');

    return DefaultTabController(
      length: 2,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.68,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long_rounded,
                      color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'كشف حساب: ${reseller.name}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
            const TabBar(
              tabs: [
                Tab(text: 'العهد المسلّمة'),
                Tab(text: 'التحصيلات النقدية'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  allocAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (rows) {
                      if (rows.isEmpty) {
                        return const Center(
                            child: Text('لا توجد عهد كروت مسجلة'));
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final a = rows[i];
                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.credit_card_rounded, size: 18),
                            ),
                            title: Text(
                              'فئة ${a.profile} × ${a.quantity} كرت',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(dateFmt.format(a.allocatedAt)),
                            trailing: Text(
                              '${fmt.format(a.totalValue.round())} ${a.currency}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.danger),
                            ),
                          );
                        },
                      );
                    },
                  ),
                  settAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (rows) {
                      if (rows.isEmpty) {
                        return const Center(
                            child: Text('لا توجد تحصيلات نقدية مسجلة'));
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final s = rows[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  AppColors.addGreen.withValues(alpha: 0.14),
                              foregroundColor: AppColors.addGreen,
                              child:
                                  const Icon(Icons.payments_rounded, size: 18),
                            ),
                            title: Text(
                              s.notes.isNotEmpty ? s.notes : 'تحصيل نقدي',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(dateFmt.format(s.settledAt)),
                            trailing: Text(
                              '+${fmt.format(s.amountPaid.round())} ${s.currency}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.addGreen),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
