# سجل التطوير والتحديثات — MikroManager Pro (`DEVELOPMENT_LOG.md`)

> هذا الملف يوثّق خطة التطوير المرحلية وسجل كل مرحلة تطويرية، التعديلات المنفذة، نتائج الاختبارات، وعمليات الـ Git Commit خطوة بخطوة.

---

## خارطة مراحل التطوير المعتمدة (بناءً على تحليل `MKCards` وتطوير `MikroManager-Pro`)

| المرحلة | العنوان | المهام الأساسية | الحالة |
|---|---|---|---|
| **المرحلة 0** | تثبيت خط الأساس في Git | تثبيت النسخة الحالية المستقرة (محرك Rust، إصلاحات التقارير v6/v7، صلاحيات القراءة فقط، نقاط البث المتقدمة، والاختبارات 34/34) كـ Commit أساسي نظيف | مكتمل |
| **المرحلة 1 (P0)** | خدمة الخلفية الأمامية (`Foreground Service`) + `WakeLock` + تقسيم البناء (`Split ABI`) | إنشاء `MikroOperationService.kt` بنوع `dataSync` مع إشعار تقدم حي، إضافة `wakelock_plus` و`BackgroundOperationService` وربطهما بالتقارير وتوليد الكروت، وتحديث Gradle لإنتاج `MikroManager-Pro-arm64-v8a.apk` بحجم مضغوط | مكتمل |
| **المرحلة 2 (P1)** | القفل بالبصمة + تصدير Excel (`.xlsx`) + مشاركة كرت سريع كصورة | تفعيل `allowBackup=false` + `local_auth` + `BiometricLockService` في الإعدادات وبوابة التطبيق، وبناء `ExcelExportHelper` (متعدد الأوراق RTL) في التقارير والكروت، وبطاقة مشاركة/بيع سريع كصورة PNG عبر `share_plus` | قيد التنفيذ |
| **المرحلة 3 (P2)** | توسيع محرك Rust للجلسات + محرر صفحة الهوتسبوت + QR ذكي + التحديث الذاتي | إضافة دالة Rust `mm_bucket_sessions_by_day` وإعادة بناء مكتبات `.so` للثلاث معماريات، ترقية شاشة الهوتسبوت بمحرر HTML/CSS مدمج، إضافة QR تسجيل الدخول التلقائي في PDF، وخدمة فحص التحديثات الآمنة `AppUpdateService` | قيد التخطيط |
| **المرحلة 4 (P3)** | تجربة تحميل `Shimmer` + التحقق النهائي وبناء نسخ الـ APK المقسّمة | إضافة مكونات `Shimmer` للواجهات الرئيسية، تشغيل `flutter analyze` و`cargo test` و`flutter test` كاملة، تحديث نسخة الويب الحية، وبناء `MikroManager-Pro-arm64-v8a.apk` والتحقق من انخفاض الحجم | قيد التخطيط |

---

## سجل التنفيذ الفعلي (Chronological Log)

### المرحلة 0 — تثبيت خط الأساس في Git (`v5.0.2` Baseline)
- **التاريخ:** 2026-12-20
- **الملخص:**
  - توحيد وإصلاح منظومة التقارير لـ RouterOS v6/v7 (اليوم، أمس، الأسبوع، الشهر، الشهر الماضي، السنة، الكل) مع حماية معالج الميكروتك عبر `=count-only=` ومقبس Zero-Copy.
  - إضافة محرك Rust الأصلي `rust/mikromanager_core` وتجميعه لـ `arm64-v8a` و`armeabi-v7a` و`x86_64`.
  - تفعيل صلاحيات حسابات القراءة فقط (`UserRole.readOnly`)، وتنظيف جداول المزامنة تلقائياً عند تسجيل الدخول.
  - تطوير واجهة نقاط البث (الأكسسات) بعرض إجمالي الأجهزة وإجمالي المتصلين وعدد المتصلين بكل أكسس وIP قابل للنسخ، وتجاوب الواجهات للويب والهواتف.
  - إنشاء ملف التحليل والخطة [MKCARDS_ANALYSIS_AND_UPGRADE_PLAN.md](MKCARDS_ANALYSIS_AND_UPGRADE_PLAN.md).
- **نتيجة التحقق:** `flutter analyze` = 0 أخطاء | `flutter test` = 34/34 ناجح.

---

### المرحلة 1 (P0) — خدمة الخلفية الأمامية (`Foreground Service`) + `WakeLock` + دعم `Split-ABI`
- **التاريخ:** 2026-12-20
- **الملفات المضافة / المعدّلة:**
  - `android/app/src/main/kotlin/com/mikromanager/mikro_manager_pro/MikroOperationService.kt` (جديد): خدمة Android Foreground (`FOREGROUND_SERVICE_DATA_SYNC`) مع إشعار تقدم حي (`0%–100%`) وقفل يقظة جزئي (`PARTIAL_WAKE_LOCK`) بحد أمان 15 دقيقة.
  - `android/app/src/main/kotlin/com/mikromanager/mikro_manager_pro/MainActivity.kt`: الترقية إلى `FlutterFragmentActivity` (لدعم البصمة في المرحلة 2) وربط `MethodChannel('com.mikromanager.pro/operation_service')`.
  - `android/app/src/main/AndroidManifest.xml`: إضافة صلاحيات `FOREGROUND_SERVICE` و`FOREGROUND_SERVICE_DATA_SYNC` و`POST_NOTIFICATIONS` و`WAKE_LOCK` و`USE_BIOMETRIC`، وتفعيل `android:allowBackup="false"` لحماية البيانات المحلية.
  - `android/app/build.gradle.kts`: دعم تسمية النسخ المقسّمة حسب المعمارية (`MikroManager-Pro-arm64-v8a.apk`, `MikroManager-Pro-armeabi-v7a.apk`, `MikroManager-Pro-x86_64.apk`) تلقائياً بجانب النسخة الشاملة.
  - `lib/core/services/background_operation_service.dart` (جديد): واجهة Dart آمنة لجميع المنصات (Android/Web/Desktop) مع عدّاد مرجعي للعمليات المتداخلة.
  - `lib/features/reports/domain/reports_notifier.dart` و`lib/features/vouchers/domain/vouchers_notifier.dart`: تفعيل الحماية الخلفية وتحديث شريط التقدم في إشعارات أندرويد أثناء جلب التقارير ورفع الكروت.
  - `pubspec.yaml` / `pubspec.lock`: إضافة حزم التطوير (`wakelock_plus`, `local_auth`, `excel`, `share_plus`, `shimmer`, `archive`).
- **نتيجة التحقق:** `dart analyze` = `No issues found!`.

