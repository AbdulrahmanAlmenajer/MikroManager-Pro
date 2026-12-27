import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../backup/domain/backup_notifier.dart';
import '../../reports/domain/reports_notifier.dart';
import '../../routers/domain/active_router_provider.dart';
import '../domain/userman_notifier.dart';

/// 5-Step Safe Expired Card Cleanup & User Manager Maintenance Wizard:
/// 1) Local Financial Sync (preserve sales/usage before deletion)
/// 2) Local Backup Export
/// 3) CPU-safe Batched Removal of Expired Cards
/// 4) Rebuild User Manager Database (RouterOS v6)
/// 5) Double-Confirmed Router Reboot
class ExpiredCleanupWizardScreen extends ConsumerStatefulWidget {
  const ExpiredCleanupWizardScreen({super.key});

  /// Identifies User Manager cards that are finished / disabled / expired.
  static bool isExpiredUserMap(Map<String, dynamic> u) {
    final disabled = u['disabled']?.toString().toLowerCase();
    if (disabled == 'true' || disabled == 'yes') return true;

    final actualProfile = u['actual-profile']?.toString().trim() ?? '';
    final uptimeUsed = u['uptime-used']?.toString().trim() ?? '';
    final dlUsed = int.tryParse(u['download-used']?.toString() ?? '0') ?? 0;
    final ulUsed = int.tryParse(u['upload-used']?.toString() ?? '0') ?? 0;
    final hasUsage = (uptimeUsed.isNotEmpty && uptimeUsed != '0s') ||
        (dlUsed + ulUsed > 0);

    // In RouterOS User Manager v6, once a voucher expires its actual-profile
    // clears to empty while uptime-used / bytes remain > 0.
    if (hasUsage && actualProfile.isEmpty) return true;

    final endTime = u['end-time']?.toString().toLowerCase() ?? '';
    if (endTime == 'expired') return true;

    return false;
  }

  @override
  ConsumerState<ExpiredCleanupWizardScreen> createState() =>
      _ExpiredCleanupWizardScreenState();
}

