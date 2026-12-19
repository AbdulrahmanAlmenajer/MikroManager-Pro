# تحليل تطبيق `mkcards-arm64-v8a.apk` وخطة التطوير الشاملة لـ `MikroManager-Pro`

> **تاريخ التحليل:** 2026-12-20  
> **الملف المحلَّل:** `mkcards-arm64-v8a.apk` (`com.alqursan.mkcards` — الإصدار `2.0.1` / `versionCode: 26101302` / الحجم `39.1 MB`)  
> **الهدف:** فهم اللغة والمعمارية وآلية عمل تطبيق **MKCards** من بنيته وحزمه وملف `AndroidManifest.xml`، ومقارنته بمشروعك **`MikroManager-Pro`**، ثم وضع خطة تنفيذية مرحلية لتحديث تطبيقك بأفضل ما فيه مع الحفاظ على تفوق تطبيقك في السرعة والأداء.

---

## 1. ملخص الاكتشاف التقني لتطبيق `MKCards`

### أ) اللغة وإطار العمل (Tech Stack)
تطبيق **MKCards** مبني بهندسة **هجينة (Hybrid Python + Flutter)** عبر إطار **Flet (`0.84.0`)**:

| الطبقة | التقنية / الحزمة المكتشفة داخل الـ APK | الدور الفعلي داخل التطبيق |
|---|---|---|
| **لغة المنطق البرمجي الأساسية** | **Python 3.12** (`libpython3.12.so` — 6.7 MB) | كتابة كامل منطق الأعمال، الاتصال بالراوتر، قاعدة البيانات، والتقارير |
| **طبقة واجهة المستخدم (UI)** | **Flutter** (`libflutter.so` + `libapp.so` — 26.1 MB) عبر **Flet 0.84.0** + `libserious_python.so` | رسم الواجهات على الشاشة والتواصل مع Python عبر بروتوكول `msgpack` |
| **طبقة أندرويد الأصلية (Native)** | **Kotlin** (`MainActivity` + `MkCardsOperationService`) | خدمة الخلفية الأمامية (Foreground Service)، البصمة، `FileProvider`، التحديث الذاتي |
| **الاتصال بـ MikroTik** | `routeros_api 0.21.0` + `httpx 0.28.1` + `anyio 4.15.1` | اتصال عبر RouterOS Binary API (منفذ 8728/8729) وواجهات HTTP/REST |
| **قاعدة البيانات المحلية** | **SQLAlchemy 2.1.1** + **SQLite 3** (`libsqlite3_python.so`) | تخزين بيانات الراوترات، القوالب، المبيعات، والسجلات محلياً |
| **توليد PDF والبطاقات** | `ReportLab 5.0.1` + `pypdf 6.20.1` + `Pillow 12.2.0` + `qrcode 8.2` + `arabic_reshaper 3.0.1` + `python-bidi 0.4.2` | تصميم كروت عالية الدقة، معالجة العربية/RTL، QR، دمج وتعديل ملفات PDF |
| **تصدير/استيراد Excel** | `openpyxl 3.1.5` | تصدير واستيراد الكروت والتقارير المالية بصيغة `.xlsx` |
| **محرر الأكواد والقوالب** | `flet_code_editor 0.84.0` (`flutter_code_editor` + `flutter_highlight`) + `rarfile 4.4` | تعديل صفحات دخول الهوتسبوت (`login.html` / CSS / JS) وفك ضغط قوالب RAR/ZIP |
| **الأمان والتشفير** | `cryptography 43.0.1` (`libcrypto_python.so` / `libssl_python.so`) + `USE_BIOMETRIC` + `Play Integrity` | تشفير البيانات الحساسة، القفل بالبصمة، وحماية النسخة (`allowBackup="false"`) |
| **حماية الكود** | تغليف الوحدات داخل `assets/flutter_assets/app/app.zip` (`x/*.bin` + `.midx` + توقيع `app.zip.sig`) | منع العبث بملفات بايثون والتحقق من سلامة الحزمة وقت التشغيل |
| **أدوات النظام والواجهات** | `wakelock_plus`, `share_plus`, `file_picker`, `screenshot`, `shimmer`, `battery_plus`, `screen_brightness`, `flutter_svg`, `url_launcher`, `hive` | إبقاء الشاشة نشطة، المشاركة السريعة، التقاط صور للكروت، تأثيرات تحميل، فتح الروابط |

---

