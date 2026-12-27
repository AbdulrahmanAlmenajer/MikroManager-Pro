import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../routers/domain/active_router_provider.dart';
import '../../vouchers/presentation/quick_share_card_sheet.dart';
import '../domain/um_profile_model.dart';
import '../domain/userman_notifier.dart';

/// Zero-load instant 3-column operator hub for User Manager services.
class UsermanHubScreen extends ConsumerWidget {
  const UsermanHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).session;
    final brandPreset = ref.watch(brandPresetProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final items = <_HubTile>[
      _HubTile(
        title: 'إضافة كروت',
        subtitle: 'توليد دفعة وطباعة',
        icon: Icons.add_card_rounded,
        color: brandPreset.primary,
        onTap: () {
          if (_blockIfDenied(
              context, session, RouterActionPermission.addCards)) {
            return;
          }
          context.push('/vouchers/generate?isUserManager=true');
        },
      ),
      _HubTile(
        title: 'إدارة الكروت',
        subtitle: 'بحث وتصفية وحذف',
        icon: Icons.credit_card_rounded,
        color: const Color(0xFF0284C7),
        onTap: () => context.push('/userman?tab=0'),
      ),
      _HubTile(
        title: 'إدارة الباقات',
        subtitle: 'السرعات والأسعار',
        icon: Icons.inventory_2_rounded,
        color: const Color(0xFF0D9488),
        onTap: () => context.push('/userman?tab=1'),
      ),
      _HubTile(
        title: '⚡ كروت مستعجلة',
        subtitle: 'توليد فوري ومشاركة',
        icon: Icons.bolt_rounded,
        color: const Color(0xFFD97706),
        highlight: true,
        onTap: () {
          if (_blockIfDenied(
              context, session, RouterActionPermission.addCards)) {
            return;
          }
          _showUrgentCardsSheet(context, ref);
        },
      ),
      _HubTile(
        title: 'إضافة كرت واحد',
        subtitle: 'إنشاء وتفعيل مباشر',
        icon: Icons.person_add_alt_1_rounded,
        color: const Color(0xFF059669),
        onTap: () {
          if (_blockIfDenied(
              context, session, RouterActionPermission.addCards)) {
            return;
          }
          _showSingleCardDialog(context, ref);
        },
      ),
      _HubTile(
        title: 'حذف المنتهية',
        subtitle: 'معالج صيانة 5 خطوات',
        icon: Icons.cleaning_services_rounded,
        color: const Color(0xFFDC2626),
        onTap: () => context.push('/userman/cleanup'),
      ),
      _HubTile(
        title: 'تقارير الدفعات',
        subtitle: 'أرشيف ملفات PDF',
        icon: Icons.picture_as_pdf_rounded,
        color: const Color(0xFF7C3AED),
        onTap: () => context.push('/pdf-archive'),
      ),
      _HubTile(
        title: 'فحص كرت',
        subtitle: 'استعلام وتشخيص سريع',
        icon: Icons.qr_code_scanner_rounded,
        color: const Color(0xFF2563EB),
        onTap: () => _showQuickCardLookupDialog(context),
      ),
      _HubTile(
        title: 'النسخ الاحتياطية',
        subtitle: 'حفظ واستعادة البيانات',
        icon: Icons.backup_rounded,
        color: const Color(0xFFCA8A04),
        onTap: () => context.push('/backup'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('خدمات اليوزرمنجر'),
        actions: [
          IconButton(
            icon: const Icon(Icons.health_and_safety_outlined),
            tooltip: 'فاحص صحة User Manager',
            onPressed: () => context.push('/um-diagnostic'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Compact Status Header
                Container(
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
                        child: const Icon(Icons.manage_accounts_rounded,
                            color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'مركز عمليات User Manager',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15.5,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              session == null
                                  ? 'وصول سريع لجميع أدوات الكروت والصيانة دون تحميل مسبق'
                                  : 'الراوتر: ${session.host} • المستخدم: ${session.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.16),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                        ),
                        onPressed: () => context.push('/userman?tab=2'),
                        child: const Text('الجلسات',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (session?.isReadOnly == true) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.45)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 18, color: AppColors.warning),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'الحساب الحالي بصلاحية قراءة فقط — عمليات الإضافة والحذف محمية تلقائياً.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 3-Column Services Grid
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 780
                        ? 4
                        : (constraints.maxWidth >= 520 ? 3 : 3);
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: items.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio:
                            constraints.maxWidth >= 520 ? 1.15 : 0.94,
                      ),
                      itemBuilder: (context, idx) {
                        final item = items[idx];
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: item.onTap,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 10),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1E293B)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: item.highlight
                                    ? item.color.withValues(alpha: 0.55)
                                    : (isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFE2E8F0)),
                                width: item.highlight ? 1.4 : 1,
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
                                    color: item.color.withValues(alpha: 0.14),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(item.icon,
                                      size: 22, color: item.color),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isDark
                                        ? Colors.white60
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _blockIfDenied(
    BuildContext context,
    RouterSession? session,
    RouterActionPermission permission,
  ) {
    if (session == null) return false;
    final allowed = switch (permission) {
      RouterActionPermission.addCards => session.canAddVouchers,
      RouterActionPermission.printCards => session.canPrintVouchers,
      RouterActionPermission.modifyData => session.canModifyData,
      RouterActionPermission.deleteData => session.canDeleteData,
    };
    if (!allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(RouterSession.deniedMessageFor(permission)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return true;
    }
    return false;
  }

  Future<void> _showQuickCardLookupDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary),
            SizedBox(width: 8),
            Text('فحص كرت سريع'),
          ],
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'رقم الكرت / اسم المستخدم',
            hintText: 'مثال: 75481920',
            prefixIcon: Icon(Icons.search),
          ),
          onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('فحص الآن'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (submitted != null && submitted.isNotEmpty && context.mounted) {
      context.push('/card-inquiry?card=${Uri.encodeComponent(submitted)}');
    }
  }

  Future<void> _showSingleCardDialog(
      BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _SingleCardCreatorDialog(),
    );
  }

  Future<void> _showUrgentCardsSheet(
      BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _UrgentCardsBottomSheet(),
    );
  }
}

