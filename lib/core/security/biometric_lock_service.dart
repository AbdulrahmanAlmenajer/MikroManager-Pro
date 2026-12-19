import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import '../constants/app_colors.dart';
import 'secure_storage_service.dart';

class BiometricLockState {
  final bool isSupported;
  final bool isEnabled;
  final bool isLocked;
  final bool isAuthenticating;
  final String? errorMessage;

  const BiometricLockState({
    this.isSupported = false,
    this.isEnabled = false,
    this.isLocked = false,
    this.isAuthenticating = false,
    this.errorMessage,
  });

  BiometricLockState copyWith({
    bool? isSupported,
    bool? isEnabled,
    bool? isLocked,
    bool? isAuthenticating,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BiometricLockState(
      isSupported: isSupported ?? this.isSupported,
      isEnabled: isEnabled ?? this.isEnabled,
      isLocked: isLocked ?? this.isLocked,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class BiometricLockController extends StateNotifier<BiometricLockState> {
  final LocalAuthentication _auth;

  BiometricLockController({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication(),
        super(const BiometricLockState()) {
    _init();
  }

  Future<void> _init() async {
    if (kIsWeb) {
      state = const BiometricLockState(isSupported: false, isEnabled: false);
      return;
    }

    bool supported = false;
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final deviceSupported = await _auth.isDeviceSupported();
      supported = canCheck || deviceSupported;
    } catch (_) {
      supported = false;
    }

    bool enabled = false;
    try {
      enabled = await SecureStorageService.isBiometricLockEnabled();
    } catch (_) {
      enabled = false;
    }

    state = state.copyWith(
      isSupported: supported,
      isEnabled: enabled && supported,
      isLocked: enabled && supported,
    );
  }

  /// Toggles biometric lock; verifies biometric before enabling so the user
  /// never locks themselves out on an unconfigured device.
  Future<bool> setEnabled(bool enable) async {
    if (enable) {
      if (!state.isSupported) {
        state = state.copyWith(
          errorMessage: 'هذا الجهاز لا يدعم قفل البصمة أو قفل الشاشة الآمن',
        );
        return false;
      }
      final verified = await _runAuthenticate(
        reason: 'تحقق من هويتك لتفعيل قفل التطبيق بالبصمة',
      );
      if (!verified) return false;
      await SecureStorageService.setBiometricLockEnabled(true);
      state = state.copyWith(
        isEnabled: true,
        isLocked: false,
        clearError: true,
      );
      return true;
    } else {
      await SecureStorageService.setBiometricLockEnabled(false);
      state = state.copyWith(
        isEnabled: false,
        isLocked: false,
        clearError: true,
      );
      return true;
    }
  }

  void lockIfEnabled() {
    if (state.isEnabled && !state.isAuthenticating) {
      state = state.copyWith(isLocked: true, clearError: true);
    }
  }

  Future<bool> unlock() async {
    if (!state.isEnabled || !state.isLocked) return true;
    final ok = await _runAuthenticate(
      reason: 'يرجى تأكيد هويتك لفتح MikroManager Pro',
    );
    if (ok) {
      state = state.copyWith(isLocked: false, clearError: true);
    }
    return ok;
  }

  Future<bool> _runAuthenticate({required String reason}) async {
    if (state.isAuthenticating) return false;
    state = state.copyWith(isAuthenticating: true, clearError: true);
    try {
      final didAuthenticate = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      state = state.copyWith(
        isAuthenticating: false,
        errorMessage:
            didAuthenticate ? null : 'لم يتم تأكيد الهوية، حاول مرة أخرى',
      );
      return didAuthenticate;
    } catch (e) {
      state = state.copyWith(
        isAuthenticating: false,
        errorMessage: 'تعذر التحقق البيومتري: $e',
      );
      return false;
    }
  }
}

final biometricLockControllerProvider =
    StateNotifierProvider<BiometricLockController, BiometricLockState>((ref) {
  return BiometricLockController();
});

/// Full-screen biometric lock gate overlay displayed only when biometric lock
/// is explicitly enabled by the user and currently locked.
class BiometricLockOverlay extends ConsumerStatefulWidget {
  const BiometricLockOverlay({super.key});

  @override
  ConsumerState<BiometricLockOverlay> createState() =>
      _BiometricLockOverlayState();
}

class _BiometricLockOverlayState extends ConsumerState<BiometricLockOverlay> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(biometricLockControllerProvider.notifier).unlock();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(biometricLockControllerProvider);
    final theme = Theme.of(context);

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.fingerprint_rounded,
                      size: 64,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'MikroManager Pro مقفل',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'تم تفعيل الحماية البيومترية لتأمين التقارير المالية وبيانات الراوتر.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: theme.textTheme.bodySmall?.color ??
                          AppColors.textSecondary,
                    ),
                  ),
                  if (lockState.errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      lockState.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: lockState.isAuthenticating
                          ? null
                          : () => ref
                              .read(biometricLockControllerProvider.notifier)
                              .unlock(),
                      icon: const Icon(Icons.lock_open_rounded),
                      label: Text(
                        lockState.isAuthenticating
                            ? 'جاري التحقق...'
                            : 'فتح بالبصمة / رمز الجهاز',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
