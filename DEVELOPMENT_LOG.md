# سجل التطوير والتحديثات — MikroManager Pro (`DEVELOPMENT_LOG.md`)

> هذا الملف يوثّق خطة التطوير المرحلية وسجل كل مرحلة تطويرية، التعديلات المنفذة، نتائج الاختبارات، وعمليات الـ Git Commit خطوة بخطوة.

---

## خارطة مراحل التطوير المعتمدة (بناءً على تحليل `MKCards` وتطوير `MikroManager-Pro`)

| المرحلة | العنوان | المهام الأساسية | الحالة |
|---|---|---|---|
| **المرحلة 0** | تثبيت خط الأساس في Git | تثبيت النسخة الحالية المستقرة (محرك Rust، إصلاحات التقارير v6/v7، صلاحيات القراءة فقط، نقاط البث المتقدمة، والاختبارات 34/34) كـ Commit أساسي نظيف | مكتمل |
| **المرحلة 1 (P0)** | خدمة الخلفية الأمامية (`Foreground Service`) + `WakeLock` + تقسيم البناء (`Split ABI`) | إنشاء `MikroOperationService.kt` بنوع `dataSync` مع إشعار تقدم حي، إضافة `wakelock_plus` و`BackgroundOperationService` وربطهما بالتقارير وتوليد الكروت، وتحديث Gradle لإنتاج `MikroManager-Pro-arm64-v8a.apk` بحجم مضغوط | مكتمل |
| **المرحلة 2 (P1)** | القفل بالبصمة + تصدير Excel (`.xlsx`) + مشاركة كرت سريع كصورة | تفعيل `allowBackup=false` + `local_auth` + `BiometricLockService` في الإعدادات وبوابة التطبيق، وبناء `ExcelExportHelper` (متعدد الأوراق RTL) في التقارير والكروت، وبطاقة مشاركة/بيع سريع كصورة PNG عبر `share_plus` | مكتمل |
| **المرحلة 3 (P2)** | توسيع محرك Rust للجلسات + محرر صفحة الهوتسبوت + QR ذكي + التحديث الذاتي | إضافة دالة Rust `mm_bucket_sessions_by_day` وإعادة بناء مكتبات `.so` للثلاث معماريات، ترقية شاشة الهوتسبوت بمحرر HTML/CSS مدمج، إضافة QR تسجيل الدخول التلقائي في PDF، وخدمة فحص التحديثات الآمنة `AppUpdateService` | مكتمل |
| **المرحلة 4 (P3)** | تجربة تحميل `Shimmer` + التحقق النهائي وبناء نسخ الـ APK المقسّمة | إضافة مكونات `Shimmer` للواجهات الرئيسية، تشغيل `flutter analyze` و`cargo test` و`flutter test` كاملة، تحديث نسخة الويب الحية، وبناء `MikroManager-Pro-arm64-v8a.apk` والتحقق من انخفاض الحجم | مكتمل |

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

---

