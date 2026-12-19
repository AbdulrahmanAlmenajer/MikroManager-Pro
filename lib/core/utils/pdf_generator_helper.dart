// ignore_for_file: prefer_const_constructors
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../database/app_database.dart';
import '../security/secure_storage_service.dart';
import 'local_file_helper.dart';

class VoucherCardData {
  final String username;
  final String password;
  final String profile;
  final double price;
  final String? validity;
  final String? networkName;
  final String? cardType;
  final String? serialNumber;
  final bool isPrinted;

  VoucherCardData({
    required this.username,
    required this.password,
    required this.profile,
    required this.price,
    this.validity,
    this.networkName,
    this.cardType,
    this.serialNumber,
    this.isPrinted = false,
  });

  Map<String, dynamic> toJson() => {
        'username': username,
        'password': password,
        'profile': profile,
        'price': price,
        'validity': validity,
        'networkName': networkName,
        'cardType': cardType,
        'serialNumber': serialNumber,
        'isPrinted': isPrinted,
      };

  factory VoucherCardData.fromJson(Map<String, dynamic> json) =>
      VoucherCardData(
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        profile: json['profile'] as String? ?? '',
        price: (json['price'] as num?)?.toDouble() ?? 0.0,
        validity: json['validity'] as String?,
        networkName: json['networkName'] as String?,
        cardType: json['cardType'] as String?,
        serialNumber: json['serialNumber'] as String?,
        isPrinted: json['isPrinted'] as bool? ?? false,
      );
}

class PdfGeneratorHelper {
  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;
  static Uint8List? _cachedRegularBytes;
  static Uint8List? _cachedBoldBytes;
  static String? _cachedHotspotLoginDns;

  static pw.ThemeData get resolvedTheme => _resolveTheme();

  /// Builds a real MikroTik Hotspot auto-login QR URL using the configured
  /// DNS/IP (from Settings -> رابط الدخول التلقائي في رمز QR), falling back
  /// to standard `http://login.hotspot/login?username=...&password=...`.
  static String buildHotspotQrUrl(VoucherCardData voucher, {String? loginDns}) {
    final rawDns = (loginDns ?? _cachedHotspotLoginDns ?? '').trim();
    final base = rawDns.isEmpty
        ? 'http://login.hotspot'
        : (rawDns.startsWith('http://') || rawDns.startsWith('https://')
            ? rawDns.replaceAll(RegExp(r'/$'), '')
            : 'http://$rawDns');
    final u = Uri.encodeComponent(voucher.username);
    final p = Uri.encodeComponent(
        voucher.password.isNotEmpty ? voucher.password : voucher.username);
    return '$base/login?username=$u&password=$p';
  }

  /// Loads and caches Cairo font for Arabic PDF generation
  static Future<void> ensureFontsLoaded() async {
    try {
      _cachedHotspotLoginDns = await SecureStorageService.getHotspotLoginDns();
    } catch (_) {}
    if (_cachedRegularFont != null && _cachedBoldFont != null) return;
    try {
      final regData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      _cachedRegularBytes = regData.buffer.asUint8List();
      _cachedRegularFont = pw.Font.ttf(regData);
    } catch (_) {
      try {
        final b = LocalFileHelper.readBytesSyncOrNull(
          'assets/fonts/Cairo-Regular.ttf',
        );
        if (b != null) {
          _cachedRegularBytes = b;
          _cachedRegularFont = pw.Font.ttf(b.buffer.asByteData());
        }
      } catch (_) {}
    }

    try {
      final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
      _cachedBoldBytes = boldData.buffer.asUint8List();
      _cachedBoldFont = pw.Font.ttf(boldData);
    } catch (_) {
      try {
        final b = LocalFileHelper.readBytesSyncOrNull(
          'assets/fonts/Cairo-Bold.ttf',
        );
        if (b != null) {
          _cachedBoldBytes = b;
          _cachedBoldFont = pw.Font.ttf(b.buffer.asByteData());
        }
      } catch (_) {}
    }
  }

  static pw.ThemeData _resolveTheme() {
    if (_cachedRegularFont != null && _cachedBoldFont != null) {
      return pw.ThemeData.withFont(
        base: _cachedRegularFont!,
        bold: _cachedBoldFont!,
      );
    } else if (_cachedRegularFont != null) {
      return pw.ThemeData.withFont(base: _cachedRegularFont!);
    }
    return pw.ThemeData();
  }

  static pw.TextDirection _textDirFor(String text) {
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
    return hasArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  }