class _ExpiredCleanupWizardScreenState
    extends ConsumerState<ExpiredCleanupWizardScreen> {
  final Set<int> _completedSteps = {};
  int? _runningStep;
  double? _stepProgress;
  String? _statusMessage;
  String? _errorMessage;
  List<Map<String, dynamic>> _expiredUsers = [];
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scanExpiredUsers();
    });
  }

  Future<void> _scanExpiredUsers() async {
    setState(() {
      _isScanning = true;
      _errorMessage = null;
    });
    try {
      final adapter = await ref.read(activeAdapterProvider.future);
      if (adapter == null) {
        if (mounted) {
          setState(() {
            _isScanning = false;
            _statusMessage = 'لا يوجد اتصال نشط بالراوتر للفحص';
          });
        }
        return;
      }
      final allUsers = await adapter.getUserManagerUsers();
      final expired =
          allUsers.where(ExpiredCleanupWizardScreen.isExpiredUserMap).toList();
      if (mounted) {
        setState(() {
          _expiredUsers = expired;
          _isScanning = false;
          _statusMessage =
              'تم فحص ${allUsers.length} كرت • تم العثور على ${expired.length} كرت منتهي/معطل';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isScanning = false;
          _errorMessage = 'تعذر فحص الكروت المنتهية: $e';
        });
      }
    }
  }

  bool _requirePermission(RouterActionPermission perm) {
    final session = ref.read(sessionControllerProvider).session;
    if (session == null) return true;
    final allowed = switch (perm) {
      RouterActionPermission.addCards => session.canAddVouchers,
      RouterActionPermission.printCards => session.canPrintVouchers,
      RouterActionPermission.modifyData => session.canModifyData,
      RouterActionPermission.deleteData => session.canDeleteData,
    };
    if (!allowed) {
      setState(() => _errorMessage = RouterSession.deniedMessageFor(perm));
      return false;
    }
    return true;
  }

  Future<void> _runStep1LocalSync() async {
    setState(() {
      _runningStep = 1;
      _stepProgress = null;
      _errorMessage = null;
      _statusMessage = 'جاري مزامنة وترحيل بيانات الاستخدام والمبيعات محلياً...';
    });
    try {
      final synced = await ref.refresh(honestReportProvider.future);
      if (!mounted) return;
      setState(() {
        _completedSteps.add(1);
        _runningStep = null;
        _statusMessage =
            'تم ترحيل وحفظ الحسابات المالية محلياً بنجاح (${synced.allObservations.length} سجل).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _runningStep = null;
        _errorMessage = 'فشل الترحيل المحلي: $e';
      });
    }
  }

  Future<void> _runStep2Backup() async {
    final connectionId =
        ref.read(sessionControllerProvider).session?.connectionId ?? 1;
    setState(() {
      _runningStep = 2;
      _stepProgress = null;
      _errorMessage = null;
      _statusMessage = 'جاري إنشاء نسخة احتياطية آمنة لبيانات التطبيق...';
    });
    try {
      final res = await ref
          .read(backupNotifierProvider.notifier)
          .exportAppData(connectionId);
      if (!mounted) return;
      if (res.isSuccess) {
        setState(() {
          _completedSteps.add(2);
          _runningStep = null;
          _statusMessage = 'تم حفظ النسخة الاحتياطية بنجاح: ${res.path}';
        });
      } else {
        setState(() {
          _runningStep = null;
          _errorMessage = res.errorMessage ?? 'تعذر إنشاء النسخة الاحتياطية';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _runningStep = null;
        _errorMessage = 'فشل النسخ الاحتياطي: $e';
      });
    }
  }

  Future<void> _runStep3DeleteExpired() async {
    if (!_requirePermission(RouterActionPermission.deleteData)) return;
    if (_expiredUsers.isEmpty) {
      setState(() {
        _completedSteps.add(3);
        _statusMessage = 'لا توجد كروت منتهية للحذف حالياً.';
      });
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد حذف الكروت المنتهية'),
        content: Text(
          'سيتم حذف ${_expiredUsers.length} كرت منتهي/معطل من User Manager على دفعات خفيفة لحماية معالج الراوتر.\n'
          'يُنصح بإتمام الخطوتين 1 و2 أولاً. هل تريد المتابعة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف الآن'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _runningStep = 3;
      _stepProgress = 0.01;
      _errorMessage = null;
      _statusMessage = 'جاري حذف الكروت المنتهية بهدوء لحماية المعالج...';
    });

    try {
      final adapter = await ref.read(activeAdapterProvider.future);
      if (adapter == null) {
        throw Exception('لا يوجد اتصال بالراوتر');
      }

      final total = _expiredUsers.length;
      int deleted = 0;
      for (int i = 0; i < total; i++) {
        final id = _expiredUsers[i]['.id']?.toString() ?? '';
        if (id.isNotEmpty) {
          final ok = await adapter.removeUserManagerUser(id);
          if (ok) deleted++;
        }
        if (!mounted) return;
        setState(() {
          _stepProgress = ((i + 1) / total).clamp(0.01, 1.0);
          _statusMessage = 'تم حذف $deleted من أصل $total كرت منتهي...';
        });
        // Throttle every 10 deletions to avoid MikroTik CPU spikes
        if ((i + 1) % 10 == 0) {
          await Future.delayed(const Duration(milliseconds: 40));
        }
      }

      if (!mounted) return;
      setState(() {
        _expiredUsers = [];
        _completedSteps.add(3);
        _runningStep = null;
        _stepProgress = null;
        _statusMessage = 'اكتمل الحذف الآمن: تم حذف $deleted كرت منتهي بنجاح.';
      });
      ref.read(usermanControllerProvider.notifier).refreshAll();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _runningStep = null;
        _stepProgress = null;
        _errorMessage = 'توقف الحذف بسبب خطأ: $e';
      });
    }
  }

  Future<void> _runStep4RebuildDatabase() async {
    if (!_requirePermission(RouterActionPermission.modifyData)) return;
    setState(() {
      _runningStep = 4;
      _stepProgress = null;
      _errorMessage = null;
      _statusMessage = 'جاري إعادة بناء وضغط قاعدة بيانات User Manager...';
    });
    try {
      final adapter = await ref.read(activeAdapterProvider.future);
      if (adapter == null) {
        throw Exception('لا يوجد اتصال بالراوتر');
      }
      if (adapter.isV7) {
        setState(() {
          _completedSteps.add(4);
          _runningStep = null;
          _statusMessage =
              'RouterOS v7 يدير ضغط قاعدة User Manager تلقائياً (لا حاجة لأمر rebuild).';
        });
        return;
      }
      final res = await adapter.executeSentence(
        ['/tool/user-manager/database/rebuild'],
        commandTimeout: const Duration(seconds: 45),
      );
      if (!mounted) return;
      if (res.isSuccess) {
        setState(() {
          _completedSteps.add(4);
          _runningStep = null;
          _statusMessage = 'تمت إعادة بناء قاعدة بيانات User Manager بنجاح.';
        });
      } else {
        setState(() {
          _runningStep = null;
          _errorMessage =
              res.errorMessage ?? 'تعذر تنفيذ أمر إعادة بناء القاعدة';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _runningStep = null;
        _errorMessage = 'فشلت إعادة بناء القاعدة: $e';
      });
    }
  }

  Future<void> _runStep5RebootRouter() async {
    if (!_requirePermission(RouterActionPermission.modifyData)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.restart_alt_rounded, color: AppColors.danger),
            SizedBox(width: 8),
            Text('تأكيد إعادة تشغيل الراوتر'),
          ],
        ),
        content: const Text(
          'سيتم إعادة تشغيل راوتر MikroTik وسينقطع الاتصال مؤقتاً عن المشتركين لحوالي دقيقة.\n'
          'هل أنت متأكد من المتابعة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إعادة التشغيل الآن'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _runningStep = 5;
      _errorMessage = null;
      _statusMessage = 'جاري إرسال أمر إعادة التشغيل إلى الراوتر...';
    });
    try {
      final adapter = await ref.read(activeAdapterProvider.future);
      if (adapter == null) throw Exception('لا يوجد اتصال بالراوتر');
      await adapter.executeSentence(
        ['/system/reboot'],
        commandTimeout: const Duration(seconds: 10),
      );
      if (!mounted) return;
      setState(() {
        _completedSteps.add(5);
        _runningStep = null;
        _statusMessage = 'تم إرسال أمر إعادة التشغيل بنجاح.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _runningStep = null;
        _errorMessage = 'تعذر إرسال أمر إعادة التشغيل: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final brandPreset = ref.watch(brandPresetProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final busy = _runningStep != null || _isScanning;

    return Scaffold(
      appBar: AppBar(
        title: const Text('حذف الكروت المنتهية والصيانة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'إعادة فحص الكروت المنتهية',
            onPressed: busy ? null : _scanExpiredUsers,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Summary Banner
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
                        child: const Icon(Icons.cleaning_services_rounded,
                            color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'معالج الصيانة الآمن (5 خطوات)',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _isScanning
                                  ? 'جاري فحص الكروت المنتهية...'
                                  : 'الكروت المنتهية/المعطلة المكتشفة: ${_expiredUsers.length}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_completedSteps.length} / 5',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (_statusMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: brandPreset.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: brandPreset.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (_runningStep != null || _isScanning)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            else
                              Icon(Icons.info_outline_rounded,
                                  size: 18, color: brandPreset.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _statusMessage!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_stepProgress != null) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: _stepProgress,
                              minHeight: 7,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                if (_errorMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            color: AppColors.danger, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                _buildStepCard(
                  stepNumber: 1,
                  title: 'ترحيل محلي للحسابات المالية',
                  subtitle:
                      'حفظ سجل الكروت المستخدمة والمبيعات في قاعدة التطبيق قبل الحذف.',
                  icon: Icons.sync_alt_rounded,
                  color: const Color(0xFF0284C7),
                  buttonLabel: 'ترحيل الآن',
                  isDark: isDark,
                  disabled: busy,
                  onRun: _runStep1LocalSync,
                ),
                _buildStepCard(
                  stepNumber: 2,
                  title: 'أخذ نسخة احتياطية',
                  subtitle:
                      'تصدير نسخة احتياطية مشفرة البصمة (SHA-256) لبيانات التطبيق.',
                  icon: Icons.backup_rounded,
                  color: const Color(0xFF0D9488),
                  buttonLabel: 'نسخ احتياطي',
                  isDark: isDark,
                  disabled: busy,
                  onRun: _runStep2Backup,
                ),
                _buildStepCard(
                  stepNumber: 3,
                  title: 'حذف الكروت المنتهية (${_expiredUsers.length})',
                  subtitle:
                      'حذف الكروت المنتهية والمعطّلة على دفعات خفيفة لتخفيف حمل المعالج.',
                  icon: Icons.delete_sweep_rounded,
                  color: const Color(0xFFDC2626),
                  buttonLabel: 'حذف المنتهية',
                  isDark: isDark,
                  disabled: busy,
                  onRun: _runStep3DeleteExpired,
                ),
                _buildStepCard(
                  stepNumber: 4,
                  title: 'إعادة بناء قاعدة User Manager',
                  subtitle:
                      'ضغط وتنظيم قاعدة بيانات User Manager وتحرير المساحة المهدرة.',
                  icon: Icons.storage_rounded,
                  color: const Color(0xFFD97706),
                  buttonLabel: 'إعادة البناء',
                  isDark: isDark,
                  disabled: busy,
                  onRun: _runStep4RebuildDatabase,
                ),
                _buildStepCard(
                  stepNumber: 5,
                  title: 'إعادة تشغيل الراوتر',
                  subtitle:
                      'إعادة تشغيل MikroTik لتنشيط الذاكرة بعد التنظيف (اختياري).',
                  icon: Icons.restart_alt_rounded,
                  color: const Color(0xFF7C3AED),
                  buttonLabel: 'إعادة تشغيل',
                  isDark: isDark,
                  disabled: busy,
                  onRun: _runStep5RebootRouter,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepCard({
    required int stepNumber,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required String buttonLabel,
    required bool isDark,
    required bool disabled,
    required VoidCallback onRun,
  }) {
    final isDone = _completedSteps.contains(stepNumber);
    final isRunning = _runningStep == stepNumber;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDone
              ? AppColors.success.withValues(alpha: 0.45)
              : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor:
                  (isDone ? AppColors.success : color).withValues(alpha: 0.14),
              child: isDone
                  ? const Icon(Icons.check_rounded, color: AppColors.success)
                  : Text(
                      '$stepNumber',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 15, color: color),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white60 : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDone ? AppColors.success : color,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 36),
              ),
              onPressed: disabled ? null : onRun,
              child: isRunning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      isDone ? 'مكتمل' : buttonLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