class _HubTile {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool highlight;
  final VoidCallback onTap;

  const _HubTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.highlight = false,
    required this.onTap,
  });
}

/// Clean dialog to create and activate a single User Manager card immediately.
class _SingleCardCreatorDialog extends ConsumerStatefulWidget {
  const _SingleCardCreatorDialog();

  @override
  ConsumerState<_SingleCardCreatorDialog> createState() =>
      _SingleCardCreatorDialogState();
}

class _SingleCardCreatorDialogState
    extends ConsumerState<_SingleCardCreatorDialog> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  String? _selectedProfile;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _userCtrl.text = _generateQuickCode(8);
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  static String _generateQuickCode(int length) {
    const chars = '23456789';
    final rand = Random.secure();
    return List.generate(length, (_) => chars[rand.nextInt(chars.length)])
        .join();
  }

  @override
  Widget build(BuildContext context) {
    final umState = ref.watch(usermanControllerProvider);
    final profiles = umState.parsedProfiles;
    if (_selectedProfile == null && profiles.isNotEmpty) {
      _selectedProfile = profiles.first.name;
    }

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF059669)),
          SizedBox(width: 8),
          Text('إضافة كرت واحد'),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _userCtrl,
              decoration: InputDecoration(
                labelText: 'رقم الكرت (Username)',
                prefixIcon: const Icon(Icons.credit_card_rounded),
                suffixIcon: IconButton(
                  tooltip: 'توليد رقم عشوائي',
                  icon: const Icon(Icons.casino_outlined),
                  onPressed: () =>
                      setState(() => _userCtrl.text = _generateQuickCode(8)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passCtrl,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور (اختياري)',
                hintText: 'اتركه فارغاً للدخول بكود فقط',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
            const SizedBox(height: 10),
            if (profiles.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _selectedProfile,
                decoration: const InputDecoration(
                  labelText: 'الباقة (Profile)',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
                items: profiles
                    .map(
                      (p) => DropdownMenuItem(
                        value: p.name,
                        child: Text(
                          p.price > 0
                              ? '${p.displayName} (${p.price.round()} ر.ي)'
                              : p.displayName,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _selectedProfile = v),
              )
            else
              TextField(
                onChanged: (v) => _selectedProfile = v.trim(),
                decoration: const InputDecoration(
                  labelText: 'اسم الباقة (Profile)',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: _commentCtrl,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                prefixIcon: Icon(Icons.note_outlined),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style:
                      const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton.icon(
          onPressed: _isSaving ? null : () => _submit(profiles),
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: const Text('إنشاء وتفعيل'),
        ),
      ],
    );
  }

  Future<void> _submit(List<UmProfileModel> profiles) async {
    final username = _userCtrl.text.trim();
    if (username.isEmpty) {
      setState(() => _error = 'يرجى إدخال رقم الكرت');
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });

    final ok = await ref.read(usermanControllerProvider.notifier).addUser(
          username: username,
          password: _passCtrl.text.trim(),
          profile: _selectedProfile,
          comment: _commentCtrl.text.trim().isEmpty
              ? 'single-card'
              : _commentCtrl.text.trim(),
        );

    if (!mounted) return;
    if (ok) {
      final matched = profiles.cast<UmProfileModel?>().firstWhere(
            (p) => p?.name == _selectedProfile,
            orElse: () => null,
          );
      Navigator.pop(context);
      await QuickShareCardSheet.show(
        context,
        username: username,
        password: _passCtrl.text.trim(),
        profile: _selectedProfile ?? 'default',
        price: matched?.price ?? 0,
        cardType: 'usermanager',
      );
    } else {
      setState(() {
        _isSaving = false;
        _error = ref.read(usermanControllerProvider).errorMessage ??
            'تعذر إنشاء الكرت على الراوتر';
      });
    }
  }
}

/// 1-tap urgent cards generator sheet: pick profile & 1/5/10/20 cards -> instant upload & share.
class _UrgentCardsBottomSheet extends ConsumerStatefulWidget {
  const _UrgentCardsBottomSheet();

  @override
  ConsumerState<_UrgentCardsBottomSheet> createState() =>
      _UrgentCardsBottomSheetState();
}

class _UrgentCardsBottomSheetState
    extends ConsumerState<_UrgentCardsBottomSheet> {
  String? _selectedProfile;
  int _count = 5;
  int _codeLength = 8;
  bool _isRunning = false;
  int _uploaded = 0;
  String? _error;
  final List<String> _createdCodes = [];

  static const _counts = [1, 5, 10, 20];
  static const _lengths = [6, 8, 10];

  String _nextCode() {
    // Exclude confusing characters (0, 1) for instant readability
    const digits = '23456789';
    final rand = Random.secure();
    return List.generate(
            _codeLength, (_) => digits[rand.nextInt(digits.length)])
        .join();
  }

  Future<void> _generateAndUpload() async {
    final session = ref.read(sessionControllerProvider).session;
    if (session != null && !session.canAddVouchers) {
      setState(() => _error =
          RouterSession.deniedMessageFor(RouterActionPermission.addCards));
      return;
    }
    final adapter = await ref.read(activeAdapterProvider.future);
    if (adapter == null) {
      setState(() => _error = 'لا يوجد اتصال نشط بالراوتر حالياً');
      return;
    }
    if (_selectedProfile == null || _selectedProfile!.isEmpty) {
      setState(() => _error = 'يرجى اختيار الباقة أولاً');
      return;
    }

    setState(() {
      _isRunning = true;
      _uploaded = 0;
      _error = null;
      _createdCodes.clear();
    });

    final used = <String>{};
    for (int i = 0; i < _count; i++) {
      String code;
      do {
        code = _nextCode();
      } while (!used.add(code));

      try {
        final ok = await adapter.addUserManagerUser(
          username: code,
          password: '',
          profile: _selectedProfile,
          comment: 'urgent-card',
        );
        if (ok) {
          _createdCodes.add(code);
        }
      } catch (e) {
        _error = 'توقف الرفع عند الكرت ${i + 1}: $e';
        break;
      }

      if (!mounted) return;
      setState(() => _uploaded = i + 1);
      // Lightweight throttle to protect MikroTik CPU
      await Future.delayed(const Duration(milliseconds: 25));
    }

    if (mounted) {
      setState(() => _isRunning = false);
      if (_createdCodes.isNotEmpty) {
        ref.read(usermanControllerProvider.notifier).refreshAll();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final umState = ref.watch(usermanControllerProvider);
    final profiles = umState.parsedProfiles;
    if (_selectedProfile == null && profiles.isNotEmpty) {
      _selectedProfile = profiles.first.name;
    }
    final selectedModel = profiles.cast<UmProfileModel?>().firstWhere(
          (p) => p?.name == _selectedProfile,
          orElse: () => null,
        );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          4,
          18,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.bolt_rounded, color: Color(0xFFD97706), size: 24),
                SizedBox(width: 8),
                Text(
                  'توليد كروت مستعجلة (1-Tap)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (profiles.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _selectedProfile,
                decoration: const InputDecoration(
                  labelText: 'اختر الباقة',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
                items: profiles
                    .map(
                      (p) => DropdownMenuItem(
                        value: p.name,
                        child: Text(
                          p.price > 0
                              ? '${p.displayName} (${p.price.round()} ر.ي)'
                              : p.displayName,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _isRunning
                    ? null
                    : (v) => setState(() => _selectedProfile = v),
              )
            else
              TextField(
                enabled: !_isRunning,
                onChanged: (v) => _selectedProfile = v.trim(),
                decoration: const InputDecoration(
                  labelText: 'اسم الباقة (Profile)',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('العدد:',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(width: 10),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    children: _counts.map((c) {
                      return ChoiceChip(
                        label: Text('$c'),
                        selected: _count == c,
                        onSelected: _isRunning
                            ? null
                            : (_) => setState(() => _count = c),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('الطول:',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(width: 10),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    children: _lengths.map((len) {
                      return ChoiceChip(
                        label: Text('$len أرقام'),
                        selected: _codeLength == len,
                        onSelected: _isRunning
                            ? null
                            : (_) => setState(() => _codeLength = len),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
            if (_isRunning) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: _count > 0 ? (_uploaded / _count).clamp(0.01, 1.0) : null,
              ),
              const SizedBox(height: 6),
              Text(
                'جاري الرفع للراوتر: $_uploaded / $_count',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style:
                      const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
            if (_createdCodes.isNotEmpty && !_isRunning) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.check_circle_rounded,
                            color: AppColors.success, size: 18),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'تم إنشاء ${_createdCodes.length} كرت بنجاح',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: _createdCodes.join('\n')),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ جميع الكروت إلى الحافظة'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('نسخ الكل'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _createdCodes.take(10).map((code) {
                        return ActionChip(
                          avatar: const Icon(Icons.share_rounded, size: 14),
                          label: Text(
                            code,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: () => QuickShareCardSheet.show(
                            context,
                            username: code,
                            profile: _selectedProfile ?? 'default',
                            price: selectedModel?.price ?? 0,
                            cardType: 'usermanager',
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              onPressed: _isRunning ? null : _generateAndUpload,
              icon: const Icon(Icons.bolt_rounded),
              label: Text(
                _isRunning
                    ? 'جاري التنفيذ...'
                    : 'توليد ورفع $_count كروت الآن',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