  static String _formatSerialDisplay(String serial, {bool withPrefix = false}) {
    final trimmed = serial.trim();
    if (!withPrefix) return trimmed;
    if (trimmed.toUpperCase().startsWith('SN')) return trimmed;
    return 'SN: $trimmed';
  }

  static PdfColor _resolveColor(dynamic colorValue, PdfColor fallback) {
    if (colorValue == null) return fallback;
    if (colorValue is int) return PdfColor.fromInt(colorValue);
    if (colorValue is String) {
      var clean = colorValue.replaceAll('#', '').trim();
      if (clean.length == 6) clean = 'FF$clean';
      final val = int.tryParse(clean, radix: 16);
      if (val != null) return PdfColor.fromInt(val);
    }
    return fallback;
  }

  /// Generate A4 Grid PDF for vouchers batch (supports 5000+ cards cleanly in Isolate)
  static Future<Uint8List> generateA4VouchersPdf({
    required List<VoucherCardData> vouchers,
    String networkName = 'MikroManager Pro',
    int cardsPerRow = 3,
    int cardsPerPage = 12,
    bool showQrCode = true,
    bool showPageNumbers = true,
    String? batchName,
    VoucherTemplatesTableData? template,
    Uint8List? bgImageBytes,
  }) async {
    await ensureFontsLoaded();

    final regBytes = _cachedRegularBytes;
    final boldBytes = _cachedBoldBytes;

    // Offload PDF generation to a separate isolate for any batch >= 24 cards
    if (regBytes != null && vouchers.length >= 24) {
      try {
        return await Isolate.run(() async {
          final regularFont = pw.Font.ttf(ByteData.view(regBytes.buffer));
          final boldFont = boldBytes != null
              ? pw.Font.ttf(ByteData.view(boldBytes.buffer))
              : null;
          return await _buildA4PdfSync(
            vouchers: vouchers,
            networkName: networkName,
            cardsPerRow: cardsPerRow,
            cardsPerPage: cardsPerPage,
            showQrCode: showQrCode,
            showPageNumbers: showPageNumbers,
            batchName: batchName,
            template: template,
            bgImageBytes: bgImageBytes,
            regularFont: regularFont,
            boldFont: boldFont,
          );
        });
      } catch (_) {
        // Fallback cleanly to current isolate
      }
    }

    return await _buildA4PdfSync(
      vouchers: vouchers,
      networkName: networkName,
      cardsPerRow: cardsPerRow,
      cardsPerPage: cardsPerPage,
      showQrCode: showQrCode,
      showPageNumbers: showPageNumbers,
      batchName: batchName,
      template: template,
      bgImageBytes: bgImageBytes,
      regularFont: _cachedRegularFont,
      boldFont: _cachedBoldFont,
    );
  }