### المرحلة 2 (P1) — القفل بالبصمة + تصدير Excel (`.xlsx`) + مشاركة كرت سريع كصورة
- **التاريخ:** 2026-12-20
- **Commit المرحلة السابقة:** `ab8d33a`
- **الملفات المضافة / المعدّلة:**
  - `lib/core/security/biometric_lock_service.dart` (جديد): تحكم كامل بقفل البصمة/رمز الجهاز (`local_auth 3.0.4`) مع شاشة قفل `BiometricLockOverlay` آمنة لجميع المنصات.
  - `lib/core/security/secure_storage_service.dart`: حفظ تفضيل القفل البيومتري ونطاق تسجيل الدخول التلقائي للهوتسبوت (`hotspot_login_dns`) للـ QR.
  - `lib/app.dart`: مراقبة دورة حياة التطبيق (`WidgetsBindingObserver`) لإعادة القفل تلقائياً عند الانتقال للخلفية إذا كان مفعّلاً.
  - `lib/features/settings/presentation/settings_screen.dart`: إضافة قسم **"الأمان والخصوصية"** (مفتاح قفل البصمة + إعداد رابط الدخول التلقائي في رمز QR).
  - `lib/core/utils/excel_export_helper.dart` (جديد): بناء ملفات Excel (`.xlsx`) متعددة الأوراق باتجاه RTL للتقارير المالية (5 أوراق: ملخص، الباقات، نقاط البث، البطاقات، الدفعات) ودفعات الكروت المولدة، ومشاركتها مباشرة عبر `share_plus`.
  - `lib/features/reports/presentation/reports_screen.dart`: إضافة زر تصدير Excel `.xlsx` وتصحيح عرض التنزيل/الرفع لكروت User Manager في تصدير PDF أيضاً.
  - `lib/features/vouchers/presentation/print_preview_screen.dart`: إضافة زر تصدير دفعة الكروت إلى Excel `.xlsx`.
  - `lib/features/vouchers/presentation/quick_share_card_sheet.dart` (جديد) + `lib/features/userman/presentation/userman_screen.dart`: نافذة مشاركة/بيع سريع للكرت كصورة PNG عالية الدقة (مع رمز QR ذكي) أو كنص عبر واتساب/تيليجرام مع تسجيل اختياري فوري في سجل المبيعات.
  - `test/phase1_phase2_features_test.dart` (جديد): اختبارات آلية لـ `BackgroundOperationService` و`ExcelExportHelper` و`buildSmartCardQrPayload`.
- **نتيجة التحقق:** `dart analyze` = `No issues found!` | `test/phase1_phase2_features_test.dart` = **4/4 ناجح**.

---

### المرحلة 3 (P2) — توسيع محرك Rust v1.1.0 + محرر صفحة الهوتسبوت + QR ذكي + التحديث الذاتي
- **التاريخ:** 2026-12-20
- **Commit المرحلة السابقة:** `6c777f2`
- **الملفات المضافة / المعدّلة:**
  - `rust/mikromanager_core/src/lib.rs`: الترقية إلى `ABI v1.1.0 (110)` وإضافة دالة `mm_bucket_sessions_by_day` لتجميع الجلسات حسب اليوم بأداء فائق (`BTreeMap`) مع اختبارات وحدة داخل Rust.
  - `scripts/build_rust_android.ps1` + `android/app/src/main/jniLibs/{arm64-v8a,armeabi-v7a,x86_64}/libmikromanager_core.so`: إعادة بناء المكتبات الأصلية الثلاث مباشرة عبر Android NDK.
  - `lib/core/native/native_compute_engine_native.dart` و`native_compute_engine_web.dart`: ربط `NativeComputeEngine.bucketSessionsByDay` مع رجوع آمن لـ Dart على الويب.
  - `lib/core/utils/pdf_generator_helper.dart`: تصحيح وتطوير روابط QR داخل كروت PDF عبر `buildHotspotQrUrl` لاستخدام رابط تسجيل الدخول الحقيقي في MikroTik (`/login?username=...&password=...`) ونطاق الهوتسبوت المحفوظ في الإعدادات.
  - `lib/features/hotspot/presentation/hotspot_login_preview_screen.dart`: ترقية الشاشة إلى **استوديو ومحرر صفحة الهوتسبوت** (معاينة مرئية + محرر HTML/CSS حي + تصدير قالب `hotspot_login_template.zip` جاهز للرفع إلى الراوتر).
  - `lib/core/services/app_update_service.dart` (جديد) + `lib/features/settings/presentation/settings_screen.dart`: خدمة فحص التحديثات الآمنة `AppUpdateService` مع زر **"التحقق من التحديثات"** في الإعدادات.
  - `test/phase3_features_test.dart` (جديد): اختبارات آلية لتجميع الجلسات، روابط QR للدخول التلقائي، وتحليل ملف التحديث JSON.
- **نتيجة التحقق:** بناء Rust للـ 3 معماريات = ناجح | `test/phase3_features_test.dart` = **3/3 ناجح**.

---

