import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_theme.dart';
import 'core/constants/theme_provider.dart';
import 'core/router/app_router.dart';
import 'core/security/biometric_lock_service.dart';
import 'l10n/app_localizations.dart';

class MikroManagerApp extends ConsumerStatefulWidget {
  const MikroManagerApp({super.key});

  @override
  ConsumerState<MikroManagerApp> createState() => _MikroManagerAppState();
}

class _MikroManagerAppState extends ConsumerState<MikroManagerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      ref.read(biometricLockControllerProvider.notifier).lockIfEnabled();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final brandPreset = ref.watch(brandPresetProvider);
    final lockState = ref.watch(biometricLockControllerProvider);

    return MaterialApp.router(
      title: 'MikroManager Pro',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.buildLightTheme(brandPreset),
      darkTheme: AppTheme.buildDarkTheme(brandPreset),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        if (lockState.isEnabled && lockState.isLocked) {
          return const BiometricLockOverlay();
        }
        return child ?? const SizedBox.shrink();
      },
    );
  }
}
