import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/session/session_controller.dart';
import '../../dashboard/domain/dashboard_notifier.dart';
import '../data/expenses_repository.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  String _selectedCategory = 'الكل';

  @override
  Widget build(BuildContext context) {
    final expensesAsync = ref.watch(expensesListProvider);
    final kpiAsync = ref.watch(dashboardKpiProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final numFmt = NumberFormat('#,##0');

    final totalSales = kpiAsync.valueOrNull?.totalSalesAmount ?? 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('المصروفات وصافي الربح'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: () {
              ref.invalidate(expensesListProvider);
              ref.invalidate(dashboardKpiProvider);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddExpenseDialog(context),
        backgroundColor: const Color(0xFF0E6E74),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('تسجيل مصروف',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: expensesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('تعذر تحميل المصروفات: $e')),
        data: (allExpenses) {
          final totalExpenses =
              allExpenses.fold<double>(0.0, (acc, e) => acc + e.amount);
          final netProfit = totalSales - totalExpenses;

          final filtered = _selectedCategory == 'الكل'
              ? allExpenses
              : allExpenses
                  .where((e) => e.category == _selectedCategory)
                  .toList();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
                children: [
                  // Summary Strip (Sales vs Expenses vs Net Profit)
                  Row(
                    children: [
                      Expanded(
                        child: _summaryTile(
                          label: 'إجمالي المبيعات',
                          value: '${numFmt.format(totalSales.round())} ر.ي',
                          color: AppColors.addGreen,
                          icon: Icons.trending_up_rounded,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _summaryTile(
                          label: 'إجمالي المصروفات',
                          value: '${numFmt.format(totalExpenses.round())} ر.ي',
                          color: AppColors.danger,
                          icon: Icons.trending_down_rounded,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _summaryTile(
                          label: 'صافي الربح',
                          value: '${numFmt.format(netProfit.round())} ر.ي',
                          color: netProfit >= 0
                              ? const Color(0xFF0284C7)
                              : AppColors.danger,
                          icon: Icons.account_balance_rounded,
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Category Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final cat in ['الكل', ...ExpensesRepository.categories])
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: ChoiceChip(
                              label: Text(cat,
                                  style: const TextStyle(fontSize: 12)),
                              selected: _selectedCategory == cat,
                              selectedColor: const Color(0xFF0E6E74),
                              labelStyle: TextStyle(
                                color: _selectedCategory == cat
                                    ? Colors.white
                                    : theme.colorScheme.onSurface,
                                fontWeight: _selectedCategory == cat
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = cat),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (filtered.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 36, horizontal: 16),
                        child: Column(
                          children: [
                            Icon(Icons.receipt_long_outlined,
                                size: 52,
                                color: AppColors.textSecondary
                                    .withValues(alpha: 0.5)),
                            const SizedBox(height: 10),
                            const Text(
                              'لا توجد مصروفات مسجلة في هذا التصنيف',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'سجّل مصاريف الخطوط، الصيانة، والكهرباء لحساب صافي أرباح شبكتك بدقة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    for (final item in filtered)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                AppColors.danger.withValues(alpha: 0.12),
                            child: const Icon(Icons.receipt_outlined,
                                color: AppColors.danger, size: 20),
                          ),
                          title: Text(
                            item.title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${item.category} • ${DateFormat('yyyy/MM/dd HH:mm').format(item.spentAt)}'
                            '${item.note != null ? '\n${item.note}' : ''}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${numFmt.format(item.amount.round())} ر.ي',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.danger,
                                  fontSize: 13.5,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    size: 20, color: AppColors.textSecondary),
                                onPressed: () async {
                                  await ref
                                      .read(expensesRepositoryProvider)
                                      .deleteExpense(item.id);
                                  ref.invalidate(expensesListProvider);
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _summaryTile({
    required String label,
    required String value,
    required Color color,
    required IconData icon,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 10.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddExpenseDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String category = ExpensesRepository.categories.first;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('تسجيل مصروف جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'وصف المصروف (مثل: اشتراك خط ألياف)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: category,
                  decoration: const InputDecoration(
                    labelText: 'التصنيف',
                    isDense: true,
                  ),
                  items: ExpensesRepository.categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlgState(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'المبلغ (ر.ي)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة (اختياري)',
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
                if (title.isEmpty || amount <= 0) return;
                final connId =
                    ref.read(sessionControllerProvider).session?.connectionId ??
                        1;
                await ref.read(expensesRepositoryProvider).addExpense(
                      connectionId: connId,
                      title: title,
                      category: category,
                      amount: amount,
                      note: noteCtrl.text.trim(),
                    );
                ref.invalidate(expensesListProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('حفظ المصروف'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    amountCtrl.dispose();
    noteCtrl.dispose();
  }
}
