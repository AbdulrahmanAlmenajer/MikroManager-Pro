import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';

/// Quick Arabic operator guide & troubleshooting screen for MikroTik v6/v7 networks.
class HelpGuideScreen extends StatelessWidget {
  const HelpGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        icon: Icons.speed_rounded,
        title: 'حماية معالج الميكروتك في الشبكات الضخمة (20,000+ كرت)',
        body:
            'عند الدخول السريع لطباعة الكروت فقط، فعّل خيار "مزامنة سريعة (تجاهل الجلسات الثقيلة)" من شاشة تسجيل الدخول. كما يستخدم التطبيق استعلام count-only ومحرك Rust الأصلي لتقليل الضغط على معالج الراوتر.',
      ),
      (
        icon: Icons.verified_user_outlined,
        title: 'صلاحيات حساب الميكروتك (قراءة فقط مقابل كامل)',
        body:
            'يتحقق التطبيق تلقائياً من سياسات مجموعة المستخدم على الراوتر (/user/group). حسابات القراءة فقط (read) يمكنها مراقبة الشبكة وعرض التقارير دون القدرة على إضافة أو طباعة أو حذف الكروت.',
      ),
      (
        icon: Icons.analytics_outlined,
        title: 'دقة تقارير اليوم والأمس والأسبوع والشهر',
        body:
            'تُحسب الإجماليات من تواريخ الجلسات الفعلية وlast-seen في User Manager. إذا لم تظهر الأسعار لبعض الباقات، افتح تبويب "التحصيل والأسعار" داخل التقارير وقم بتسعير الباقات غير المسعّرة مرة واحدة.',
      ),
      (
        icon: Icons.qr_code_2_rounded,
        title: 'تفعيل رمز QR للدخول التلقائي للهوتسبوت',
        body:
            'من شاشة الإعدادات > الأمان والخصوصية > "رابط الدخول التلقائي في رمز QR"، أدخل نطاق صفحة الهوتسبوت (مثل login.net أو 10.0.0.1) ليعمل رمز QR على الكروت المطبوعة والمشارَكة كصورة مباشرة.',
      ),
      (
        icon: Icons.print_rounded,
        title: 'طباعة الكروت A4 والطابعات الحرارية Bluetooth',
        body:
            'يدعم التطبيق طباعة دفعات حتى 5,000 كرت مع ترقيم تسلسلي وترقيم صفحات وتصدير Excel (.xlsx) وPDF، بالإضافة للطباعة الحرارية المباشرة 58mm و80mm، مع حماية العملية بالخدمة الخلفية حتى عند إطفاء الشاشة.',
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('الإرشاد والمساعدة')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.support_agent_rounded,
                        size: 32, color: AppColors.primary),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'دليل تشغيل MikroManager Pro',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'إرشادات سريعة لأفضل أداء وأعلى دقة مع راوترات MikroTik RouterOS v6 و v7.',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              for (final item in items)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ExpansionTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                      child:
                          Icon(item.icon, size: 20, color: AppColors.primary),
                    ),
                    title: Text(
                      item.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    childrenPadding:
                        const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    children: [
                      Text(
                        item.body,
                        style: const TextStyle(fontSize: 12.5, height: 1.55),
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
}
