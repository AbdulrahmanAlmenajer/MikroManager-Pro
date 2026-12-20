import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/database/app_database.dart';
import '../../../core/security/secure_storage_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/validators.dart';
import '../../routers/domain/routers_notifier.dart';
import 'widgets/ip_octet_input.dart';

enum _ConnectionInputMode { ip, domain, cloud }

class RouterLoginScreen extends ConsumerStatefulWidget {
  const RouterLoginScreen({super.key});

  @override
  ConsumerState<RouterLoginScreen> createState() => _RouterLoginScreenState();
}

class _RouterLoginScreenState extends ConsumerState<RouterLoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController(text: 'الراوتر الرئيسي');
  final _ipController = TextEditingController(text: '10.0.0.1');
  final _portController = TextEditingController(text: '8728');
  final _userController = TextEditingController(text: 'admin');
  final _passController = TextEditingController();

  int _activeTab = 0; // 0 = بيانات الدخول, 1 = الراوترات المسجلة
  _ConnectionInputMode _connMode = _ConnectionInputMode.ip;
  bool _obscurePassword = true;
  bool _useSsl = false;
  bool _acceptSelfSigned = false;
  bool _useRest = false;
  bool _rememberMe = true;
  bool _cleanDbOnLogin = true;
  bool _fastSyncMode = false;
  bool _showAdvanced = false;
  int? _selectedSavedRouterId;
  bool? _testResult;
  bool _isTesting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInitialRouterData();
    });
  }

  Future<void> _loadInitialRouterData() async {
    RoutersTableData? active =
        ref.read(routersControllerProvider).activeRouter;
    if (active == null) {
      final routers = await ref.read(routersStreamProvider.future);
      if (!mounted) return;
      active = routers.where((router) => router.isActive).firstOrNull ??
          routers.firstOrNull;
    }
    if (active != null) {
      await _populateFromRouter(active);
    }
  }

  _ConnectionInputMode _detectMode(String host) {
    final trimmed = host.trim();
    if (trimmed.contains('.sn.mynetname.net')) {
      return _ConnectionInputMode.cloud;
    }
    final ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
    if (ipv4.hasMatch(trimmed)) {
      return _ConnectionInputMode.ip;
    }
    return _ConnectionInputMode.domain;
  }

  Future<void> _populateFromRouter(RoutersTableData router) async {
    setState(() {
      _selectedSavedRouterId = router.id;
      _nameController.text = router.name;
      _ipController.text = router.ipAddress;
      _connMode = _detectMode(router.ipAddress);
      _portController.text = router.apiPort.toString();
      _userController.text = router.username;
      _useSsl = router.useSsl;
      _useRest = router.useRestApi;
      _rememberMe = true;
      _testResult = null;
      _activeTab = 0;
    });

    final pass = await SecureStorageService.getRouterPassword(router.id);
    if (mounted) {
      setState(() {
        _passController.text = pass ?? '';
      });
    }
  }

  void _clearFormForNewRouter() {
    setState(() {
      _selectedSavedRouterId = null;
      _nameController.text = 'راوتر جديد';
      _ipController.text = '192.168.88.1';
      _connMode = _ConnectionInputMode.ip;
      _portController.text =
          _useRest ? (_useSsl ? '443' : '80') : (_useSsl ? '8729' : '8728');
      _userController.text = 'admin';
      _passController.clear();
      _rememberMe = true;
      _testResult = null;
      _activeTab = 0;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ipController.dispose();
    _portController.dispose();
    _userController.dispose();
    _passController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(sessionControllerProvider);
    final routersAsync = ref.watch(routersStreamProvider);
    final routers = routersAsync.valueOrNull ?? const <RoutersTableData>[];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Compact Teal Rounded Header (MKCards style)
                    _buildCompactHeader(isDark),
                    const SizedBox(height: 12),

                    // 2. Top Segmented Switcher: بيانات الدخول | الراوترات المسجّلة
                    _buildTopTabSwitcher(routers.length, isDark),
                    const SizedBox(height: 14),

                    if (_activeTab == 1)
                      _buildSavedRoutersPanel(routers, isDark)
                    else ...[
                      // 3. Connection Method Selector (IP | Domain | Cloud)
                      _buildConnectionModeRow(isDark),
                      const SizedBox(height: 12),

                      // 4. Smart 4-Octet IP / Host + Port Row
                      _buildHostAndPortRow(isDark),
                      const SizedBox(height: 12),

                      // 5. Username & Password fields
                      _buildCredentialsFields(isDark),
                      const SizedBox(height: 14),

                      // Error Message Banner (if any)
                      if (sessionState.errorMessage != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.1),
                            border: Border.all(
                                color:
                                    AppColors.danger.withValues(alpha: 0.35)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.error_outline,
                                  color: AppColors.danger, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  sessionState.errorMessage!,
                                  style: const TextStyle(
                                    color: AppColors.danger,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // 6. Triple Action Row (تسجيل الدخول | اختبار الاتصال | دخول تجريبي)
                      _buildTripleActionRow(sessionState, isDark),
                      const SizedBox(height: 16),

                      // 7. Smart Login Options (خيارات الدخول)
                      _buildLoginOptionsSection(isDark),
                    ],
                    const SizedBox(height: 20),
                    _buildFooter(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactHeader(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF0E6E74)],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F766E).withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.router_rounded,
                color: Colors.white, size: 24),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'MikroManager Pro',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              final cur = ref.read(themeModeProvider);
              ref.read(themeModeProvider.notifier).setThemeMode(
                    cur == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
                  );
            },
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                color: Colors.white,
                size: 19,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'v${AppUpdateService.currentVersionName}',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTabSwitcher(int savedCount, bool isDark) {
    Widget tabBtn({
      required String label,
      required IconData icon,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFF0E6E74)
                  : (isDark ? const Color(0xFF1E293B) : Colors.white),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? const Color(0xFF0E6E74)
                    : (isDark ? const Color(0xFF334155) : AppColors.border),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected
                      ? Colors.white
                      : (isDark ? Colors.white70 : AppColors.navyPrimary),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: selected
                          ? Colors.white
                          : (isDark ? Colors.white : AppColors.navyPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tabBtn(
          label: 'بيانات الدخول',
          icon: Icons.login_rounded,
          selected: _activeTab == 0,
          onTap: () => setState(() => _activeTab = 0),
        ),
        const SizedBox(width: 10),
        tabBtn(
          label: savedCount > 0
              ? 'الراوترات المسجّلة ($savedCount)'
              : 'الراوترات المسجّلة',
          icon: Icons.router_outlined,
          selected: _activeTab == 1,
          onTap: () => setState(() => _activeTab = 1),
        ),
      ],
    );
  }

  Widget _buildConnectionModeRow(bool isDark) {
    Widget modeBtn(String label, IconData icon, _ConnectionInputMode mode) {
      final selected = _connMode == mode;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            setState(() {
              _connMode = mode;
              if (mode == _ConnectionInputMode.ip &&
                  !RegExp(r'^\d{1,3}(\.\d{1,3}){3}$')
                      .hasMatch(_ipController.text.trim())) {
                _ipController.text = '10.0.0.1';
              } else if (mode == _ConnectionInputMode.cloud &&
                  !_ipController.text.contains('.')) {
                _ipController.text = '';
              }
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFF0E6E74)
                  : (isDark ? const Color(0xFF1E293B) : Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? const Color(0xFF0E6E74)
                    : (isDark ? const Color(0xFF334155) : AppColors.border),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? Colors.white
                      : (isDark ? Colors.white70 : AppColors.navyPrimary),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: selected
                          ? Colors.white
                          : (isDark ? Colors.white : AppColors.navyPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.settings_ethernet_rounded,
                size: 17, color: AppColors.primary),
            SizedBox(width: 6),
            Text(
              'طريقة الاتصال',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            modeBtn('عنوان (IP)', Icons.lan_outlined, _ConnectionInputMode.ip),
            const SizedBox(width: 8),
            modeBtn('رابط (Domain)', Icons.language_rounded,
                _ConnectionInputMode.domain),
            const SizedBox(width: 8),
            modeBtn('كلاود / VPN', Icons.cloud_outlined,
                _ConnectionInputMode.cloud),
          ],
        ),
      ],
    );
  }

  Widget _buildHostAndPortRow(bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 7,
          child: _connMode == _ConnectionInputMode.ip
              ? IpOctetInput(
                  controller: _ipController,
                  onChanged: (_) => setState(() => _testResult = null),
                )
              : TextFormField(
                  controller: _ipController,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: _connMode == _ConnectionInputMode.cloud
                        ? 'عنوان MikroTik Cloud / VPN'
                        : 'النطاق أو الرابط (Domain)',
                    hintText: _connMode == _ConnectionInputMode.cloud
                        ? 'xxxx.sn.mynetname.net'
                        : 'router.mynet.com',
                    prefixIcon: Icon(
                      _connMode == _ConnectionInputMode.cloud
                          ? Icons.cloud_outlined
                          : Icons.language_rounded,
                      size: 19,
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'أدخل العنوان' : null,
                  onChanged: (_) => setState(() => _testResult = null),
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : AppColors.border,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'بورت',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).textTheme.bodySmall?.color ??
                        AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _portController,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 4),
                    filled: false,
                  ),
                  validator: (v) {
                    final p = int.tryParse(v?.trim() ?? '');
                    if (p == null || p < 1 || p > 65535) return 'خطأ';
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCredentialsFields(bool isDark) {
    return Column(
      children: [
        TextFormField(
          controller: _userController,
          decoration: const InputDecoration(
            labelText: 'اسم المستخدم',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'أدخل اسم المستخدم' : null,
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _passController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'كلمة المرور',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off : Icons.visibility,
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTripleActionRow(SessionState sessionState, bool isDark) {
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: SizedBox(
            height: 46,
            child: ElevatedButton(
              onPressed: sessionState.isConnecting ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0E6E74),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: sessionState.isConnecting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'تسجيل الدخول',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: (_isTesting || sessionState.isConnecting)
                  ? null
                  : _handleTestPing,
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
                side: BorderSide(
                  color: _testResult == true
                      ? AppColors.success
                      : (_testResult == false
                          ? AppColors.danger
                          : (isDark
                              ? const Color(0xFF334155)
                              : AppColors.border)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: _isTesting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _testResult == true
                          ? 'متاح ✓'
                          : (_testResult == false ? 'فشل ✕' : 'اختبار الاتصال'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _testResult == true
                            ? AppColors.success
                            : (_testResult == false ? AppColors.danger : null),
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 46,
            child: OutlinedButton(
              key: const ValueKey('demo-login-button'),
              onPressed: sessionState.isConnecting ? null : _handleDemoLogin,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.addGreen,
                side: BorderSide(
                  color: AppColors.addGreen.withValues(alpha: 0.45),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: const Text(
                'معاينة تجريبية',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginOptionsSection(bool isDark) {
    Widget optionTile({
      required IconData icon,
      required Color iconColor,
      required String title,
      String? subtitle,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isDark ? const Color(0xFF334155) : AppColors.border,
            ),
          ),
          child: CheckboxListTile(
            dense: true,
            value: value,
            activeColor: const Color(0xFF0E6E74),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            secondary: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            title: Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: subtitle != null
                ? Text(subtitle, style: const TextStyle(fontSize: 11))
                : null,
            onChanged: (v) => onChanged(v ?? false),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.tune_rounded, size: 17, color: AppColors.primary),
            SizedBox(width: 6),
            Text(
              'خيارات الدخول',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
          ],
        ),
        const SizedBox(height: 8),
        optionTile(
          icon: Icons.lock_rounded,
          iconColor: const Color(0xFFD97706),
          title: 'تذكر كلمة المرور (حفظ مشفر وآمن)',
          value: _rememberMe,
          onChanged: (v) => setState(() => _rememberMe = v),
        ),
        optionTile(
          icon: Icons.sync_rounded,
          iconColor: AppColors.primary,
          title: 'دخول بعمل مزامنة وتنظيف لقاعدة البيانات',
          value: _cleanDbOnLogin,
          onChanged: (v) => setState(() => _cleanDbOnLogin = v),
        ),
        optionTile(
          icon: Icons.bolt_rounded,
          iconColor: const Color(0xFF0284C7),
          title: 'مزامنة سريعة (تجاهل الجلسات الثقيلة لحماية المعالج)',
          subtitle: 'موصى به عند الدخول السريع للطباعة في الشبكات الضخمة',
          value: _fastSyncMode,
          onChanged: (v) => setState(() => _fastSyncMode = v),
        ),
        Material(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isDark ? const Color(0xFF334155) : AppColors.border,
            ),
          ),
          child: Column(
            children: [
              SwitchListTile(
                dense: true,
                secondary: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.admin_panel_settings_outlined,
                      size: 18, color: Color(0xFF6366F1)),
                ),
                title: const Text(
                  'خيارات متقدمة (SSL / REST / اسم الراوتر)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                value: _showAdvanced,
                onChanged: (v) => setState(() => _showAdvanced = v),
              ),
              if (_showAdvanced)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Column(
                    children: [
                      const Divider(),
                      TextFormField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'اسم تعريفي للراوتر',
                          prefixIcon: Icon(Icons.label_outline, size: 18),
                          isDense: true,
                        ),
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('اتصال مشفر SSL/TLS (8729 / 443)',
                            style: TextStyle(fontSize: 12.5)),
                        value: _useSsl,
                        onChanged: (v) => setState(() {
                          _useSsl = v;
                          _portController.text = _useRest
                              ? (v ? '443' : '80')
                              : (v ? '8729' : '8728');
                        }),
                      ),
                      if (_useSsl)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('قبول شهادة راوتر موقّعة ذاتياً',
                              style: TextStyle(fontSize: 12)),
                          value: _acceptSelfSigned,
                          onChanged: (v) =>
                              setState(() => _acceptSelfSigned = v ?? false),
                        ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('استخدام REST API (RouterOS v7 فقط)',
                            style: TextStyle(fontSize: 12.5)),
                        value: _useRest,
                        onChanged: (v) => setState(() {
                          _useRest = v;
                          _portController.text = v
                              ? (_useSsl ? '443' : '80')
                              : (_useSsl ? '8729' : '8728');
                        }),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSavedRoutersPanel(List<RoutersTableData> routers, bool isDark) {
    if (routers.isEmpty) {
      return Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.router_outlined,
                  size: 48,
                  color: AppColors.textSecondary.withValues(alpha: 0.5)),
              const SizedBox(height: 10),
              const Text(
                'لا توجد راوترات مسجّلة بعد',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 6),
              const Text(
                'أدخل بيانات الراوتر في تبويب "بيانات الدخول" مع تفعيل "تذكر كلمة المرور" ليُحفظ هنا.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _clearFormForNewRouter,
                icon: const Icon(Icons.add),
                label: const Text('إضافة راوتر جديد'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in routers)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: _selectedSavedRouterId == r.id
                    ? AppColors.primary
                    : (isDark ? const Color(0xFF334155) : AppColors.border),
              ),
            ),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                child: const Icon(Icons.router_rounded,
                    color: AppColors.primary),
              ),
              title: Text(r.name,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                '${r.ipAddress}:${r.apiPort} • ${r.username}${r.useSsl ? ' • SSL' : ''}',
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
              onTap: () => _populateFromRouter(r),
            ),
          ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: _clearFormForNewRouter,
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('تسجيل الدخول براوتر جديد'),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    return Column(
      children: [
        const Text(
          'تطبيق إدارة كروت وطباعة شبكات الميكروتك (MikroManager Pro)',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Icon(Icons.code, size: 14, color: AppColors.cyanAccent),
            const SizedBox(width: 6),
            Text(
              'تطوير: عبدالرحمن المنجر (Abdulrahman Al-Menajer)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).brightness == Brightness.dark
                    ? AppColors.emeraldLight
                    : AppColors.primary.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final ip = _ipController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ?? 8728;
    final username = _userController.text.trim();
    final password = _passController.text;
    final routerName = _nameController.text.trim();

    final isPrivate = AppValidators.isPrivateOrLoopbackHost(ip);
    if (!isPrivate && !_useSsl && mounted) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.security, color: AppColors.danger),
              SizedBox(width: 8),
              Text('تحذير أمني: اتصال غير مشفر'),
            ],
          ),
          content: Text(
            'العنوان ($ip) ليس عنوان شبكة داخلية خاصة (RFC 1918).\n\n'
            'الاتصال عبر المنفذ $port غير المشفر عبر الإنترنت العام يعرض بيانات الدخول لاعتراض المتسللين.\n\n'
            'هل ترغب بالمتابعة أو التبديل إلى المنفذ 8729 المشفر (API-SSL)؟',
            style: const TextStyle(fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop(false);
                setState(() {
                  _portController.text = '8729';
                  _useSsl = true;
                  _showAdvanced = true;
                });
              },
              child: const Text('التبديل إلى 8729 (SSL)'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
              child: const Text('متابعة بدون تشفير',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    final success = await ref.read(sessionControllerProvider.notifier).login(
          host: ip,
          port: port,
          username: username,
          password: password,
          useSsl: _useSsl,
          acceptSelfSigned: _acceptSelfSigned,
          useRest: _useRest,
          label: routerName.isNotEmpty ? routerName : null,
          rememberMe: _rememberMe,
          cleanDbOnLogin: _cleanDbOnLogin,
          fastSyncMode: _fastSyncMode,
          existingConnectionId: _selectedSavedRouterId,
        );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم الاتصال وتسجيل الدخول بالراوتر بنجاح!'),
          backgroundColor: AppColors.success,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleDemoLogin() async {
    final success =
        await ref.read(sessionControllerProvider.notifier).loginDemo();
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تفعيل وضع المعاينة التجريبي (CCR2004 RouterOS v7)'),
          backgroundColor: AppColors.addGreen,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleTestPing() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isTesting = true;
      _testResult = null;
    });

    final ip = _ipController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ?? 8728;
    final username = _userController.text.trim();
    final password = _passController.text;

    final ok =
        await ref.read(routersControllerProvider.notifier).testConnection(
              ipAddress: ip,
              apiPort: port,
              username: username,
              password: password,
              useSsl: _useSsl,
              useRestApi: _useRest,
            );

    if (mounted) {
      setState(() {
        _isTesting = false;
        _testResult = ok;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'منفذ الراوتر والاتصال متاح بنجاح!'
                : 'تعذر الوصول إلى المنفذ $port على $ip',
          ),
          backgroundColor: ok ? AppColors.success : AppColors.danger,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}