  static Future<Uint8List> _buildA4PdfSync({
    required List<VoucherCardData> vouchers,
    required String networkName,
    required int cardsPerRow,
    required int cardsPerPage,
    required bool showQrCode,
    required bool showPageNumbers,
    String? batchName,
    VoucherTemplatesTableData? template,
    Uint8List? bgImageBytes,
    pw.Font? regularFont,
    pw.Font? boldFont,
  }) async {
    final theme = (regularFont != null && boldFont != null)
        ? pw.ThemeData.withFont(base: regularFont, bold: boldFont)
        : (regularFont != null
            ? pw.ThemeData.withFont(base: regularFont)
            : pw.ThemeData());
    // compress: true dramatically reduces PDF memory/file footprint for 5000+ card batches
    final pdf = pw.Document(theme: theme, compress: true);

    final effectiveCols = (template?.cardsPerRow ?? cardsPerRow).clamp(1, 8);
    final effectivePerPage = (template?.cardsPerPage ?? cardsPerPage).clamp(1, 240);
    final effectiveRows = (effectivePerPage / effectiveCols).ceil().clamp(1, 30);

    // Parse extended config from template.configJson once per document (not per card!)
    Map<String, dynamic>? decodedConfig;
    if (template?.configJson != null && template!.configJson!.isNotEmpty) {
      try {
        decodedConfig =
            jsonDecode(template.configJson!) as Map<String, dynamic>?;
      } catch (_) {}
    }

    final double marginH = (decodedConfig?['marginH'] as num?)?.toDouble() ??
        template?.marginMm ??
        4.0;
    final double marginV = (decodedConfig?['marginV'] as num?)?.toDouble() ??
        template?.marginMm ??
        4.0;
    final String? pageNote =
        (decodedConfig?['pageNote'] as String?)?.trim().isNotEmpty == true
            ? decodedConfig!['pageNote'] as String
            : null;
    final bool effectiveShowPageNum =
        decodedConfig?['enablePageNumber'] as bool? ?? showPageNumbers;
    final double pageNumSize =
        (decodedConfig?['pageNumberSize'] as num?)?.toDouble() ?? 8.0;
    final String pageNumFormat =
        (decodedConfig?['pageNumberFormat'] as String?) ??
            'صفحة {page} من {total}';
    final bool useTabular = decodedConfig?['useTabular'] as bool? ?? false;
    final List<dynamic>? tableRows =
        decodedConfig?['tableRows'] as List<dynamic>?;
    final Map<String, dynamic>? elements =
        decodedConfig?['elements'] as Map<String, dynamic>?;

    // Cache background image once for memory efficiency
    pw.MemoryImage? cachedBgImage;
    if (bgImageBytes != null && bgImageBytes.isNotEmpty) {
      cachedBgImage = pw.MemoryImage(bgImageBytes);
    } else if (template?.logoPath != null && template!.logoPath!.isNotEmpty) {
      try {
        final b = LocalFileHelper.readBytesSyncOrNull(template.logoPath!);
        if (b != null) {
          cachedBgImage = pw.MemoryImage(b);
        }
      } catch (_) {}
    }

    const pageMarginPts = 14.0;
    const headerReservePts = 18.0;
    final double footerReservePts =
        effectiveShowPageNum ? (pageNumSize * 2.2).clamp(20.0, 42.0) : 0.0;
    final bool hasAnySerial = vouchers.any(
      (v) => v.serialNumber != null && v.serialNumber!.trim().isNotEmpty,
    );
    final bool reserveHeader =
        batchName != null || pageNote != null || hasAnySerial;
    final printableWidth = PdfPageFormat.a4.width - (pageMarginPts * 2);
    final printableHeight = PdfPageFormat.a4.height -
        (pageMarginPts * 2) -
        (reserveHeader ? headerReservePts : 0) -
        footerReservePts;

    final spacingX = marginH * PdfPageFormat.mm * 0.6;
    final spacingY = marginV * PdfPageFormat.mm * 0.6;
    final cellWidth =
        ((printableWidth - (spacingX * (effectiveCols - 1))) / effectiveCols)
            .clamp(30.0, 500.0);
    final cellHeight =
        ((printableHeight - (spacingY * (effectiveRows - 1))) / effectiveRows)
            .clamp(24.0, 500.0);

    final totalPages = (vouchers.length / effectivePerPage).ceil();

    int pageIndex = 0;
    for (int i = 0; i < vouchers.length; i += effectivePerPage) {
      pageIndex++;
      final currentPage = pageIndex;
      final pageVouchers = vouchers.sublist(
        i,
        (i + effectivePerPage < vouchers.length)
            ? i + effectivePerPage
            : vouchers.length,
      );

      final pageSerials = pageVouchers
          .map((v) => v.serialNumber?.trim())
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toList();
      final String? serialRange = pageSerials.isEmpty
          ? null
          : (pageSerials.first == pageSerials.last
              ? pageSerials.first
              : '${pageSerials.first} - ${pageSerials.last}');
      final headerLeft = pageNote ?? batchName;

      // Fast fixed-dimension Row/Column matrix (3-5x faster than GridView in dart_pdf)
      final List<pw.Widget> rowWidgets = [];
      for (int r = 0; r < effectiveRows; r++) {
        final rowStart = r * effectiveCols;
        if (rowStart >= pageVouchers.length) break;

        final List<pw.Widget> colsInRow = [];
        for (int c = 0; c < effectiveCols; c++) {
          final idx = rowStart + c;
          if (idx < pageVouchers.length) {
            colsInRow.add(
              pw.SizedBox(
                width: cellWidth,
                height: cellHeight,
                child: _buildVoucherCard(
                  pageVouchers[idx],
                  networkName,
                  showQrCode,
                  template,
                  cachedBgImage,
                  cellWidth: cellWidth,
                  cellHeight: cellHeight,
                  useTabular: useTabular,
                  tableRows: tableRows,
                  elements: elements,
                ),
              ),
            );
          } else {
            colsInRow.add(pw.SizedBox(width: cellWidth, height: cellHeight));
          }
          if (c < effectiveCols - 1) {
            colsInRow.add(pw.SizedBox(width: spacingX));
          }
        }
        rowWidgets.add(
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.start,
            children: colsInRow,
          ),
        );
        if (r < effectiveRows - 1 && (rowStart + effectiveCols) < pageVouchers.length) {
          rowWidgets.add(pw.SizedBox(height: spacingY));
        }
      }

      final rawPageFormat = pageNumFormat.trim().isEmpty
          ? 'صفحة {page} من {total}'
          : pageNumFormat;
      final pageLabel = rawPageFormat
          .replaceAll('{page}', '$currentPage')
          .replaceAll('{total}', '$totalPages');

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(pageMarginPts),
          textDirection: pw.TextDirection.rtl,
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                if (headerLeft != null || serialRange != null)
                  pw.Container(
                    height: headerReservePts - 2,
                    margin: const pw.EdgeInsets.only(bottom: 2),
                    padding: const pw.EdgeInsets.symmetric(horizontal: 4),
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        bottom: pw.BorderSide(
                            color: PdfColors.grey400, width: 0.5),
                      ),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        if (headerLeft != null)
                          pw.Text(
                            headerLeft,
                            textDirection: _textDirFor(headerLeft),
                            style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.grey700,
                            ),
                          ),
                        if (serialRange != null)
                          pw.Text(
                            'الأرقام: $serialRange',
                            textDirection: pw.TextDirection.rtl,
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: PdfColors.grey600,
                            ),
                          ),
                      ],
                    ),
                  ),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: rowWidgets,
                  ),
                ),
                if (effectiveShowPageNum)
                  pw.Container(
                    height: footerReservePts - 2,
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      pageLabel,
                      textDirection: _textDirFor(pageLabel),
                      style: pw.TextStyle(
                        fontSize: pageNumSize,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }

    return await pdf.save();
  }

  static pw.Widget _buildVoucherCard(
    VoucherCardData voucher,
    String defaultNetworkName,
    bool defaultShowQr,
    VoucherTemplatesTableData? template,
    pw.MemoryImage? bgImage, {
    required double cellWidth,
    required double cellHeight,
    bool useTabular = false,
    List<dynamic>? tableRows,
    Map<String, dynamic>? elements,
  }) {
    if (useTabular && tableRows != null && tableRows.isNotEmpty) {
      return _buildTabularCard(
        voucher,
        defaultNetworkName,
        defaultShowQr,
        template,
        bgImage,
        tableRows,
        cellHeight: cellHeight,
      );
    }

    if (elements != null && elements.isNotEmpty) {
      return _buildCustomPositionedCard(
        voucher,
        defaultNetworkName,
        defaultShowQr,
        template,
        bgImage,
        elements,
        cellWidth: cellWidth,
        cellHeight: cellHeight,
      );
    }

    final netName = template?.headerText?.isNotEmpty == true
        ? template!.headerText!
        : (voucher.networkName ?? defaultNetworkName);

    final showQr = defaultShowQr;
    final showBarcode = template?.showBarcode ?? false;
    final showProfile = template?.showProfile ?? true;
    final showPrice = template?.showPrice ?? true;
    final showValidity = template?.showValidity ?? true;
    final showUser = template?.showUsername ?? true;
    final showPass = template?.showPassword ?? true;

    final bgColor =
        _resolveColor(template?.backgroundColorHex, PdfColors.white);
    final textColor = _resolveColor(template?.textColorHex, PdfColors.black);
    final borderColor =
        _resolveColor(template?.borderColorHex, PdfColors.grey400);
    final headerBgColor =
        _resolveColor(template?.primaryColorHex, PdfColors.teal800);

    final borderWidth = template?.borderWidth ?? 1.0;
    final borderRadius = template?.borderRadius ?? 6.0;
    final scaleFactor = (cellHeight / 105.0).clamp(0.62, 1.0);
    final fontSize = ((template?.fontSize ?? 9.5) * scaleFactor).clamp(5.5, 14.0);
    final titleFontSize =
        ((template?.titleFontSize ?? 10.0) * scaleFactor).clamp(6.0, 15.0);
    final qrDim = (cellHeight * 0.30).clamp(16.0, 40.0);

    final qrData = buildHotspotQrUrl(voucher);

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: bgColor,
        image: bgImage != null
            ? pw.DecorationImage(image: bgImage, fit: pw.BoxFit.cover)
            : null,
        border: pw.Border.all(color: borderColor, width: borderWidth),
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
      ),
      padding: pw.EdgeInsets.all((4.5 * scaleFactor).clamp(2.0, 5.0)),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Container(
            padding: pw.EdgeInsets.symmetric(
              vertical: (2.0 * scaleFactor).clamp(1.0, 2.5),
              horizontal: 4,
            ),
            decoration: pw.BoxDecoration(
              color: headerBgColor,
              borderRadius: pw.BorderRadius.all(
                  pw.Radius.circular(borderRadius > 4 ? borderRadius - 2 : 3)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    netName,
                    textDirection: _textDirFor(netName),
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: titleFontSize * 0.85,
                    ),
                    maxLines: 1,
                  ),
                ),
                if (showProfile) ...[
                  pw.SizedBox(width: 4),
                  pw.Flexible(
                    child: pw.Text(
                      voucher.profile,
                      textDirection: _textDirFor(voucher.profile),
                      style: pw.TextStyle(
                        color: PdfColors.teal100,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: fontSize * 0.76,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              if (showQr)
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: qrData,
                  width: qrDim,
                  height: qrDim,
                ),
              if (showQr && (showPrice || showValidity)) pw.SizedBox(width: 6),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (showPrice)
                    pw.Text(
                      '${voucher.price.toStringAsFixed(0)} ر.ي',
                      textDirection: pw.TextDirection.rtl,
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: fontSize,
                        color: PdfColors.teal800,
                      ),
                    ),
                  if (showValidity &&
                      voucher.validity != null &&
                      voucher.validity!.isNotEmpty)
                    pw.Text(
                      voucher.validity!,
                      textDirection: _textDirFor(voucher.validity!),
                      style: pw.TextStyle(
                        fontSize: fontSize * 0.78,
                        color: PdfColors.grey700,
                      ),
                    ),
                  if (voucher.serialNumber != null &&
                      voucher.serialNumber!.isNotEmpty)
                    pw.Text(
                      _formatSerialDisplay(voucher.serialNumber!, withPrefix: true),
                      textDirection: _textDirFor(voucher.serialNumber!),
                      style: pw.TextStyle(
                        fontSize: fontSize * 0.68,
                        color: PdfColors.grey600,
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (showBarcode)
            pw.BarcodeWidget(
              barcode: pw.Barcode.code128(),
              data: voucher.username,
              width: (cellWidth * 0.7).clamp(50.0, 100.0),
              height: 14,
              drawText: false,
            ),
          pw.Container(
            width: double.infinity,
            padding: pw.EdgeInsets.symmetric(
              vertical: (2.0 * scaleFactor).clamp(1.0, 2.5),
              horizontal: 4,
            ),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Column(
              children: [
                if (showUser)
                  pw.Text(
                    voucher.username,
                    textDirection: _textDirFor(voucher.username),
                    style: pw.TextStyle(
                      color: textColor,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: fontSize,
                    ),
                  ),
                if (showPass &&
                    voucher.password != voucher.username &&
                    voucher.password.isNotEmpty)
                  pw.Text(
                    'Pass: ${voucher.password}',
                    textDirection: pw.TextDirection.ltr,
                    style: pw.TextStyle(
                      fontSize: fontSize * 0.80,
                      color: textColor,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Ink-saving tabular layout matching Group B tabular row editor
  static pw.Widget _buildTabularCard(
    VoucherCardData voucher,
    String defaultNetworkName,
    bool showQrCode,
    VoucherTemplatesTableData? template,
    pw.MemoryImage? bgImage,
    List<dynamic> tableRows, {
    required double cellHeight,
  }) {
    final bgColor =
        _resolveColor(template?.backgroundColorHex, PdfColors.white);
    final borderColor =
        _resolveColor(template?.borderColorHex, PdfColors.grey500);
    final borderWidth = template?.borderWidth ?? 1.0;
    final borderRadius = template?.borderRadius ?? 6.0;
    final baseFontSize = (template?.fontSize ?? 8.5).clamp(6.0, 12.0);
    final netName = template?.headerText?.isNotEmpty == true
        ? template!.headerText!
        : (voucher.networkName ?? defaultNetworkName);

    final now = DateTime.now();
    final todayStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';

    final rowEntries = <MapEntry<String, String>>[];
    for (final raw in tableRows) {
      if (raw is! Map) continue;
      final isVisible = raw['isVisible'] as bool? ?? true;
      if (!isVisible) continue;
      final title = raw['title']?.toString() ?? '';
      final type = raw['type']?.toString() ?? '';

      String val = '';
      switch (type) {
        case 'netName':
          val = netName;
          break;
        case 'username':
          val = voucher.username;
          break;
        case 'password':
          if (voucher.password.isEmpty || voucher.password == voucher.username) {
            continue;
          }
          val = voucher.password;
          break;
        case 'profile':
          val = voucher.profile;
          break;
        case 'validity':
          if (voucher.validity == null || voucher.validity!.trim().isEmpty) {
            continue;
          }
          val = voucher.validity!;
          break;
        case 'price':
          val = '${voucher.price.toStringAsFixed(0)} ر.ي';
          break;
        case 'serialNumber':
          if (voucher.serialNumber == null ||
              voucher.serialNumber!.trim().isEmpty) {
            continue;
          }
          val = voucher.serialNumber!;
          break;
        case 'printDate':
          val = todayStr;
          break;
        default:
          val = raw['customValue']?.toString() ?? '';
          if (val.isEmpty) continue;
      }
      rowEntries.add(MapEntry(title, val));
    }

    final rowCount = rowEntries.length.clamp(1, 10);
    final availableH = (cellHeight - 8.0).clamp(24.0, 400.0);
    final maxPerRowH = availableH / rowCount;
    final fontSize = baseFontSize.clamp(5.0, (maxPerRowH * 0.56).clamp(5.0, 12.0));
    final vPad = (maxPerRowH * 0.08).clamp(0.4, 1.5);

    final visibleRows = rowEntries.map((entry) {
      final title = entry.key;
      final val = entry.value;
      return pw.Container(
        padding: pw.EdgeInsets.symmetric(vertical: vPad, horizontal: 3),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.4),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              title,
              textDirection: _textDirFor(title),
              style: pw.TextStyle(
                fontSize: fontSize * 0.8,
                color: PdfColors.grey700,
              ),
            ),
            pw.SizedBox(width: 4),
            pw.Expanded(
              child: pw.Text(
                val,
                textDirection: _textDirFor(val),
                textAlign: pw.TextAlign.left,
                maxLines: 1,
                style: pw.TextStyle(
                  fontSize: fontSize * 0.92,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
    }).toList();

    final tableColumn = pw.Column(
      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: visibleRows,
    );

    final qrData = buildHotspotQrUrl(voucher);
    final qrSize = (cellHeight * 0.42).clamp(24.0, 44.0);

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: bgColor,
        image: bgImage != null
            ? pw.DecorationImage(image: bgImage, fit: pw.BoxFit.cover)
            : null,
        border: pw.Border.all(color: borderColor, width: borderWidth),
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
      ),
      padding: const pw.EdgeInsets.all(4),
      child: showQrCode
          ? pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Expanded(child: tableColumn),
                pw.SizedBox(width: 4),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: qrData,
                  width: qrSize,
                  height: qrSize,
                ),
              ],
            )
          : tableColumn,
    );
  }

  static pw.Widget _buildCustomPositionedCard(
    VoucherCardData voucher,
    String defaultNetworkName,
    bool defaultShowQr,
    VoucherTemplatesTableData? template,
    pw.MemoryImage? bgImage,
    Map<String, dynamic> elements, {
    required double cellWidth,
    required double cellHeight,
  }) {
    final bgColor =
        _resolveColor(template?.backgroundColorHex, PdfColors.white);
    final borderColor =
        _resolveColor(template?.borderColorHex, PdfColors.grey400);
    final borderWidth = template?.borderWidth ?? 1.0;
    final borderRadius = template?.borderRadius ?? 6.0;

    final now = DateTime.now();
    final todayStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';

    final children = <pw.Widget>[];

    for (final entry in elements.entries) {
      final key = entry.key;
      final el = entry.value;
      if (el is! Map<String, dynamic>) continue;

      final isVisible =
          (el['visible'] as bool?) ?? (el['isVisible'] as bool?) ?? true;
      if (!isVisible) continue;

      // Support both 0..100 percentage (`x`/`y`) and 0..1 normalized (`xPercent`/`yPercent`)
      double xPct = (el['x'] as num?)?.toDouble() ??
          (((el['xPercent'] as num?)?.toDouble() ?? 0.5) * 100.0);
      double yPct = (el['y'] as num?)?.toDouble() ??
          (((el['yPercent'] as num?)?.toDouble() ?? 0.5) * 100.0);
      xPct = xPct.clamp(4.0, 96.0);
      yPct = yPct.clamp(4.0, 96.0);

      // In package:pdf, Alignment.y = +1 is TOP and -1 is BOTTOM.
      final alignment = pw.Alignment(
        (xPct / 50.0) - 1.0,
        1.0 - (yPct / 50.0),
      );

      final fontSize = (el['fontSize'] as num?)?.toDouble() ?? 10.0;
      final isBold =
          (el['bold'] as bool?) ?? (el['isBold'] as bool?) ?? false;
      final isItalic = el['italic'] as bool? ?? false;
      final isMonospace = el['isMonospace'] as bool? ?? false;
      final colorRaw = el['color'] ?? el['colorHex'];
      final textColor = _resolveColor(colorRaw, PdfColors.black);
      final showPill = el['showBackgroundPill'] as bool? ?? false;
      final pillColor = _resolveColor(el['pillColorHex'], PdfColors.white);

      if (key == 'qrCode') {
        if (!defaultShowQr) continue;
        final configuredSize = (el['size'] as num?)?.toDouble() ?? 36.0;
        final maxAllowedQr = (cellHeight * 0.55).clamp(20.0, 52.0);
        final qrSize = configuredSize.clamp(18.0, maxAllowedQr);
        final qrData =
            'http://login.hotspot/?user=${voucher.username}&pass=${voucher.password}';
        children.add(
          pw.Align(
            alignment: alignment,
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: qrData,
              width: qrSize,
              height: qrSize,
            ),
          ),
        );
        continue;
      }

      String text = '';
      switch (key) {
        case 'networkName':
          text = template?.headerText?.isNotEmpty == true
              ? template!.headerText!
              : (voucher.networkName ?? defaultNetworkName);
          break;
        case 'profile':
          text = voucher.profile;
          break;
        case 'price':
          text = '${voucher.price.toStringAsFixed(0)} ر.ي';
          break;
        case 'validity':
          text = voucher.validity ?? '';
          break;
        case 'username':
        case 'code':
          text = voucher.username;
          break;
        case 'password':
          if (voucher.password.isNotEmpty &&
              voucher.password != voucher.username) {
            text = 'Pass: ${voucher.password}';
          }
          break;
        case 'serialNumber':
        case 'serial':
          if (voucher.serialNumber != null &&
              voucher.serialNumber!.isNotEmpty) {
            text = voucher.serialNumber!;
          }
          break;
        case 'printDate':
          text = todayStr;
          break;
      }

      if (text.trim().isEmpty) continue;

      final isAsciiOnly = text.codeUnits.every((c) => c < 128);
      final cellScale = (cellHeight / 105.0).clamp(0.68, 1.0);
      pw.Widget textWidget = pw.Text(
        text,
        textDirection: _textDirFor(text),
        maxLines: 1,
        style: pw.TextStyle(
          fontSize: (fontSize * 0.72 * cellScale).clamp(5.0, 16.0),
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontStyle: isItalic ? pw.FontStyle.italic : pw.FontStyle.normal,
          font: (isMonospace && isAsciiOnly) ? pw.Font.courier() : null,
          color: textColor,
        ),
      );

      if (showPill) {
        textWidget = pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: pw.BoxDecoration(
            color: pillColor,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
          ),
          child: textWidget,
        );
      }

      children.add(
        pw.Align(
          alignment: alignment,
          child: textWidget,
        ),
      );
    }

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: bgColor,
        image: bgImage != null
            ? pw.DecorationImage(image: bgImage, fit: pw.BoxFit.cover)
            : null,
        border: pw.Border.all(color: borderColor, width: borderWidth),
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
      ),
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      child: pw.Stack(
        fit: pw.StackFit.expand,
        children: children,
      ),
    );
  }

  /// Generate Single Thermal Receipt PDF (58mm or 80mm format)
  static Future<Uint8List> generateThermalReceiptPdf({
    required VoucherCardData voucher,
    String networkName = 'MikroManager Pro',
    bool is80mm = false,
    bool showQrCode = true,
    VoucherTemplatesTableData? template,
  }) async {
    return generateThermalReceiptsPdf(
      vouchers: [voucher],
      networkName: networkName,
      is80mm: is80mm,
      showQrCode: showQrCode,
      template: template,
    );
  }

  /// Generate Multi-Page Thermal Receipts PDF (58mm or 80mm format) for a batch
  static Future<Uint8List> generateThermalReceiptsPdf({
    required List<VoucherCardData> vouchers,
    String networkName = 'MikroManager Pro',
    bool is80mm = false,
    bool showQrCode = true,
    VoucherTemplatesTableData? template,
  }) async {
    await ensureFontsLoaded();

    final regBytes = _cachedRegularBytes;
    final boldBytes = _cachedBoldBytes;

    if (regBytes != null && vouchers.length >= 24) {
      try {
        return await Isolate.run(() async {
          final regularFont = pw.Font.ttf(ByteData.view(regBytes.buffer));
          final boldFont = boldBytes != null
              ? pw.Font.ttf(ByteData.view(boldBytes.buffer))
              : null;
          return await _buildThermalReceiptsPdfSync(
            vouchers: vouchers,
            networkName: networkName,
            is80mm: is80mm,
            showQrCode: showQrCode,
            template: template,
            regularFont: regularFont,
            boldFont: boldFont,
          );
        });
      } catch (_) {}
    }

    return await _buildThermalReceiptsPdfSync(
      vouchers: vouchers,
      networkName: networkName,
      is80mm: is80mm,
      showQrCode: showQrCode,
      template: template,
      regularFont: _cachedRegularFont,
      boldFont: _cachedBoldFont,
    );
  }

  static Future<Uint8List> _buildThermalReceiptsPdfSync({
    required List<VoucherCardData> vouchers,
    required String networkName,
    required bool is80mm,
    required bool showQrCode,
    VoucherTemplatesTableData? template,
    pw.Font? regularFont,
    pw.Font? boldFont,
  }) async {
    final theme = (regularFont != null && boldFont != null)
        ? pw.ThemeData.withFont(base: regularFont, bold: boldFont)
        : (regularFont != null
            ? pw.ThemeData.withFont(base: regularFont)
            : pw.ThemeData());
    final pdf = pw.Document(theme: theme, compress: true);
    final width = is80mm ? 72.0 * PdfPageFormat.mm : 54.0 * PdfPageFormat.mm;

    final headerText = template?.headerText?.isNotEmpty == true
        ? template!.headerText!
        : networkName;
    final footerText = template?.footerText ??
        template?.instructionsText ??
        (template?.contactPhone != null
            ? 'الدعم الفني: ${template!.contactPhone}'
            : 'شكراً لاستخدامكم شبكتنا!');

    for (final voucher in vouchers) {
      final effectiveHeader = template?.headerText?.isNotEmpty == true
          ? template!.headerText!
          : (voucher.networkName?.isNotEmpty == true
              ? voucher.networkName!
              : headerText);
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(width, 110 * PdfPageFormat.mm),
          margin: const pw.EdgeInsets.all(5),
          textDirection: pw.TextDirection.rtl,
          build: (pw.Context context) {
            final qrData =
                'http://login.hotspot/?user=${voucher.username}&pass=${voucher.password}';
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  effectiveHeader,
                  textDirection: _textDirFor(effectiveHeader),
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 12,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
                pw.Divider(thickness: 0.5),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        'الباقة: ${voucher.profile}',
                        textDirection: pw.TextDirection.rtl,
                        style: const pw.TextStyle(fontSize: 8.5),
                        maxLines: 1,
                      ),
                    ),
                    pw.SizedBox(width: 4),
                    pw.Text(
                      '${voucher.price.toStringAsFixed(0)} ر.ي',
                      textDirection: pw.TextDirection.rtl,
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
                if (voucher.validity != null &&
                    voucher.validity!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'الصلاحية: ${voucher.validity}',
                    textDirection: pw.TextDirection.rtl,
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ],
                if (voucher.serialNumber != null &&
                    voucher.serialNumber!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'التسلسلي: ${voucher.serialNumber}',
                    textDirection: pw.TextDirection.rtl,
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ],
                if (showQrCode) ...[
                  pw.SizedBox(height: 6),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrData,
                    width: 44,
                    height: 44,
                  ),
                ],
                pw.SizedBox(height: 6),
                pw.Text('كود الدخول:', style: const pw.TextStyle(fontSize: 8)),
                pw.Text(
                  voucher.username,
                  textDirection: _textDirFor(voucher.username),
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                if (voucher.password != voucher.username &&
                    voucher.password.isNotEmpty)
                  pw.Text(
                    'كلمة المرور: ${voucher.password}',
                    textDirection: pw.TextDirection.rtl,
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                pw.Divider(thickness: 0.5),
                pw.Text(
                  footerText,
                  textDirection: _textDirFor(footerText),
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ],
            );
          },
        ),
      );
    }

    return await pdf.save();
  }
}
