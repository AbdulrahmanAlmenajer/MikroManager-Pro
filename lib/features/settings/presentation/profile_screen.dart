import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';

/// Displays active MikroTik account profile, router info, exact granted
/// RouterOS policies, and live action permission matrix.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).session;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('الملف الشخصي وصلاحيات الحساب')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Account Header Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F766E), Color(0xFF1D64D8)],
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      child: const Icon(Icons.person_rounded,
                          size: 32, color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session?.username ?? 'غير متصل',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            session != null
                                ? '${session.host}:${session.port} • ${session.boardName}'
                                : 'لا توجد جلسة نشطة',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _roleLabel(session?.role),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Permissions Matrix
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.verified_user_outlined,
                              color: AppColors.primary, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'مصفوفة صلاحيات الحساب الحالية',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      _permRow(
                          'عرض التقارير ومراقبة الشبكة', session != null),
                      _permRow(
                          'إضافة وتوليد الكروت', session?.canAddVouchers ?? false),
                      _permRow(
                          'طباعة الكروت وتصديرها', session?.canPrintVouchers ?? false),
                      _permRow(
                          'تعديل إعدادات وبيانات الراوتر', session?.canModifyData ?? false),
                      _permRow(
                          'حذف الكروت أو إنهاء الجلسات', session?.canDeleteData ?? false),
                      if (session != null &&
                          session.grantedPolicies.isNotEmpty) ...[
                        const Divider(height: 20),
                        const Text(
                          'سياسات MikroTik الممنوحة للمجموعة:',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: session.grantedPolicies
                              .map(
                                (p) => Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(p,
                                      style: const TextStyle(
                                          fontSize: 11.5,
                                          fontFamily: 'monospace')),
                                  backgroundColor: isDark
                                      ? const Color(0xFF1E293B)
                                      : const Color(0xFFF1F5F9),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Quick Navigation Actions
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.router_outlined,
                          color: AppColors.primary),
                      title: const Text('إدارة وتبديل الراوترات المحفوظة'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => context.go('/routers'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.fingerprint_rounded,
                          color: AppColors.primary),
                      title: const Text('إعدادات البصمة والأمان'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => context.go('/settings'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.logout_rounded,
                          color: AppColors.danger),
                      title: const Text('تسجيل الخروج من الراوتر الحالي',
                          style: TextStyle(color: AppColors.danger)),
                      onTap: () async {
                        await ref
                            .read(sessionControllerProvider.notifier)
                            .logout();
                      },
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

  Widget _permRow(String label, bool allowed) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            allowed ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 19,
            color: allowed ? AppColors.addGreen : AppColors.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 13.5)),
          ),
          Text(
            allowed ? 'مسموح' : 'غير مسموح',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: allowed ? AppColors.addGreen : AppColors.danger,
            ),
          ),
        ],
      ),
    );
  }

  String _roleLabel(UserRole? role) {
    switch (role) {
      case UserRole.admin:
        return 'مدير كامل الصلاحيات (Full)';
      case UserRole.engineer:
        return 'مهندس شبكات (Write)';
      case UserRole.reseller:
        return 'موزع كروت (Reseller)';
      case UserRole.readOnly:
        return 'حساب قراءة فقط (Read-Only)';
      case null:
        return 'غير متصل';
    }
  }
}
