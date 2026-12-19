import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/native/native_compute_engine.dart';
import 'package:mikro_manager_pro/core/services/app_update_service.dart';
import 'package:mikro_manager_pro/core/utils/pdf_generator_helper.dart';

void main() {
  group('Phase 3 Features Verification', () {
    test('NativeComputeEngine.bucketSessionsByDay aggregates daily totals', () {
      final result = NativeComputeEngine.bucketSessionsByDay(
        dayEpochs: const [1000, 2000, 1000, 3000],
        dlBytes: const [100, 250, 50, 400],
        ulBytes: const [20, 50, 10, 100],
      );
      expect(result[1000], 180);
      expect(result[2000], 300);
      expect(result[3000], 500);
    });

    test('PdfGeneratorHelper.buildHotspotQrUrl formats real MikroTik login URL',
        () {
      final v = VoucherCardData(
        username: '123456',
        password: '789',
        profile: '500-RY',
        price: 500,
      );
      expect(
        PdfGeneratorHelper.buildHotspotQrUrl(v, loginDns: 'login.mynet.local'),
        'http://login.mynet.local/login?username=123456&password=789',
      );
      expect(
        PdfGeneratorHelper.buildHotspotQrUrl(v, loginDns: ''),
        'http://login.hotspot/login?username=123456&password=789',
      );
    });

    test('AppUpdateService.parseManifest detects newer and current releases',
        () {
      final newer = AppUpdateService.parseManifest({
        'versionName': '5.1.0',
        'versionCode': 8,
        'downloadUrl': 'https://example.com/MikroManager-Pro-arm64-v8a.apk',
        'changelog': 'تحسينات الأداء',
        'sha256': 'abc123',
      });
      expect(newer.hasUpdate, isTrue);
      expect(newer.versionName, '5.1.0');
      expect(newer.sha256, 'abc123');

      final same = AppUpdateService.parseManifest({
        'versionName': AppUpdateService.currentVersionName,
        'versionCode': AppUpdateService.currentVersionCode,
        'downloadUrl': 'https://example.com/app.apk',
      });
      expect(same.hasUpdate, isFalse);
    });
  });
}