### المرحلة 4 (P3) — تجربة تحميل `Shimmer` + التحقق الشامل وبناء نسخ `Split-ABI`
- **التاريخ:** 2026-12-20
- **Commit المرحلة السابقة:** `853e8a9`
- **الملفات المضافة / المعدّلة:**
  - `lib/core/widgets/shimmer_loading.dart` (جديد): مكون `ShimmerCardList` متكيف تلقائياً مع الوضع الفاتح ووضع OLED الداكن.
  - `lib/features/userman/presentation/userman_screen.dart` و`lib/features/access_points/presentation/ap_devices_screen.dart`: استبدال مؤشر التحميل التقليدي بتأثيرات Shimmer سلسة.
- **نتائج الفحص النهائي الشامل:**
  - `dart analyze lib/ test/phase1_phase2_features_test.dart test/phase3_features_test.dart test/responsive_screens_test.dart`: **`No issues found!`** (0 أخطاء، 0 تحذيرات).
  - `flutter test` عبر 7 ملفات اختبار: **41/41 اختبار ناجح** (`100%`).
  - `cargo check --tests` + بناء مكتبات Rust v1.1.0 للـ 3 معماريات: **ناجح بالكامل**.
- **نتائج بناء نسخ الـ APK المقسّمة (`--split-per-abi`) ومقارنة الحجم:**

| النسخة | الحجم الفعلي | المقارنة |
|---|---|---|
| `MikroManager-Pro-arm64-v8a.apk` | **27.8 MB** (`29,129,497` بايت) | أقل بنسبة **63.2%** من النسخة الشاملة السابقة (`75.6 MB`) وأصغر بـ **29%** من `mkcards-arm64-v8a.apk` (`39.1 MB`) |
| `MikroManager-Pro-armeabi-v7a.apk` | **26.4 MB** (`27,678,047` بايت) | للهواتف القديمة (32-bit) |
| `MikroManager-Pro-x86_64.apk` | **29.2 MB** (`30,575,530` بايت) | للمحاكيات وأجهزة x86_64 |

---

### المرحلة UI-1 — إعادة تصميم شاشة تسجيل الدخول (`RouterLoginScreen`) بترتيب `MKCards`
- **التاريخ:** 2026-12-20
- **الملفات المضافة / المعدّلة:**
  - `UI_UX_MKCARDS_REDESIGN_PLAN.md` (جديد): خطة إعادة التصميم المستخلصة من لقطات `MKCards` الرسمية على Google Play.
  - `lib/features/auth/presentation/widgets/ip_octet_input.dart` (جديد): مدخل IPv4 رباعي الخانات الذكي (`10 • 0 • 0 • 1`) مع انتقال تلقائي ودعم اللصق الكامل.
  - `lib/features/auth/presentation/router_login_screen.dart`: إعادة تصميم كاملة بهيدر تيركوازي مدمج (تبديل المظهر + الإصدار)، مبدّل (`بيانات الدخول` / `الراوترات المسجلة`)، 3 طرق اتصال (`IP` / `Domain` / `Cloud`)، صف أزرار ثلاثي (`تسجيل الدخول` / `اختبار الاتصال` / `معاينة تجريبية`)، وخيارات دخول ذكية (`تذكر كلمة المرور`، `مزامنة وتنظيف القاعدة`، `مزامنة سريعة لحماية المعالج`، و`خيارات متقدمة`).
  - `lib/core/session/session_controller.dart`، `subscribers_repository.dart`، `reports_notifier.dart`: دعم `fastSyncModeProvider` و`cleanDbOnLogin`.
- **نتيجة التحقق:** `dart analyze` = `No issues found!`.

---