### ب) آلية العمل والعمليات النظامية (من `AndroidManifest.xml`)

بفحص مكونات وصلاحيات التطبيق (`compileSdk: 36`، `targetSdk: 36`، `minSdk: 23`) تتضح آلية عمله الدقيقة:

1. **خدمة العمليات الثقيلة في الخلفية (`MkCardsOperationService`)**:
   - يعمل التطبيق بخدمة أمامية `ForegroundService` من نوع `dataSync` (`FOREGROUND_SERVICE_DATA_SYNC`) مع صلاحيتي `POST_NOTIFICATIONS` و`WAKE_LOCK`.
   - **الهدف:** عند توليد آلاف الكروت على الميكروتك أو سحب تقارير ضخمة أو إنشاء ملف PDF كبير، لا يوقف نظام أندرويد العملية ولا ينقطع اتصال المقبس (Socket) حتى لو قفل المستخدم الشاشة أو انتقل لتطبيق آخر، مع ظهور شريط تقدم في إشعارات النظام.
2. **التكامل مع جهات الاتصال والمشاركة السريعة (`READ_CONTACTS` + `share_plus` + `screenshot`)**:
   - اختيار رقم العميل/الموزع من جهات الاتصال مباشرة لإرسال كرت (كنص أو كصورة مصممة) أو ملف PDF/Excel عبر واتساب أو تيليجرام بضغطة واحدة.
3. **نظام التحديث الذاتي داخل التطبيق (`REQUEST_INSTALL_PACKAGES` + `FileProvider`)**:
   - تحميل تحديث الـ APK الجديد وتثبيته مباشرة من داخل التطبيق دون الحاجة لمتجر خارجي.
4. **القفل البيومتري وحماية النسخ الاحتياطي (`USE_BIOMETRIC` + `allowBackup="false"`)**:
   - تأمين الدخول للتطبيق أو التقارير المالية بالبصمة/الوجه، ومنع استخراج قاعدة البيانات عبر Android Auto Backup.
5. **محرر قوالب الهوتسبوت المدمج (`flet_code_editor` + `rarfile`)**:
   - فتح وتعديل ملفات صفحة تسجيل الدخول (HTML/CSS/JS) مع تلوين الأكواد البرمجية، ودعم استيراد القوالب المضغوطة بصيغتي ZIP وRAR.
6. **تصميم الكروت بالخطوط والصور (`Cairo-Regular.ttf` + `Pillow` + `ReportLab` + `libturbojpeg` / `libwebp`)**:
   - معالجة صور الخلفيات وضغطها بكفاءة (JPEG/WebP)، ودمج النصوص العربية والباركود QR بدقة طباعة عالية في ملفات PDF.

---

## 2. المعمارية: `MKCards` مقابل `MikroManager-Pro`

```mermaid
flowchart LR
    subgraph MK["MKCards (Python + Flet Hybrid)"]
        UI1["Flutter Host Shell\n(libflutter.so + libapp.so)"] <-- "MessagePack IPC" --> PY["Embedded Python 3.12\n(serious_python + Flet)"]
        PY --> ROS1["routeros_api / httpx"]
        PY --> DB1["SQLAlchemy + SQLite"]
        PY --> PDF1["ReportLab + Pillow + openpyxl"]
        UI1 --> FGS1["Kotlin ForegroundService\n(MkCardsOperationService)"]
    end

    subgraph MM["MikroManager-Pro (Native Flutter + Rust FFI)"]
        UI2["Flutter AOT Native UI\n(Dart + Riverpod + GoRouter)"] --> ROS2["Zero-Copy RouterOS Socket\n& REST Adapter"]
        UI2 --> DB2["Drift ORM + SQLite"]
        UI2 --> RUST["Rust Native Engine\n(libmikromanager_core.so)"]
        UI2 --> PDF2["pdf + printing + ESC/POS"]
    end
```

### جدول المقارنة الهندسية

