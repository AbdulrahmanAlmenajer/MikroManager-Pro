# MikroManager Pro 🚀
### المنظومة الاحترافية لإدارة شبكات MikroTik وتوليد وطباعة الكروت والتقارير المالية — الإصدار 5.0.2
**تطبيق أصلي فائق السرعة مبني بـ Flutter AOT + محرك Rust الأصلي (`FFI`) + Drift SQLite لأجهزة Android والويب وسطح المكتب**

---

<p align="center">
  <img src="https://img.shields.io/badge/Version-5.0.2-0E6E74?style=for-the-badge" alt="Version 5.0.2" />
  <img src="https://img.shields.io/badge/Flutter-AOT%20Native-02569B?logo=flutter&style=for-the-badge" alt="Flutter" />
  <img src="https://img.shields.io/badge/Rust-v1.1.0%20FFI-DEA584?logo=rust&style=for-the-badge" alt="Rust Core" />
  <img src="https://img.shields.io/badge/RouterOS-v6%20%26%20v7-1D64D8?style=for-the-badge" alt="RouterOS v6 & v7" />
  <img src="https://img.shields.io/badge/APK%20(arm64)-27.8%20MB-059669?style=for-the-badge" alt="Split ABI APK Size" />
  <img src="https://img.shields.io/badge/Tests-128%20Passed%20(100%25)-success?style=for-the-badge" alt="Automated Tests" />
</p>

---

