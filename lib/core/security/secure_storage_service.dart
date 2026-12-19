import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorageService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static const String _routerPasswordPrefix = 'router_pass_';
  static const String _selectedRouterKey = 'selected_router_id';
  static const String _telegramBotTokenKey = 'telegram_bot_token';
  static const String _telegramChatIdKey = 'telegram_chat_id';
  static const String _apUserPrefix = 'ap_user_';
  static const String _apPassPrefix = 'ap_pass_';
  static const String _routerCertificatePinPrefix = 'router_cert_pin_';
  static const String _biometricLockKey = 'biometric_lock_enabled';
  static const String _hotspotLoginDnsKey = 'hotspot_login_dns';

  // AP credentials management
  static Future<void> saveApCredentials(int apId,
      {String? username, String? password}) async {
    if (username != null) {
      await _storage.write(key: '$_apUserPrefix$apId', value: username);
    }
    if (password != null) {
      await _storage.write(key: '$_apPassPrefix$apId', value: password);
    }
  }

  static Future<Map<String, String?>> getApCredentials(int apId) async {
    final user = await _storage.read(key: '$_apUserPrefix$apId');
    final pass = await _storage.read(key: '$_apPassPrefix$apId');
    return {'username': user, 'password': pass};
  }

  static Future<void> deleteApCredentials(int apId) async {
    await _storage.delete(key: '$_apUserPrefix$apId');
    await _storage.delete(key: '$_apPassPrefix$apId');
  }

  // Router password management
  static Future<void> saveRouterPassword(int routerId, String password) async {
    await _storage.write(
        key: '$_routerPasswordPrefix$routerId', value: password);
  }

  static Future<String?> getRouterPassword(int routerId) async {
    return await _storage.read(key: '$_routerPasswordPrefix$routerId');
  }

  static Future<void> deleteRouterPassword(int routerId) async {
    await _storage.delete(key: '$_routerPasswordPrefix$routerId');
  }

  // Router TLS certificate pinning
  static Future<void> saveRouterCertificatePin(
      String host, String sha256Fingerprint) async {
    await _storage.write(
      key: '$_routerCertificatePinPrefix${host.trim().toLowerCase()}',
      value: sha256Fingerprint,
    );
  }

  static Future<String?> getRouterCertificatePin(String host) async {
    return await _storage.read(
      key: '$_routerCertificatePinPrefix${host.trim().toLowerCase()}',
    );
  }

  static Future<void> deleteRouterCertificatePin(String host) async {
    await _storage.delete(
      key: '$_routerCertificatePinPrefix${host.trim().toLowerCase()}',
    );
  }

  // Selected router
  static Future<void> setSelectedRouter(String routerId) async {
    await _storage.write(key: _selectedRouterKey, value: routerId);
  }

  static Future<String?> getSelectedRouter() async {
    return await _storage.read(key: _selectedRouterKey);
  }

  // Telegram Bot
  static Future<void> saveTelegramConfig(
      {required String token, required String chatId}) async {
    await saveTelegramBotToken(token);
    await saveTelegramChatId(chatId);
  }

  static Future<void> saveTelegramBotToken(String token) async {
    await _storage.write(key: _telegramBotTokenKey, value: token);
  }

  static Future<String?> getTelegramBotToken() async {
    return await _storage.read(key: _telegramBotTokenKey);
  }

  static Future<void> saveTelegramChatId(String chatId) async {
    await _storage.write(key: _telegramChatIdKey, value: chatId);
  }

  static Future<String?> getTelegramChatId() async {
    return await _storage.read(key: _telegramChatIdKey);
  }

  // Biometric lock preference
  static Future<void> setBiometricLockEnabled(bool enabled) async {
    await _storage.write(
      key: _biometricLockKey,
      value: enabled ? 'true' : 'false',
    );
  }

  static Future<bool> isBiometricLockEnabled() async {
    final val = await _storage.read(key: _biometricLockKey);
    return val == 'true';
  }

  // Hotspot auto-login DNS/IP for QR codes (e.g. "login.net" or "10.0.0.1")
  static Future<void> setHotspotLoginDns(String dns) async {
    await _storage.write(key: _hotspotLoginDnsKey, value: dns.trim());
  }

  static Future<String?> getHotspotLoginDns() async {
    return await _storage.read(key: _hotspotLoginDnsKey);
  }

  // Clear all sensitive data
  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