| المعيار | `MKCards` (Flet + Python 3.12) | `MikroManager-Pro` (Flutter AOT + Rust) | التقييم الهندسي |
|---|---|---|---|
| **الأداء وسرعة المعالجة** | بايثون مفسّر (GIL) + جسر IPC بين Python وFlutter | كود آلة أصلي (Dart AOT + Rust C-ABI) بدون أي جسر | **تفوّق كاسح لـ `MikroManager-Pro`** (أسرع 5x–15x في تجميع 27k+ كرت) |
| **زمن الإقلاع والذاكرة** | أبطأ (يفك ويحمّل بيئة Python 3.12 + SQLAlchemy) | فوري وخفيف على الرام | **تفوّق لـ `MikroManager-Pro`** |
| **حجم ملف الـ APK** | `39.1 MB` (معمارية `arm64-v8a` فقط) | `75.6 MB` (نسخة شاملة لـ 3 معماريات: `arm64`, `armeabi-v7a`, `x86_64`) | عند تفعيل `--split-per-abi` يصبح `MikroManager-Pro` بحجم **~27–30 MB** (أصغر من MKCards!) |
| **دعم الويب وسطح المكتب** | محدود (يحتاج خادم بايثون أو Pyodide ثقيل) | يعمل مباشرة على الويب + أندرويد + ويندوز | **تفوّق لـ `MikroManager-Pro`** |
| **العمليات الثقيلة بالخلفية** | **يملك `ForegroundService` + `WakeLock`** | يعتمد حالياً على بقاء التطبيق في الواجهة | **ميزة قوية في `MKCards` يجب نقلها** |
| **تصدير Excel (`.xlsx`)** | **مدعوم عبر `openpyxl`** | يدعم CSV وPDF فقط حالياً | **ميزة قوية في `MKCards` يجب نقلها** |
| **مشاركة سريعة + صورة كرت** | **مدعوم (`share_plus` + `screenshot`)** | يعتمد على `printing` share | **ميزة ممتازة في `MKCards` يجب نقلها** |
| **جهات الاتصال + إرسال كرت** | **مدعوم (`READ_CONTACTS`)** | غير متوفر حالياً | **ميزة عملية في `MKCards` يجب نقلها** |
| **القفل بالبصمة والأمان** | **مدعوم (`USE_BIOMETRIC` + `allowBackup=false`)** | تخزين آمن للبيانات بدون قفل بصمة للتطبيق | **ميزة أمان مهمة يجب نقلها** |
| **محرر صفحة دخول الهوتسبوت** | **مدعوم (`flet_code_editor` + `rarfile`)** | معاينة فقط (`hotspot_login_preview_screen.dart`) | **ميزة متقدمة يمكن إضافتها** |
| **التحديث الذاتي داخل التطبيق** | **مدعوم (`REQUEST_INSTALL_PACKAGES`)** | غير متوفر حالياً | **ميزة توزيع مهمة يمكن إضافتها** |
| **الطباعة الحرارية Bluetooth** | غير ظاهر في الحزم | **مدعوم بالكامل (`ESC/POS` + `blue_thermal_printer`)** | **تفوّق لـ `MikroManager-Pro`** |
| **اكتشاف نقاط البث والمتصلين** | محدود | **مدعوم بالكامل مع إحصاء المتصلين لكل أكسس** | **تفوّق لـ `MikroManager-Pro`** |

---

## 3. القرار المعماري الجوهري

> **لا تُعد بناء `MikroManager-Pro` بلغة Python/Flet.**  
> بنيتك الحالية (**Flutter AOT + Drift + Rust FFI**) أعلى هندسياً وأسرع استجابة وأقل استهلاكاً للرام وأصغر حجماً (عند تقسيم المعماريات) وتدعم الويب والطباعة الحرارية مباشرة.  
> **الاستراتيجية الأذكى:** الاحتفاظ بنواة `MikroManager-Pro` كما هي، ونقل **أقوى 10 قدرات عملية من `MKCards`** وتنفيذها أصلياً بـ **Dart + Kotlin + Rust** لتتفوق على MKCards في الميزات والأداء معاً.

---

## 4. خطة التطوير الشاملة لتطبيق `MikroManager-Pro` (5 مراحل)

### المرحلة 1 (أولوية قصوى — P0): الاستقرار في الخلفية وتصغير حجم النسخة