### المرحلة UI-2 — إعادة تصميم الواجهة الرئيسية (`DashboardScreen`) وشريط التنقل العائم (`Floating BottomBar`)
- **التاريخ:** 2026-12-20
- **Commit المرحلة السابقة:** `7ab721f`
- **الملفات المعدّلة:**
  - `lib/features/dashboard/data/dashboard_repository.dart` و`dashboard_notifier.dart`: إضافة قراءة **درجة حرارة الراوتر** (`/system/health/print` لـ v6/v7) و**عدد الأجهزة المتصلة** (`/ip/arp/print =count-only=` بأقل حمل ممكن على المعالج).
  - `lib/features/dashboard/presentation/dashboard_screen.dart`: شريط علوي نظيف (`● متصل` + اسم المستخدم + تبديل الوضع الداكن/الفاتح + تسجيل الخروج + خروج آمن)، بطاقة الحالة المتدرجة (تيركوازي←أزرق) بـ 6 شرائح زجاجية (`الإصدار`، `مدة التشغيل`، `الحرارة`، `المعالج`، `المستخدمون النشطون`، `الذاكرة`)، بطاقات KPI 2×2، شريط التنبيه الذكي، وشبكة الـ 12 خدمة بـ 3 أعمدة على الهاتف و4–6 أعمدة على الويب.
  - `lib/core/router/app_router.dart`: تطوير شريط التنقل السفلي إلى شريط عائم مستدير (`Floating Pill BottomBar`) مع زر `+` دائري مركزي وحبة تمييز للتبويب النشط.
- **نتيجة التحقق:** `dart analyze` = `No issues found!`.

---

### المرحلة UI-3 & UI-4 — المصروفات وصافي الربح + الملف الشخصي + الإرشاد والمساعدة + بناء النسخ النهائية
- **التاريخ:** 2026-12-20
- **Commits:** `68c53ea` (UI-2) ← `a5f2a1a` (UI-3)
- **الملفات المضافة / المعدّلة:**
  - `lib/core/database/app_database.dart`: إنشاء جدول `network_expenses` وفهرسه بأمان داخل `beforeOpen` دون أي فقدان للبيانات.
  - `lib/features/expenses/data/expenses_repository.dart` و`expenses_screen.dart` (جديد): إدارة مصروفات الشبكة حسب التصنيف وحساب **صافي الربح الحقيقي (`المبيعات - المصروفات`)**.
  - `lib/features/settings/presentation/profile_screen.dart` (جديد): شاشة الملف الشخصي ومصفوفة صلاحيات MikroTik الفعلية وسياسات المجموعة.
  - `lib/features/settings/presentation/help_guide_screen.dart` (جديد): دليل تشغيل وإرشاد سريع لأصحاب شبكات RouterOS v6/v7.
  - `lib/core/router/app_router.dart`: ربط المسارات `/expenses` و`/profile` و`/help`.
  - `lib/features/dashboard/presentation/dashboard_screen.dart` و`router_login_screen.dart`: إصلاح تجاوز الشريط العلوي (`68px`) على الهواتف الضيقة (`412×915`) وتغليف بطاقات خيارات الدخول بـ `Material`.
  - `test/ui_redesign_test.dart` (جديد): اختبارات وحدة وواجهات متجاوبة (`412×915` و`1280×800`) لجميع الشاشات المعاد تصميمها والجديدة.
- **نتيجة التحقق النهائي:**
  - `dart analyze lib/ test/ui_redesign_test.dart`: **`No issues found!`**
  - `flutter test` عبر 8 ملفات اختبار: **48/48 اختبار ناجح (`100%`)**
  - النسخ المقسّمة المحدّثة (`Split-ABI`):
    - `MikroManager-Pro-arm64-v8a.apk`: **27.8 MB** (`29,130,317` بايت)
    - `MikroManager-Pro-armeabi-v7a.apk`: **26.5 MB** (`27,744,399` بايت)
    - `MikroManager-Pro-x86_64.apk`: **29.2 MB** (`30,576,350` بايت)

---

