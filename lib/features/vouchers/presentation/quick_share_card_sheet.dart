import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/security/secure_storage_service.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/excel_export_helper.dart';
import '../../dashboard/domain/dashboard_notifier.dart';
import '../../reports/domain/reports_notifier.dart';

/// Builds a smart Hotspot auto-login URL when a DNS/IP is configured,
/// or falls back to clean credentials payload for QR scanners.
String buildSmartCardQrPayload({
  required String username,
  String? password,
  String? hotspotLoginDns,
}) {
  final dns = hotspotLoginDns?.trim() ?? '';
  final pass = (password != null && password.isNotEmpty) ? password : username;
  if (dns.isNotEmpty) {
    final normalized = dns.startsWith('http://') || dns.startsWith('https://')
        ? dns.replaceAll(RegExp(r'/$'), '')
        : 'http://$dns';
    return '$normalized/login?username=${Uri.encodeComponent(username)}&password=${Uri.encodeComponent(pass)}';
  }
  return password != null && password.isNotEmpty && password != username
      ? 'USER:$username|PASS:$password'
      : username;
}

/// Bottom sheet that renders a single card into a crisp PNG image (with QR code)
/// for 1-tap WhatsApp/Telegram sharing, plus optional cash-sale recording.
class QuickShareCardSheet extends ConsumerStatefulWidget {
  final String username;
  final String? password;
  final String profile;
  final double price;
  final String cardType; // 'usermanager' | 'hotspot'
  final String networkName;

  const QuickShareCardSheet({
    super.key,
    required this.username,
    this.password,
    required this.profile,
    required this.price,
    this.cardType = 'usermanager',
    this.networkName = 'MikroManager Pro',
  });

  static Future<void> show(
    BuildContext context, {
    required String username,
    String? password,
    required String profile,
    required double price,
    String cardType = 'usermanager',
    String networkName = 'MikroManager Pro',
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuickShareCardSheet(
        username: username,
        password: password,
        profile: profile,
        price: price,
        cardType: cardType,
        networkName: networkName,
      ),
    );
  }

  @override
  ConsumerState<QuickShareCardSheet> createState() =>
      _QuickShareCardSheetState();
}

class _QuickShareCardSheetState extends ConsumerState<QuickShareCardSheet> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  bool _recordAsCashSale = true;
  bool _isBusy = false;
  String? _hotspotDns;

  @override
  void initState() {
    super.initState();
    _loadDns();
  }

  Future<void> _loadDns() async {
    try {
      final dns = await SecureStorageService.getHotspotLoginDns();
      if (mounted) {
        setState(() => _hotspotDns = dns);
      }
    } catch (_) {}
  }

  Future<void> _recordSaleIfRequested() async {
    if (!_recordAsCashSale || widget.price <= 0) return;
    final session = ref.read(sessionControllerProvider).session;
    if (session == null) return;
    try {
      final repo = ref.read(reportsRepositoryProvider);
      await repo.recordCardSale(
        connectionId: session.connectionId,
        cardType: widget.cardType,
        username: widget.username,
        profile: widget.profile,
        price: widget.price,
        soldBy: session.username,
      );
      ref.invalidate(dashboardKpiProvider);
    } catch (_) {}
  }

  Future<void> _shareAsImage() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('تعذر التقاط صورة الكرت');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('تعذر تحويل الكرت إلى PNG');
      }
      final bytes = byteData.buffer.asUint8List();

      await _recordSaleIfRequested();
      await ExcelExportHelper.shareBytesFile(
        bytes: bytes,
        fileName: 'card_${widget.username}.png',
        mimeType: 'image/png',
        subject: 'كرت إنترنت - ${widget.networkName}',
        text: _buildShareText(),
      );

      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر مشاركة الصورة: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _shareAsText() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await _recordSaleIfRequested();
      await SharePlus.instance.share(
        ShareParams(
          text: _buildShareText(),
          subject: 'كرت إنترنت - ${widget.networkName}',
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر مشاركة النص: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String _buildShareText() {
    final hasSeparatePass = widget.password != null &&
        widget.password!.isNotEmpty &&
        widget.password != widget.username;
    final lines = [
      '📶 *${widget.networkName}*',
      '🎫 كود الكرت: `${widget.username}`',
      if (hasSeparatePass) '🔑 كلمة المرور: `${widget.password}`',
      '📦 الباقة: ${widget.profile}',
      if (widget.price > 0) '💰 السعر: ${widget.price.toStringAsFixed(0)} ر.ي',
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasSeparatePass = widget.password != null &&
        widget.password!.isNotEmpty &&
        widget.password != widget.username;
    final qrData = buildSmartCardQrPayload(
      username: widget.username,
      password: widget.password,
      hotspotLoginDns: _hotspotDns,
    );

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textSecondary.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.send_to_mobile_rounded,
                    color: AppColors.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'مشاركة وبيع الكرت سريعاً',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  tooltip: 'نسخ بيانات الكرت',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _buildShareText()));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم نسخ بيانات الكرت'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Renderable crisp voucher card preview (captured to PNG for sharing)
            RepaintBoundary(
              key: _cardBoundaryKey,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F766E), Color(0xFF0B4F4A)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.networkName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              widget.price > 0
                                  ? '${widget.profile} • ${widget.price.toStringAsFixed(0)} ر.ي'
                                  : widget.profile,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'رقم الكرت / المستخدم',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 10.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.username,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5,
                              fontFamily: 'monospace',
                            ),
                          ),
                          if (hasSeparatePass) ...[
                            const SizedBox(height: 6),
                            Text(
                              'كلمة المرور: ${widget.password}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: QrImageView(
                        data: qrData,
                        size: 86,
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (widget.price > 0) ...[
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _recordAsCashSale,
                activeColor: AppColors.addGreen,
                onChanged: (v) =>
                    setState(() => _recordAsCashSale = v ?? true),
                title: Text(
                  'تسجيل البيع تلقائياً في سجل المبيعات (${widget.price.toStringAsFixed(0)} ر.ي)',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ] else
              const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isBusy ? null : _shareAsImage,
                    icon: const Icon(Icons.image_outlined, size: 19),
                    label: Text(_isBusy ? 'جاري التجهيز...' : 'مشاركة كصورة'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isBusy ? null : _shareAsText,
                    icon: const Icon(Icons.chat_outlined, size: 19),
                    label: const Text('مشاركة كنص'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