#### 1.1 خدمة الخلفية الأمامية للعمليات الثقيلة (`Foreground Operation Service`)
- **المشكلة التي تحلها:** عند رفع 2000–5000 كرت إلى MikroTik أو جلب تقارير 27,000+ بطاقة، قد يغلق أندرويد المقبس أو يجمّد العملية عند انطفاء الشاشة أو التبديل لواتساب.
- **التنفيذ المقترح:**
  - إضافة خدمة أصلية في `android/app/src/main/kotlin/.../MikroOperationService.kt` بنوع `foregroundServiceType="dataSync"`.
  - إضافة الصلاحيات اللازمة في `android/app/src/main/AndroidManifest.xml`:
    - `FOREGROUND_SERVICE`
    - `FOREGROUND_SERVICE_DATA_SYNC`
    - `POST_NOTIFICATIONS`
    - `WAKE_LOCK`
  - إضافة حزمة `wakelock_plus` لإبقاء الجهاز يقظاً أثناء توليد الكروت والطباعة ومزامنة التقارير.
  - ربطها عبر `MethodChannel` بملف جديد `lib/core/services/background_operation_service.dart` يُستدعى تلقائياً من:
    - `lib/features/reports/domain/reports_notifier.dart` (مزامنة التقارير + إظهار النسبة الحقيقية 1%–100% في إشعار أندرويد).
    - `lib/features/vouchers/domain/vouchers_notifier.dart` (رفع الدفعات وتوليد ملفات PDF الضخمة).

#### 1.2 تقسيم بناء الـ APK حسب المعمارية (`Split per ABI`)
- **التنفيذ المقترح:**
  - تحديث `android/app/build.gradle.kts` لدعم أمر البناء:
    ```bash
    flutter build apk --release --split-per-abi
    ```
  - تسمية المخرجات تلقائياً:
    - `MikroManager-Pro-arm64-v8a.apk` (~27–30 MB — لمعظم هواتف أندرويد الحديثة).
    - `MikroManager-Pro-armeabi-v7a.apk` (~25 MB — للهواتف القديمة 32-bit).
  - **الأثر:** تقليل حجم التنزيل بأكثر من **60%** ليصبح أصغر من `mkcards-arm64-v8a.apk` بحوالي 10 MB!

---

### المرحلة 2 (أولوية عالية — P1): الأمان، التصدير الاحترافي، والمشاركة السريعة

#### 2.1 قفل التطبيق بالبصمة/الوجه وتعزيز الأمان
- **الحزم:** `local_auth`
- **التعديلات:**
  - ضبط `android:allowBackup="false"` في `AndroidManifest.xml` لمنع سحب قاعدة البيانات المحلية عبر النسخ الاحتياطي غير المشفر.
  - إضافة `USE_BIOMETRIC` وإنشاء `lib/core/security/biometric_lock_service.dart`.
  - إضافة مفتاح تفعيل **"قفل التطبيق بالبصمة"** في `lib/features/settings/presentation/settings_screen.dart` (مع خيار قفل الدخول بالكامل أو قفل شاشة التقارير المالية فقط).

#### 2.2 التصدير الحقيقي لملفات Excel (`.xlsx`)
- **الحزم:** `excel` (أو `syncfusion_flutter_xlsio`) + `share_plus`
- **التعديلات:**
  - إنشاء `lib/core/utils/excel_export_helper.dart` لتصدير:
    1. **التقرير المالي والاستهلاك** (أوراق متعددة: ملخص الفترة، المبيعات حسب الباقة، تفاصيل الكروت، نقاط البث، والدفعات النقدية) بتنسيق RTL وأعمدة واضحة.
    2. **دفعة الكروت المولدة** (`الرقم التسلسلي، اسم المستخدم، كلمة المرور، الباقة، السعر، الصلاحية`) لتسليمها للموزعين أو استيرادها في أنظمة المحاسبة.
  - إضافة زر **"تصدير Excel"** بجانب PDF وCSV في `lib/features/reports/presentation/reports_screen.dart` و`lib/features/vouchers/presentation/print_preview_screen.dart`.

#### 2.3 إرسال كرت فردي بسرعة للعملاء (صورة كرت + واتساب + جهات الاتصال)
- **الحزم:** `share_plus` + `flutter_contacts` (اختياري بصلاحية `READ_CONTACTS` عند الطلب فقط).
- **التعديلات:**
  - إضافة زر **"بيع وإرسال سريع"** على كل كرت غير مستخدم في `userman_screen.dart` و`hotspot_screen.dart` و`card_inquiry_screen.dart`:
    1. تحويل الكرت إلى **بطاقة PNG أنيقة** (باسم الشبكة، الكود، الباقة، السعر، ورمز QR للاتصال المباشر) عبر `RepaintBoundary` دون حاجة لحزم ثقيلة.
    2. اختيار رقم العميل من جهات الاتصال أو إدخاله يدوياً.
    3. مشاركة الصورة أو النص مباشرة إلى **WhatsApp** مع تسجيل البيع تلقائياً في `cardSalesTable` (لمنع نسيان المبيعات النقدية!).

