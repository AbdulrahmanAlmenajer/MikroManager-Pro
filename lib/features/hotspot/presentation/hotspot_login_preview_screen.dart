import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/excel_export_helper.dart';

/// Hotspot Captive Portal Studio:
/// Tab 1: Visual customizer & Mobile/Tablet/Desktop live preview
/// Tab 2: Live HTML/CSS code editor for MikroTik `login.html` + 1-tap ZIP export
class HotspotLoginPreviewScreen extends StatefulWidget {
  const HotspotLoginPreviewScreen({super.key});

  @override
  State<HotspotLoginPreviewScreen> createState() =>
      _HotspotLoginPreviewScreenState();
}

class _HotspotLoginPreviewScreenState extends State<HotspotLoginPreviewScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _htmlCtrl = TextEditingController();

  String _networkName = 'شبكة النور اللاسلكية';
  String _supportPhone = '777 000 000';
  String _welcomeText = 'أهلاً بك، يرجى إدخال رمز الكرت لتسجيل الدخول للإنترنت';
  Color _brandColor = AppColors.primary;
  double _previewWidth = 360;
  bool _customCodeEdited = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _htmlCtrl.text = _generateMikrotikLoginHtml();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _htmlCtrl.dispose();
    super.dispose();
  }

  String _colorHex(Color c) {
    final argb = c.toARGB32();
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  /// Generates a clean, responsive RTL MikroTik Hotspot `login.html` template
  /// compatible with RouterOS v6 & v7 Hotspot captive portals.
  String _generateMikrotikLoginHtml() {
    final hex = _colorHex(_brandColor);
    return '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>$_networkName — تسجيل الدخول</title>
  <style>
    * { box-sizing: border-box; font-family: Tahoma, Arial, sans-serif; }
    body {
      margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
      background: linear-gradient(135deg, #0f172a 0%, #1e293b 100%); color: #f8fafc; padding: 16px;
    }
    .card {
      width: 100%; max-width: 390px; background: rgba(30,41,59,0.92);
      border: 1px solid rgba(255,255,255,0.12); border-radius: 20px; padding: 28px 22px;
      text-align: center; box-shadow: 0 20px 45px rgba(0,0,0,0.4);
    }
    .logo {
      width: 68px; height: 68px; margin: 0 auto 14px; border-radius: 50%;
      background: ${hex}26; color: $hex; display: flex; align-items: center;
      justify-content: center; font-size: 30px; font-weight: bold;
    }
    h1 { margin: 0 0 6px; font-size: 21px; }
    p.sub { margin: 0 0 20px; font-size: 13px; color: #94a3b8; }
    input[type="text"], input[type="password"] {
      width: 100%; padding: 13px 14px; margin-bottom: 12px; border-radius: 12px;
      border: 1px solid rgba(255,255,255,0.16); background: #0f172a; color: #fff;
      font-size: 16px; text-align: center; letter-spacing: 1.5px; outline: none;
    }
    input:focus { border-color: $hex; }
    button {
      width: 100%; padding: 13px; border: none; border-radius: 12px;
      background: $hex; color: #fff; font-size: 16px; font-weight: bold; cursor: pointer;
    }
    .err {
      margin-top: 12px; padding: 10px; border-radius: 10px;
      background: rgba(239,68,68,0.15); color: #fca5a5; font-size: 13px;
    }
    .footer { margin-top: 22px; font-size: 12px; color: #94a3b8; }
  </style>
</head>
<body>
  <div class="card">
    <div class="logo">Wi-Fi</div>
    <h1>$_networkName</h1>
    <p class="sub">$_welcomeText</p>
    <form name="login" action="\$(link-login-only)" method="post">
      <input type="hidden" name="dst" value="\$(link-orig)" />
      <input type="hidden" name="popup" value="true" />
      <input name="username" type="text" value="\$(username)" placeholder="رمز الكرت (PIN)" required autofocus />
      <input name="password" type="password" placeholder="كلمة المرور (إن وجدت)" />
      <button type="submit">اتصال بالإنترنت</button>
    </form>
    \$(if error)<div class="err">\$(error)</div>\$(endif)
    <div class="footer">خدمة العملاء: $_supportPhone</div>
  </div>
</body>
</html>
''';
  }

  void _syncHtmlFromVisual() {
    if (!_customCodeEdited) {
      _htmlCtrl.text = _generateMikrotikLoginHtml();
    }
  }

  Future<void> _exportTemplateZip() async {
    try {
      final htmlBytes = utf8.encode(_htmlCtrl.text);
      final readmeBytes = utf8.encode(
        'MikroManager Pro Hotspot Template\n'
        'Upload login.html to /hotspot/login.html on your MikroTik RouterOS Files.\n',
      );

      final archive = Archive()
        ..addFile(ArchiveFile('hotspot/login.html', htmlBytes.length, htmlBytes))
        ..addFile(ArchiveFile(
            'hotspot/README.txt', readmeBytes.length, readmeBytes));

      final zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null) throw Exception('فشل ضغط القالب');

      await ExcelExportHelper.shareBytesFile(
        bytes: Uint8List.fromList(zipBytes),
        fileName: 'hotspot_login_template.zip',
        mimeType: 'application/zip',
        subject: 'قالب صفحة دخول Hotspot — $_networkName',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر تصدير القالب: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('استوديو ومحرر صفحة الهوتسبوت'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.visibility_outlined, size: 19), text: 'المعاينة المرئية'),
            Tab(icon: Icon(Icons.code_rounded, size: 19), text: 'محرر HTML/CSS'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            tooltip: 'تصدير قالب Hotspot جاهز (ZIP)',
            onPressed: _exportTemplateZip,
          ),
          if (_tabController.index == 0) ...[
            IconButton(
              icon: const Icon(Icons.phone_android),
              tooltip: 'حجم الهاتف (Mobile)',
              onPressed: () => setState(() => _previewWidth = 360),
            ),
            IconButton(
              icon: const Icon(Icons.tablet_mac),
              tooltip: 'حجم اللوحي (Tablet)',
              onPressed: () => setState(() => _previewWidth = 550),
            ),
          ],
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildVisualPreviewTab(),
          _buildCodeEditorTab(),
        ],
      ),
    );
  }

  Widget _buildVisualPreviewTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        final customizer = Container(
          width: isWide ? 320 : double.infinity,
          height: isWide ? double.infinity : 290,
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            border: Border(
              right: isWide
                  ? const BorderSide(color: Colors.white12)
                  : BorderSide.none,
              top: !isWide
                  ? const BorderSide(color: Colors.white12)
                  : BorderSide.none,
            ),
          ),
          padding: const EdgeInsets.all(16),
          child: ListView(
            children: [
              const Row(
                children: [
                  Icon(Icons.palette_outlined, color: AppColors.cyanAccent),
                  SizedBox(width: 8),
                  Text('تخصيص صفحة الدخول',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)),
                ],
              ),
              const Divider(height: 20),
              TextFormField(
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'اسم الشبكة'),
                initialValue: _networkName,
                onChanged: (val) => setState(() {
                  _networkName = val;
                  _syncHtmlFromVisual();
                }),
              ),
              const SizedBox(height: 12),
              TextFormField(
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'رسالة الترحيب'),
                initialValue: _welcomeText,
                onChanged: (val) => setState(() {
                  _welcomeText = val;
                  _syncHtmlFromVisual();
                }),
              ),
              const SizedBox(height: 12),
              TextFormField(
                style: const TextStyle(color: Colors.white),
                decoration:
                    const InputDecoration(labelText: 'رقم هاتف الدعم الفني'),
                initialValue: _supportPhone,
                onChanged: (val) => setState(() {
                  _supportPhone = val;
                  _syncHtmlFromVisual();
                }),
              ),
              const SizedBox(height: 14),
              const Text('لون الهوية الرئيسي:',
                  style: TextStyle(fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildColorDot(AppColors.primary),
                  _buildColorDot(AppColors.cyanAccent),
                  _buildColorDot(Colors.deepPurpleAccent),
                  _buildColorDot(Colors.orangeAccent),
                  _buildColorDot(AppColors.addGreen),
                ],
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _exportTemplateZip,
                icon: const Icon(Icons.download_rounded),
                label: const Text('تصدير القالب للراوتر (ZIP)'),
              ),
            ],
          ),
        );
        final previewFrame = Expanded(
          flex: isWide ? 3 : 1,
          child: Container(
            color: Colors.black26,
            alignment: Alignment.center,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
              child: Container(
                width: _previewWidth == double.infinity
                    ? constraints.maxWidth
                    : _previewWidth.clamp(240.0, constraints.maxWidth),
                height: 540,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius:
                      BorderRadius.circular(_previewWidth < 600 ? 28 : 12),
                  border: Border.all(color: Colors.white24, width: 4),
                  boxShadow: const [
                    BoxShadow(
                        color: Colors.black45,
                        blurRadius: 20,
                        spreadRadius: 4),
                  ],
                ),
                child: ClipRRect(
                  borderRadius:
                      BorderRadius.circular(_previewWidth < 600 ? 24 : 8),
                  child: _buildCaptivePortalPage(),
                ),
              ),
            ),
          ),
        );
        return isWide
            ? Row(children: [previewFrame, customizer])
            : Column(children: [previewFrame, customizer]);
      },
    );
  }

  Widget _buildCodeEditorTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          color: const Color(0xFF0F172A),
          child: Row(
            children: [
              const Icon(Icons.html_rounded, color: AppColors.emeraldLight),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'login.html (جاهز لـ RouterOS v6 / v7)',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _customCodeEdited = false;
                    _htmlCtrl.text = _generateMikrotikLoginHtml();
                  });
                },
                icon: const Icon(Icons.restore, size: 17, color: Colors.white70),
                label: const Text('إعادة توليد',
                    style: TextStyle(color: Colors.white70, fontSize: 12)),
              ),
              IconButton(
                icon: const Icon(Icons.copy_rounded,
                    size: 19, color: Colors.white),
                tooltip: 'نسخ كود HTML',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _htmlCtrl.text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ كود login.html')),
                  );
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: const Color(0xFF111827),
            padding: const EdgeInsets.all(12),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _htmlCtrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  color: Color(0xFFE2E8F0),
                  height: 1.45,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'اكتب أو عدّل كود login.html هنا...',
                  hintStyle: TextStyle(color: Colors.white38),
                ),
                onChanged: (_) => _customCodeEdited = true,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColorDot(Color color) {
    final isSelected = _brandColor == color;
    return GestureDetector(
      onTap: () => setState(() {
        _brandColor = color;
        _syncHtmlFromVisual();
      }),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: isSelected ? Border.all(color: Colors.white, width: 3) : null,
        ),
      ),
    );
  }

  Widget _buildCaptivePortalPage() {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: _brandColor.withValues(alpha: 0.2),
                child: Icon(Icons.wifi, size: 38, color: _brandColor),
              ),
              const SizedBox(height: 12),
              Text(
                _networkName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _welcomeText,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Colors.white60),
              ),
              const SizedBox(height: 24),
              TextField(
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 18, letterSpacing: 2, color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'رمز الكرت (PIN)',
                  hintStyle:
                      const TextStyle(color: Colors.white30, letterSpacing: 0),
                  filled: true,
                  fillColor: const Color(0xFF1E293B),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: _brandColor, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _brandColor,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {},
                child: const Text('اتصال بالإنترنت',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.support_agent,
                      size: 16, color: Colors.white38),
                  const SizedBox(width: 6),
                  Text(
                    'خدمة العملاء: $_supportPhone',
                    style: const TextStyle(fontSize: 11, color: Colors.white38),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