## 👨‍💻 المطور (Developer)
* **الاسم:** عبدالرحمن المنجر (Abdulrahman Al-Menajer)
* **GitHub:** [@AbdulrahmanAlmenajer](https://github.com/AbdulrahmanAlmenajer)
* **المستودع الرسمي:** [MikroManager-Pro](https://github.com/AbdulrahmanAlmenajer/MikroManager-Pro)

---

## 🌟 أبرز المميزات والتطويرات في الإصدار 5.0.2

### 1. الأداء الفائق وحماية معالج الميكروتك (Rust Core + Zero-Copy Socket)
- **محرك Rust الأصلي (`rust/mikromanager_core` ABI v1.1.0):** تجميع استهلاك الفترات (`mm_aggregate_period_bytes`)، تجميع الجلسات حسب اليوم (`mm_bucket_sessions_by_day`)، وتوليد آلاف أكواد الكروت الفريدة (`mm_generate_unique_codes`) بكود آلة أصلي (`arm64-v8a` / `armeabi-v7a` / `x86_64`) مع رجوع آمن لـ Dart على الويب.
- **حماية معالج MikroTik في الشبكات الضخمة (20,000+ كرت):** مقبس Zero-Copy، فحص عدد الجلسات أولاً عبر `=count-only=`، إرسال `/cancel` فور انتهاء المهلة، إيقاف التحديث الخلفي أثناء الرفع وجلب التقارير، وخيار **المزامنة السريعة (تجاهل الجلسات الثقيلة)** مباشرة من شاشة تسجيل الدخول.
- **خدمة خلفية أمامية لأندرويد (`MikroOperationService.kt`):** تحفظ استمرار عمليات رفع آلاف الكروت ومزامنة التقارير الضخمة مع إشعار تقدم حي (`1%–100%`) و`WakeLock` حتى عند إطفاء الشاشة أو التبديل لتطبيق آخر.

### 2. واجهات عصرية متجاوبة للهواتف والويب
- **شاشة تسجيل دخول ذكية (`RouterLoginScreen`):** مبدّل (`بيانات الدخول` / `الراوترات المسجّلة`)، 3 طرق اتصال (`عنوان IP` / `رابط Domain` / `كلاود VPN`)، **مدخل IP رباعي الخانات الذكي (`10 • 0 • 0 • 1`)** مع انتقال تلقائي ودعم اللصق، اختبار اتصال فوري، وخيارات دخول متقدمة (SSL/TLS، REST API، وتنظيف الجداول المؤقتة عند الدخول).
- **لوحة رئيسية شاملة (`DashboardScreen`) + ألوان ثيم ديناميكية + قائمة `+` العائمة (`Floating Pill BottomBar`):**
  - شريط علوي نظيف (`● متصل` + اسم المستخدم + **منتقي ألوان التطبيق (6 ثيمات فورية)** + تبديل الوضع الداكن OLED / الفاتح + تسجيل خروج + خروج آمن).
  - بطاقة راوتر متدرجة تتكيف مع اللون المختار وتعرض: **الإصدار، مدة التشغيل، درجة الحرارة (`/system/health/print`)، المعالج، المستخدمين النشطين، عدد الأجهزة المتصلة، والذاكرة**.
  - بطاقات KPI 2×2 + شبكة **12 خدمة منظمة** بـ 3 أعمدة على الهاتف و4–6 أعمدة على الويب + زر `+` مركزي يفتح **قائمة وصول سريع عائمة** (`إضافة كروت جديدة`، `إدارة الكروت`، `إدارة الباقات`، `تصاميم الكروت`، `تقارير الدفعات`).
- **مركز خدمات اليوزرمنجر (`/userman-hub`) ومعالج صيانة المنتهية (5 خطوات):**
  - بوابة تشغيل فورية بـ 9 أدوات: إضافة كروت، إدارة الكروت (**بتصفية الحالة وترقيم صفحات 50/صفحة وتحديد متعدد للحذف الجماعي**)، إدارة الباقات، **⚡ كروت مستعجلة (1-Tap)**، **إضافة كرت واحد فوري**، **معالج حذف الكروت المنتهية من 5 خطوات آمنة** (ترحيل مالي ← نسخ احتياطي ← حذف بدفعات خفيفة ← إعادة بناء القاعدة ← إعادة تشغيل)، تقارير الدفعات، فحص كرت، والنسخ الاحتياطية.
- **موزعين الكروت ودفتر حساب البقالات (`/resellers`):**
  - إدارة حسابات نقاط البيع والموزعين، تسجيل **عهد الكروت**، تسجيل **التحصيلات النقدية**، وحساب **المتبقي تلقائياً لكل عملة** مع كشف حساب تفصيلي لكل موزع.

### 3. تقارير مالية واستهلاك دقيقة (RouterOS v6 & v7) + مصروفات وصافي ربح
- **فترات زمنية حقيقية:** اليوم، أمس، هذا الأسبوع، هذا الشهر، الشهر الماضي، هذه السنة، يوم مخصص، فترة مخصصة، والكل — مع شريط تقدم حقيقي من 8 مراحل (`1%–100%`).
- **تصدير احترافي:** تصدير **Excel (`.xlsx`) متعدد الأوراق باتجاه RTL** (ملخص، الباقات، نقاط البث، البطاقات، الدفعات)، وتصدير **PDF** و**CSV**.
- **المصروفات وصافي الربح (`/expenses`):** تسجيل مصروفات الشبكة حسب التصنيف وحساب صافي الربح الحقيقي (`المبيعات - المصروفات`).

### 4. توليد وتصميم وطباعة الكروت (A4 PDF + حراري Bluetooth + مشاركة PNG)
- **طباعة حتى 5,000 كرت** مع الترقيم التسلسلي (`SN-0001`)، **خيار استبعاد الأحرف والأرقام المتشابهة (`0, 1, O, I, L`)**، ترقيم الصفحات، المعاينة الحية، شبكات مخصصة (`3×5` إلخ)، وأرشيف PDF محلي.
- **نافذة رفع مباشرة بعدّاد زمني حي (`الوقت المستغرق: MM:SS`):** تعرض العدد المرفوع/الإجمالي، رقم الكرت الحالي، قراءة معالج الراوتر، وزر إيقاف آمن.
- **رمز QR للدخول التلقائي الحقيقي:** يدعم نطاق صفحة الهوتسبوت (`/login?username=...&password=...`).
- **مشاركة وبيع سريع للكرت كصورة PNG:** تحويل أي كرت لبطاقة مصممة مع QR ومشاركتها بضغطة واحدة عبر واتساب/تيليجرام مع خيار تسجيل البيع نقدياً تلقائياً.
- **استوديو ومحرر صفحة الهوتسبوت (`/hotspot-preview`):** معاينة مرئية + محرر `HTML/CSS` حي + تصدير قالب `hotspot_login_template.zip` جاهز للرفع إلى الراوتر.

### 5. الأمان، الصلاحيات، نقاط البث، والتحديثات
- **التحقق الصارم من صلاحيات MikroTik (`/user/group`):** حسابات القراءة فقط (`UserRole.readOnly`) تعرض التقارير وتراقب الشبكة بشكل طبيعي، بينما تُمنع من الإضافة أو الطباعة أو التعديل أو الحذف مع رسائل عربية واضحة + شاشة **الملف الشخصي والصلاحيات (`/profile`)**.
- **قفل التطبيق بالبصمة / رمز الجهاز (`local_auth`)** + `android:allowBackup="false"` + تخزين كلمات المرور في `FlutterSecureStorage` المشفر.
- **نقاط البث (الأكسسات) المتقدمة (`/access-points`):** اكتشاف تلقائي عبر MNDP/CDP، عرض **إجمالي الأكسسات**، **إجمالي المتصلين بالشبكة**، **IP قابل للنسخ**، و**عدد المستخدمين المتصلين بكل أكسس**.
- **فحص التحديثات الآمن (`AppUpdateService`)** + دليل التشغيل والإرشاد (`/help`) + النسخ الاحتياطي مع SHA-256 + بوت تيليجرام وWireGuard.

---

## 🏛️ المعمارية الهندسية وهيكل المشروع

```text
MikroManager-Pro/
├── rust/mikromanager_core/           # محرك Rust الأصلي (FFI ABI v1.1.0) + اختبارات وحدة
├── scripts/build_rust_android.ps1    # سكربت بناء مكتبات .so للثلاث معماريات (arm64/v7a/x86_64)
├── android/app/src/main/
│   ├── kotlin/.../MikroOperationService.kt  # خدمة الخلفية الأمامية (dataSync + WakeLock)
│   ├── kotlin/.../MainActivity.kt           # FlutterFragmentActivity + MethodChannel
│   └── jniLibs/{arm64-v8a,armeabi-v7a,x86_64}/libmikromanager_core.so
├── lib/
│   ├── main.dart & app.dart          # نقطة الدخول، الثيم OLED، وحارس البصمة
│   ├── core/
│   │   ├── database/                 # Drift SQLite (schema v7 + جدول network_expenses)
│   │   ├── native/                   # جسر Rust FFI مع رجوع آمن لـ Dart على الويب
│   │   ├── network/                  # Zero-Copy RouterOS Socket / SSL / REST / Demo Adapter
│   │   ├── router/                   # GoRouter + حارس الجلسة + شريط التنقل العائم
│   │   ├── security/                 # FlutterSecureStorage + BiometricLockService
│   │   ├── services/                 # BackgroundOperationService + AppUpdateService + AppExit
│   │   ├── session/                  # إدارة الجلسة وكشف سياسات MikroTik الفعلية
│   │   ├── utils/                    # PDF + Excel (.xlsx) + ESC/POS + RouterOS Date Parser
│   │   └── widgets/                  # TaskProgressBanner + ShimmerCardList
│   └── features/                     # auth, dashboard, userman, hotspot, vouchers, reports,
│                                     # expenses, access_points, subscribers, topology,
│                                     # routers, backup, telegram_bot, settings
└── test/                             # اختبارات آلية شاملة (128 اختباراً ناجحاً على الهاتف والويب)
```

---

## 🛠️ أوامر البناء والاختبار (Build & Test)

### 1. إعادة بناء مكتبات Rust لنظام Android (عند تعديل `rust/mikromanager_core`)
```powershell
powershell -ExecutionPolicy Bypass -File scripts\build_rust_android.ps1
```

### 2. التحليل الساكن والاختبارات الآلية
```bash
dart analyze lib/
flutter test
```

### 3. بناء نسخ الـ APK المقسّمة حسب المعمارية (`Split-ABI` — موصى به)
```bash
flutter build apk --release --split-per-abi
```
المخرجات الجاهزة في `build/app/outputs/flutter-apk/`:
* **`MikroManager-Pro-arm64-v8a.apk`** (~**27.8 MB** — للهواتف الحديثة 64-bit)
* **`MikroManager-Pro-armeabi-v7a.apk`** (~**26.5 MB** — للهواتف القديمة 32-bit)
* **`MikroManager-Pro-x86_64.apk`** (~**29.2 MB** — للمحاكيات وأجهزة x86_64)

### 4. التشغيل على الويب
```bash
flutter run -d chrome
# أو عبر خادم ويب محلي:
flutter run -d web-server --web-hostname=127.0.0.1 --web-port=8088
```

---

## ⚙️ إعداد راوتر MikroTik للربط بالتطبيق

```routeros
# تفعيل خدمة API (منفذ 8728) أو API-SSL المشفر (منفذ 8729)
/ip service enable api
/ip service set api port=8728
/ip service enable api-ssl
/ip service set api-ssl port=8729

# إنشاء مستخدمين بصلاحيات مناسبة
/user add name=mikromanager group=full password="StrongPassword123"
/user add name=viewer_only group=read password="ViewerPassword123"
```

---

## 📚 وثائق التطوير
* **[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md)** — السجل الزمني الكامل لمراحل التطوير، التعديلات، نتائج الاختبارات (48/48)، وأحجام النسخ.
* **[CHANGELOG.md](CHANGELOG.md)** — سجل التغييرات والإصدارات.