---

### المرحلة 3 (أولوية متوسطة-عالية — P2): ترقية محرك الكروت وصفحة دخول الهوتسبوت

#### 3.1 محرر صفحة دخول الهوتسبوت المدمج (Hotspot Login Template Editor)
- **الحزم:** `flutter_code_editor` + `highlight` + `archive` (متوفرة ضمنياً لدعم ZIP) + `file_picker`.
- **التعديلات:**
  - ترقية `lib/features/hotspot/presentation/hotspot_login_preview_screen.dart` من مجرد معاينة إلى **استوديو متكامل لصفحة الدخول**:
    - قوالب عربية جاهزة وعصرية متجاوبة مع الهاتف.
    - تعديل اسم الشبكة، رقم التواصل، أسعار الباقات، والألوان عبر نموذج مرئي بسيط **أو** عبر محرر أكواد HTML/CSS/JS مع تلوين صيغ (Syntax Highlighting).
    - استيراد قالب مضغوط `.zip`، معاينته فورياً، ورفعه مباشرة إلى مجلد `hotspot` على MikroTik عبر FTP/SFTP أو API.

#### 3.2 ترقية محرك تصميم وطباعة PDF في `MikroManager-Pro`
- **التعديلات في `lib/core/utils/pdf_generator_helper.dart` و`lib/features/vouchers/presentation/print_preview_screen.dart`:**
  - دعم **ضغط الصور تلقائياً** (JPEG/WebP بجودة قابلة للاختيار) عند إضافة خلفية صورة مخصصة للكرت حتى لا يتضخم حجم ملف PDF عند طباعة 500–5000 كرت.
  - إضافة خيار **دمج أو تقسيم ملفات PDF** (مثلاً تقسيم 5000 كرت تلقائياً إلى ملفات بحد أقصى 50 صفحة لكل ملف لتسهيل الطباعة في المطابع بدون تعليق).
  - دعم **تضمين رمز QR ذكي** يفتح رابط تسجيل الدخول التلقائي للهوتسبوت (`http://login-dns/login?username=...&password=...`) ليتصل العميل بمسح الكاميرا فقط.

#### 3.3 نظام التحديث الذاتي داخل التطبيق (In-App OTA Updater)
- **التعديلات:**
  - إنشاء `lib/core/services/app_update_service.dart` يتحقق من ملف JSON خفيف (`latest.json` على GitHub Releases أو سيرفرك) يحتوي على `versionCode` ورابط الـ APK المتوافق مع معمارية الجهاز و`sha256`.
  - تحميل التحديث بشريط تقدم حقيقي، التحقق من بصمة `SHA-256`، ثم فتح المثبّت عبر `FileProvider` و`REQUEST_INSTALL_PACKAGES`.

---

### المرحلة 4 (أولوية هندسية — P2/P3): توسيع محرك Rust للأداء الفائق وتخفيف حمل الميكروتك

تملك حالياً ميزة تنافسية **لا يمتلكها `MKCards` أصلاً**: محرك Rust أصلي (`rust/mikromanager_core/src/lib.rs`). يمكن توسيعه ليكون المحرك الخارق للتطبيق:

1. **نقل تحليل وتجميع الجلسات (Session Bucketing) إلى Rust:**
   - بدلاً من تكرار 50,000+ جلسة في Dart لبناء `DailySessionBucket` وحساب `firstStarted` و`lastSeen` لكل بطاقة، تمرير مصفوفات الجلسات إلى دالة Rust جديدة `mm_bucket_sessions_by_day` تعمل بوقت **< 5ms** وبصفر ضغط على جامع القمامة (GC).
2. **نقل فك ترميز جمل RouterOS Binary API إلى Rust (مرحلة متقدمة):**
   - تحليل حزم البايتات الواردة من مقبس MikroTik (`!re`, `!done`, `!trap`) داخل Rust لمعالجة 30,000+ كرت في أجزاء من الثانية دون تجميد خيط الواجهة إطلاقاً.
3. **نظام مزامنة تفاضلي ذكي (Incremental / Smart Sync) لحماية معالج MikroTik:**
   - الاستفادة من `=count-only=` ومقارنة إجمالي السجلات وتاريخ آخر مزامنة لتقليل الاستعلامات الكاملة المتكررة على راوترات RouterOS v6/v7.

