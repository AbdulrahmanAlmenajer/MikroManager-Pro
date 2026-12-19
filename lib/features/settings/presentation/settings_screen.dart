import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/security/biometric_lock_service.dart';
import '../../../core/security/secure_storage_service.dart';
import '../../../core/services/app_exit_service.dart';
import '../../../core/services/app_update_service.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondaryColor =
        theme.textTheme.bodySmall?.color ?? AppColors.textSecondary;

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات والتهيئة العامة')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          // Section 0: Appearance / Theme
          _buildSectionHeader('المظهر والسمة', Icons.palette_outlined),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'مظهر التطبيق (يدعم شاشات OLED الداكنة)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode, size: 18),
                          label: Text('فاتح'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode, size: 18),
                          label: Text('داكن OLED'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.system,
                          icon: Icon(Icons.settings_suggest, size: 18),
                          label: Text('النظام'),
                        ),
                      ],
                      selected: {ref.watch(themeModeProvider)},
                      onSelectionChanged: (newSelection) {
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(newSelection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Section 1: Printer & Card Shortcuts
          _buildSectionHeader('الطابعات وتخصيص الكروت', Icons.print_outlined),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.cyanAccent,
                    child: Icon(Icons.bluetooth, color: Colors.white),
                  ),
                  title: const Text('الطابعة الحرارية (Bluetooth)'),
                  subtitle: const Text('طابعات 58mm و 80mm الميدانية'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => _showBluetoothPrintersDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.navyPrimary,
                    child: Icon(Icons.print_outlined, color: Colors.white),
                  ),
                  title: const Text('طابعات النظام والشبكة (A4)'),
                  subtitle:
                      const Text('توجيه مباشر لطابعات Wi-Fi أو USB بالنظام'),
                  trailing: const Icon(Icons.check, color: AppColors.success),
                  onTap: () => context.push('/print-preview'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.addGreen,
                    child: Icon(Icons.style_outlined, color: Colors.white),
                  ),
                  title: const Text('قوالب وتصميم الكروت'),
                  subtitle: const Text(
                      'إدارة القوالب، المقاسات، ورمز QR من المصمم الموحد'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () =>
                      context.push('/vouchers/generate?isUserManager=true'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Section 2: Security & Smart QR Settings
          _buildSectionHeader('الأمان والخصوصية', Icons.shield_outlined),
          Card(
            child: Column(
              children: [
                Builder(
                  builder: (context) {
                    final lockState = ref.watch(biometricLockControllerProvider);
                    return SwitchListTile(
                      secondary: const CircleAvatar(
                        backgroundColor: AppColors.primary,
                        child: Icon(Icons.fingerprint_rounded,
                            color: Colors.white),
                      ),
                      title: const Text('قفل التطبيق بالبصمة / رمز الجهاز'),
                      subtitle: Text(
                        lockState.isSupported
                            ? 'حماية التقارير المالية وبيانات الراوتر عند فتح التطبيق'
                            : 'غير مدعوم على هذه المنصة أو لم يتم إعداد قفل الجهاز',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: lockState.isEnabled,
                      onChanged: lockState.isSupported
                          ? (val) async {
                              final ok = await ref
                                  .read(
                                      biometricLockControllerProvider.notifier)
                                  .setEnabled(val);
                              if (!context.mounted) return;
                              final err = ref
                                  .read(biometricLockControllerProvider)
                                  .errorMessage;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(ok
                                      ? (val
                                          ? 'تم تفعيل قفل البصمة بنجاح'
                                          : 'تم إيقاف قفل البصمة')
                                      : (err ?? 'تعذر تغيير حالة قفل البصمة')),
                                  backgroundColor:
                                      ok ? AppColors.success : AppColors.danger,
                                ),
                              );
                            }
                          : null,
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF0D9488),
                    child: Icon(Icons.qr_code_2_rounded, color: Colors.white),
                  ),
                  title: const Text('رابط الدخول التلقائي في رمز QR'),
                  subtitle: const Text(
                      'تعيين نطاق الهوتسبوت (مثل login.net) لتسجيل دخول العميل بالمسح'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => _showHotspotDnsDialog(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Section 3: Integrations & Network Security
          _buildSectionHeader('التكامل والتنبيهات', Icons.hub_outlined),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF0284C7),
                    child: Icon(Icons.send_rounded, color: Colors.white),
                  ),
                  title: const Text('بوت تيليجرام والتنبيهات'),
                  subtitle: const Text(
                      'إعداد رمز البوت، ساعات الهدوء، ومراقب DHCP الدخيل'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => context.push('/telegram'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF6366F1),
                    child: Icon(Icons.vpn_lock_rounded, color: Colors.white),
                  ),
                  title: const Text('مساعد WireGuard VPN'),
                  subtitle: const Text(
                      'إعداد الاتصال الآمن البعيد لراوترات RouterOS v7'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => context.push('/wireguard'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Section 3: About App
          _buildSectionHeader('عن التطبيق', Icons.info_outline),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.navyPrimary,
                    child: Icon(Icons.router, size: 32, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'MikroManager Pro',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    'الإصدار ${AppUpdateService.currentVersionName} | Flutter AOT + Rust + Drift',
                    style: TextStyle(fontSize: 12, color: secondaryColor),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _showCheckUpdateDialog(context),
                    icon: const Icon(Icons.system_update_outlined, size: 18),
                    label: const Text('التحقق من التحديثات'),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'تطبيق متكامل لإدارة وتقارير اليوزر منجر والهوتسبوت وطباعة الكروت عبر RouterOS API و REST.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: secondaryColor),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Section 4: App Exit
          _buildSectionHeader('جلسة التطبيق', Icons.power_settings_new_rounded),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: AppColors.danger.withValues(alpha: 0.3),
              ),
            ),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.danger,
                child: Icon(Icons.power_settings_new_rounded,
                    color: Colors.white, size: 24),
              ),
              title: const Text(
                'خروج آمن من التطبيق',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.danger,
                ),
              ),
              subtitle: const Text(
                'إلغاء العمليات النشطة، إغلاق الاتصالات بأمان والخروج من التطبيق',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.arrow_forward_ios,
                  size: 14, color: AppColors.danger),
              onTap: () => AppExitService.confirmAndExit(context, ref),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCheckUpdateDialog(BuildContext context) async {
    final urlCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        bool checking = false;
        String? statusMsg;
        AppUpdateInfo? foundUpdate;
        return StatefulBuilder(
          builder: (ctx, setDlgState) => AlertDialog(
            title: const Text('التحقق من التحديثات'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الإصدار المثبّت حالياً: ${AppUpdateService.currentVersionName} (build ${AppUpdateService.currentVersionCode})',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'رابط ملف التحديث (latest.json)',
                    hintText: 'https://example.com/mikromanager/latest.json',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (statusMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    statusMsg!,
                    style: TextStyle(
                      fontSize: 12,
                      color: foundUpdate?.hasUpdate == true
                          ? AppColors.addGreen
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
                if (foundUpdate?.hasUpdate == true &&
                    foundUpdate!.downloadUrl.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final uri = Uri.tryParse(foundUpdate!.downloadUrl);
                      if (uri != null) {
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      }
                    },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text('تحميل الإصدار ${foundUpdate!.versionName}'),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
              ElevatedButton(
                onPressed: checking
                    ? null
                    : () async {
                        final rawUrl = urlCtrl.text.trim();
                        if (rawUrl.isEmpty) {
                          setDlgState(() =>
                              statusMsg = 'يرجى إدخال رابط ملف التحديث JSON');
                          return;
                        }
                        setDlgState(() {
                          checking = true;
                          statusMsg = 'جاري التحقق من الخادم...';
                        });
                        try {
                          final info = await AppUpdateService.checkForUpdate(
                              manifestUrl: rawUrl);
                          setDlgState(() {
                            checking = false;
                            foundUpdate = info;
                            statusMsg = info.hasUpdate
                                ? 'يتوفر تحديث جديد (${info.versionName}): ${info.changelog}'
                                : 'أنت تستخدم أحدث إصدار بالفعل (${AppUpdateService.currentVersionName}).';
                          });
                        } catch (e) {
                          setDlgState(() {
                            checking = false;
                            statusMsg = 'تعذر الاتصال بخادم التحديث: $e';
                          });
                        }
                      },
                child: Text(checking ? 'جاري الفحص...' : 'فحص الآن'),
              ),
            ],
          ),
        );
      },
    );
    urlCtrl.dispose();
  }

  Future<void> _showHotspotDnsDialog(BuildContext context) async {
    final current = await SecureStorageService.getHotspotLoginDns() ?? '';
    if (!context.mounted) return;
    final ctrl = TextEditingController(text: current);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رابط الدخول التلقائي (QR)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'أدخل نطاق صفحة الهوتسبوت (مثل login.net أو 10.0.0.1) لإنشاء رمز QR يسجل دخول العميل تلقائياً عند مسحه بالكاميرا:',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                hintText: 'login.net',
                prefixIcon: Icon(Icons.language),
                border: OutlineInputBorder(),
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
              await SecureStorageService.setHotspotLoginDns(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم حفظ نطاق الدخول التلقائي لرموز QR'),
                    backgroundColor: AppColors.success,
                  ),
                );
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerColor = isDark ? AppColors.emeraldLight : AppColors.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: headerColor),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: headerColor,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showBluetoothPrintersDialog(BuildContext context) async {
    if (!mounted) return;

    if (kIsWeb) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('طابعات البلوتوث الحرارية'),
          content: const Text(
            'الاقتران المباشر عبر Bluetooth Classic مدعوم على تطبيق الهاتف (Android/iOS). في المتصفح يمكنك استخدام طباعة النظام والشبكة (PDF / A4 / Thermal USB).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
      return;
    }

    final scanStatus = await Permission.bluetoothScan.request();
    final connectStatus = await Permission.bluetoothConnect.request();
    if (!mounted) return;

    if (!scanStatus.isGranted || !connectStatus.isGranted) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('صلاحيات الطابعة غير مكتملة'),
          content: const Text(
            'يجب السماح للتطبيق بالبحث عن أجهزة البلوتوث والاتصال بها حتى تظهر الطابعة الحرارية.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await openAppSettings();
              },
              child: const Text('فتح إعدادات التطبيق'),
            ),
          ],
        ),
      );
      return;
    }

    List<BluetoothDevice> devices = const [];
    String? discoveryError;
    try {
      devices = await BlueThermalPrinter.instance.getBondedDevices();
    } on Object catch (error) {
      discoveryError = error.toString();
    }
    if (!mounted) return;

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('طابعات البلوتوث الحرارية'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.bluetooth_searching,
                  size: 48, color: AppColors.cyanAccent),
              const SizedBox(height: 12),
              if (discoveryError != null)
                Text(
                  'تعذر فحص الطابعات: $discoveryError',
                  style: const TextStyle(color: AppColors.danger),
                )
              else if (devices.isEmpty)
                const Text(
                  'لا توجد طابعة مقترنة حاليًا. اقترن الطابعة من إعدادات Bluetooth في النظام ثم أعد المحاولة.',
                  textAlign: TextAlign.center,
                )
              else
                ...devices.map(
                  (device) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.print, color: AppColors.cyanAccent),
                    title: Text(device.name ?? 'طابعة بلا اسم'),
                    subtitle: Text(device.address ?? ''),
                    trailing: const Icon(Icons.check_circle_outline,
                        color: AppColors.success),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}
