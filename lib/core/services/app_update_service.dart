import 'package:dio/dio.dart';

class AppUpdateInfo {
  final String versionName;
  final int versionCode;
  final String downloadUrl;
  final String changelog;
  final String? sha256;
  final bool hasUpdate;

  const AppUpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.downloadUrl,
    required this.changelog,
    this.sha256,
    required this.hasUpdate,
  });
}

/// Checks a lightweight JSON update manifest (`versionName`, `versionCode`,
/// `downloadUrl`, `changelog`, `sha256`) so users can safely discover and
/// download verified APK releases without third-party store lock-in.
class AppUpdateService {
  static const String currentVersionName = '5.0.2';
  static const int currentVersionCode = 7;

  /// Parses an update manifest map and compares against current build.
  static AppUpdateInfo parseManifest(Map<String, dynamic> json) {
    final versionName = json['versionName']?.toString().trim() ??
        json['tag_name']?.toString().replaceFirst('v', '').trim() ??
        currentVersionName;
    final versionCode =
        int.tryParse(json['versionCode']?.toString() ?? '') ??
            _compareSemverToCode(versionName);
    final downloadUrl = json['downloadUrl']?.toString().trim() ??
        json['html_url']?.toString().trim() ??
        '';
    final changelog = json['changelog']?.toString().trim() ??
        json['body']?.toString().trim() ??
        'تحسينات في الأداء والاستقرار.';
    final sha256 = json['sha256']?.toString().trim();

    final hasUpdate = versionCode > currentVersionCode ||
        (versionCode == currentVersionCode &&
            versionName != currentVersionName &&
            _isSemverGreater(versionName, currentVersionName));

    return AppUpdateInfo(
      versionName: versionName,
      versionCode: versionCode,
      downloadUrl: downloadUrl,
      changelog: changelog,
      sha256: sha256,
      hasUpdate: hasUpdate,
    );
  }

  /// Fetches JSON update manifest from [manifestUrl] using Dio with short timeout.
  static Future<AppUpdateInfo> checkForUpdate({
    required String manifestUrl,
    Dio? dio,
  }) async {
    final client = dio ??
        Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 10),
        ));
    final response = await client.get<dynamic>(manifestUrl);
    if (response.data is Map<String, dynamic>) {
      return parseManifest(response.data as Map<String, dynamic>);
    }
    throw Exception('صيغة ملف التحديث غير صالحة');
  }

  static int _compareSemverToCode(String version) {
    return _isSemverGreater(version, currentVersionName)
        ? currentVersionCode + 1
        : currentVersionCode;
  }

  static bool _isSemverGreater(String candidate, String current) {
    final a = candidate.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final b = current.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av > bv) return true;
      if (av < bv) return false;
    }
    return false;
  }
}
