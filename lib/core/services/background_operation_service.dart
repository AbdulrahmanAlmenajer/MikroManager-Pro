import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Manages WakeLock and Android Foreground Service (`MikroOperationService`)
/// so heavy RouterOS syncs, report aggregations, and bulk voucher generation
/// survive screen dimming or switching apps without losing socket state.
///
/// Safe on all platforms: Web, Windows, macOS, and unit tests gracefully no-op
/// the Android MethodChannel while keeping reference-counted wake locks safe.
class BackgroundOperationService {
  static const MethodChannel _channel =
      MethodChannel('com.mikromanager.pro/operation_service');

  static int _activeOperations = 0;

  static bool get isRunning => _activeOperations > 0;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Begins a foreground-protected operation (reference counted so nested
  /// operations never prematurely release WakeLock or stop the notification).
  static Future<void> start({
    required String title,
    required String detail,
    int progressPercent = -1,
  }) async {
    _activeOperations++;
    try {
      await WakelockPlus.enable();
    } catch (_) {
      // Safe no-op in headless/test environments
    }

    if (_isAndroid) {
      try {
        await _channel.invokeMethod<bool>('startOperation', {
          'title': title,
          'detail': detail,
          'progress': progressPercent.clamp(-1, 100),
        });
      } catch (_) {}
    }
  }

  /// Updates the live Android notification progress bar (0..100, or -1 indeterminate).
  static Future<void> updateProgress({
    required String title,
    required String detail,
    int progressPercent = -1,
  }) async {
    if (_activeOperations <= 0) return;
    if (_isAndroid) {
      try {
        await _channel.invokeMethod<bool>('updateProgress', {
          'title': title,
          'detail': detail,
          'progress': progressPercent.clamp(-1, 100),
        });
      } catch (_) {}
    }
  }

  /// Finishes one active operation and releases WakeLock + Foreground Service
  /// once all nested operations complete.
  static Future<void> stop() async {
    if (_activeOperations > 0) {
      _activeOperations--;
    }
    if (_activeOperations > 0) return;

    try {
      await WakelockPlus.disable();
    } catch (_) {}

    if (_isAndroid) {
      try {
        await _channel.invokeMethod<bool>('stopOperation');
      } catch (_) {}
    }
  }

  /// Helper that runs [action] inside a guaranteed `start()` / `stop()` block.
  static Future<T> runProtected<T>({
    required String title,
    required String detail,
    required Future<T> Function() action,
  }) async {
    await start(title: title, detail: detail, progressPercent: 1);
    try {
      return await action();
    } finally {
      await stop();
    }
  }
}