---

### المرحلة 5 (أولوية تجميلية وتجربة مستخدم — P3): صقل الواجهات والتوزيع

1. **استبدال مؤشرات الدوران التقليدية بتأثيرات `Shimmer` أنيقة** (مثل MKCards) في قوائم الكروت، التقارير، ونقاط البث.
2. **معالجة حالات ضعف الاتصال وإعادة المحاولة التلقائية** مع شريط حالة اتصال واضح في الأعلى عند فقدان الشبكة.
3. **ضبط `baseline.prof` (Baseline Profiles)** في أندرويد (كما يفعل MKCards في `assets/dexopt/baseline.prof`) لتسريع إقلاع التطبيق بنسبة 20%–30% وتقليل التقطيع (Jank) في أول تشغيل.
4. **اختبارات آلية شاملة لكل ميزة جديدة** (Unit + Widget + Responsive Tests على مقاسات الهاتف والويب) قبل كل إصدار.

---

## 5. جدول التنفيذ الزمني المقترح ومعايير القبول

| المرحلة | المخرجات الأساسية | الملفات الرئيسية المتأثرة | معيار النجاح (Acceptance Criteria) |
|---|---|---|---|
| **المرحلة 1 (P0)** | Foreground Service + WakeLock + Split ABI APK | `AndroidManifest.xml`, `MikroOperationService.kt`, `build.gradle.kts`, `background_operation_service.dart` | إكمال توليد 2000 كرت أو جلب تقارير 27k كرت والشاشة مغلقة دون انقطاع + حجم `arm64-v8a` أقل من 32 MB |
| **المرحلة 2 (P1)** | قفل البصمة + تصدير Excel `.xlsx` + بيع ومشاركة كرت كصورة عبر واتساب | `biometric_lock_service.dart`, `excel_export_helper.dart`, `reports_screen.dart`, `userman_screen.dart` | تصدير ملف `.xlsx` سليم يُفتح في Excel/Google Sheets + قفل بصمة يعمل بسلاسة + إرسال كرت PNG للعميل بضغطتين |
| **المرحلة 3 (P2)** | محرر صفحة دخول الهوتسبوت + QR تسجيل دخول تلقائي + تقسيم PDF + التحديث الذاتي | `hotspot_login_preview_screen.dart`, `pdf_generator_helper.dart`, `app_update_service.dart` | تعديل ومعاينة ورفع صفحة دخول + توليد 5000 كرت مقسمة تلقائياً بلا بطء + فحص تحديث آمن بـ SHA-256 |
| **المرحلة 4 (P2/P3)** | توسيع `rust/mikromanager_core` لتجميع الجلسات والمزامنة التفاضلية | `rust/mikromanager_core/src/lib.rs`, `native_compute_engine_native.dart`, `subscribers_repository.dart` | تجميع 50,000 جلسة في أقل من 15ms مع استهلاك CPU منخفض جداً على الميكروتك |
| **المرحلة 5 (P3)** | Shimmer UI + Baseline Profile + اختبارات التجاوب النهائية | `pubspec.yaml`, شاشات القوائم، `test/` | `flutter analyze` = 0 أخطاء + نجاح 100% من الاختبارات على الهاتف والويب |

---

## 6. ملخص الحزم المقترح إضافتها إلى `pubspec.yaml` عند البدء بالتنفيذ

```yaml
dependencies:
  # المرحلة 1: إبقاء الجهاز نشطاً والعمليات الخلفية
  wakelock_plus: ^1.2.8

  # المرحلة 2: الأمان، التصدير، والمشاركة
  local_auth: ^2.3.0
  excel: ^4.0.6
  share_plus: ^10.1.4
  flutter_contacts: ^1.1.9+2

  # المرحلة 3: محرر الأكواد واستيراد القوالب
  flutter_code_editor: ^0.3.3
  highlight: ^0.7.0
  file_picker: ^8.1.7

  # المرحلة 5: تحسين تجربة التحميل
  shimmer: ^3.0.0
```

> **الخطوة التالية:** يمكنك مراجعة هذه الخطة واختيار المرحلة التي تريد أن نبدأ بتنفيذها فعلياً الآن (مثلاً البدء فوراً بـ **المرحلة 1 + المرحلة 2** للحصول على أكبر أثر عملي مباشر لمستخدمي تطبيقك).