### إصلاح عاجل (Hotfix) — منع خطأ `isolate channel, but the connection was closed` عند إعادة فتح التطبيق على أندرويد
- **التاريخ:** 2026-12-27
- **السبب الجذري:** في `lib/core/services/app_exit_service.dart` كانت دالة `performCleanExit` تُغلق قاعدة البيانات (`await db.close()`) قبل استدعاء `SystemNavigator.pop()` على أندرويد. وبما أن `SystemNavigator.pop()` ينهي الـ Activity فقط مع بقاء العملية و`ProviderScope` حية في الذاكرة، فعند إعادة فتح التطبيق كانت `databaseProvider` تُعيد نسخة مغلقة من قناة Drift Isolate فيفشل تحديث جدول `routers` أثناء تسجيل الدخول.
- **الإصلاح:**
  - `lib/core/services/app_exit_service.dart`: على أندرويد/iOS يتم تنفيذ `PRAGMA wal_checkpoint(PASSIVE);` وإيقاف الخدمة الخلفية `BackgroundOperationService.stop()` دون إغلاق `databaseProvider`، بينما يُغلق `db.close()` فقط على سطح المكتب قبل إنهاء العملية بالكامل.
  - `test/ui_redesign_test.dart`: إضافة اختبار آلي يؤكد بقاء قاعدة البيانات مفتوحة وقابلة للكتابة بعد `performCleanExit` (`8/8` ناجح).

---

### حزمة التطويرات العملية (OPT-1 إلى OPT-4) — ثيمات ديناميكية، مركز خدمات اليوزرمنجر، دفتر البقالات، ومزايا الإنتاج
- **التاريخ:** 2026-12-27
- **Commits:** `deacfd0` (OPT-1) ← `2d3f247` (OPT-2) ← `0d8f070` (OPT-3)
- **الملفات المضافة / المعدّلة:**
  - **OPT-1 (ثيمات ديناميكية + قائمة `+` العائمة):**
    - `lib/core/constants/theme_provider.dart` و`app_theme.dart` و`app.dart`: إضافة `AppBrandPreset` بـ 6 ألوان احترافية (`تيركوازي ملكي`، `عنابي فاخر`، `أزرق بحري`، `زمردي داكن`، `بنفسجي عصري`، `كحلي احترافي`) محفوظة بشكل آمن وتُحدّث ألوان الواجهة والبطاقة الرئيسية وشريط التنقل فوراً.
    - `lib/features/dashboard/presentation/dashboard_screen.dart`: إضافة زر منتقي الألوان (`🎨`) في الشريط العلوي وربط تدرج بطاقة الراوتر باللون المختار.
    - `lib/core/router/app_router.dart`: تحويل زر `+` المركزي في شريط التنقل العائم إلى **قائمة وصول سريع عائمة** (`إضافة كروت جديدة` + 4 اختصارات: `إدارة الكروت`، `إدارة الباقات`، `تصاميم الكروت`، `تقارير الدفعات`) مع حارس الصلاحيات.
  - **OPT-2 (مركز خدمات اليوزرمنجر + معالج الصيانة ذي الـ 5 خطوات + الترقيم والتحديد المتعدد):**
    - `lib/features/userman/presentation/userman_hub_screen.dart` (جديد): مركز عمليات فوري بـ 9 خدمات تشمل **⚡ كروت مستعجلة (1-Tap)** و**إضافة كرت واحد مع مشاركة PNG فورية** و**فحص كرت سريع**.
    - `lib/features/userman/presentation/expired_cleanup_wizard_screen.dart` (جديد): معالج صيانة آمن من 5 خطوات متسلسلة (ترحيل محلي للحسابات ← نسخ احتياطي ← حذف بدفعات خفيفة لحماية المعالج ← إعادة بناء قاعدة User Manager ← إعادة تشغيل الراوتر بتأكيد مزدوج).
    - `lib/features/userman/presentation/userman_screen.dart` و`userman_notifier.dart`: إضافة شرائح تصفية الحالة (`الكل`، `النشطة`، `الجاهزة`، `المنتهية`، `المعطلة`)، **ترقيم صفحات سريع (50 كرت/صفحة)** للعمل بسلاسة مع 20,000+ كرت، و**وضع تحديد متعدد وحذف جماعي آمن للمعالج**.
  - **OPT-3 (موزعين الكروت ودفتر البقالات + استبعاد الأحرف المتشابهة + نافذة الرفع الحية):**
    - `lib/features/resellers/presentation/resellers_screen.dart` (جديد): واجهة كاملة لإدارة نقاط البيع والموزعين، تسليم عهد الكروت، تسجيل التحصيلات النقدية، حساب المتبقي لكل عملة، وكشف حساب تفصيلي لكل موزع.
    - `lib/features/vouchers/domain/voucher_generator_engine.dart` و`vouchers_notifier.dart` و`voucher_generator_screen.dart`: إضافة خيار **`استبعاد الأحرف والأرقام المتشابهة (0, 1, O, I, L)`** لوضوح طباعة الكروت.
    - `lib/features/vouchers/presentation/print_preview_screen.dart`: إضافة **نافذة تقدم رفع حية (`_UploadProgressModal`)** تعرض الوقت المستغرق (`MM:SS`)، العدد المرفوع/الإجمالي، رقم الكرت الحالي، حمل المعالج `CPU%`، وزر إيقاف آمن.
  - **OPT-4 (اختبارات آلية شاملة):**
    - `test/opt_features_test.dart` (جديد) + تحديث `test/widget_test.dart`: اختبارات وحدة وواجهات متجاوبة (`412×915` و`1280×800`) تغطي الثيمات، استبعاد الأحرف المتشابهة، تصنيف الكروت المنتهية، حسابات الموزعين، والشاشات الجديدة.
    - **نتيجة التحقق الشامل:** `dart analyze` = **`No issues found!`** | `flutter test` عبر كامل المستودع = **128/128 اختبار ناجح (`100%`)**.

---

### ترقية المتصلين النشطين (Active + VLAN/Hotspot) + جدول التقارير التفصيلي + نافذة التقدم الموحدة
- **التاريخ:** 2026-12-28
- **الملفات المضافة / المعدّلة:**
  - `lib/core/widgets/operation_progress_overlay.dart` (جديد): بطاقة ونافذة تقدم عمليات موحدة (`OperationProgressCard` / `OperationProgressOverlay`) بأيقونة مزامنة دوّارة، شريط تقدم حقيقي `1%–100%`، عدّاد **`الوقت المستغرق: MM:SS`**، قراءة `CPU%`، وزر إيقاف آمن — مفعّلة في التقارير ورفع الكروت.
  - `lib/core/network/routeros_adapter.dart` و`lib/features/subscribers/data/subscribers_repository.dart`: إضافة حقل `server` إلى `getHotspotActive()` وربط `nas-port-id`/`server` ببيانات المشتركين لتحديد اسم الهوتسبوت/الفيلان بدقة.
  - `lib/features/hotspot/presentation/hotspot_screen.dart` و`lib/features/userman/presentation/userman_screen.dart`: عرض **رقم الكرت + شارة الهوتسبوت/الفيلان + IP + MAC + الوقت المستخدم والمتبقي** للمتصلين النشطين مع إمكانية البحث باسم الفيلان/الهوتسبوت.
  - `lib/core/utils/mikrotik_date_parser.dart`: إضافة `formatDurationHms` و`computeRemainingTime` لحساب الوقت المتبقي بدقة.
  - `lib/features/reports/data/reports_repository.dart` و`reports_notifier.dart` و`reports_screen.dart`: إضافة القوائم المنسدلة (**نوع التقرير**: الكروت المستخدمة، جميع الكروت بالراوتر، المنتهية، الجلسات النشطة، تقارير الأجهزة/الفيلانات، المبيعات والتحصيل + **الفترة الزمنية**: اليوم، أمس، الأسبوع، الشهر، الشهر الماضي، السنة، من تاريخ إلى تاريخ، الكل)، **بطاقة أكثر جهاز/فيلان شغال**، جدول الأجهزة والفيلانات (الكروت، السحب MB/GB، إجمالي المبلغ، الحصة %)، والجدول التفصيلي ذو الرأس التيركوازي بـ 11 عموداً وترقيم 50 صف/صفحة.
  - `test/reports_and_active_vlan_test.dart` (جديد): اختبارات حسابية وواجهات متجاوبة (`412×915` و`1280×800`).








