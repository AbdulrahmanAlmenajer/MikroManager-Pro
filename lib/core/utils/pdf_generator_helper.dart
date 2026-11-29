// ignore_for_file: prefer_const_constructors
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../database/app_database.dart';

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

  static pw.ThemeData get resolvedTheme => _resolveTheme();

  /// Loads and caches Cairo font for Arabic PDF generation
  static Future<void> ensureFontsLoaded() async {
    if (_cachedRegularFont != null && _cachedBoldFont != null) return;
    try {
      final regData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      _cachedRegularBytes = regData.buffer.asUint8List();
      _cachedRegularFont = pw.Font.ttf(regData);
    } catch (_) {
      try {
        final f = File('assets/fonts/Cairo-Regular.ttf');
        if (f.existsSync()) {
          final b = f.readAsBytesSync();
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
        final f = File('assets/fonts/Cairo-Bold.ttf');
        if (f.existsSync()) {
          final b = f.readAsBytesSync();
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
    final effectivePerPage = (template?.cardsPerPage ?? cardsPerPage).clamp(1, 100);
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
        final f = File(template.logoPath!);
        if (f.existsSync()) {
          cachedBgImage = pw.MemoryImage(f.readAsBytesSync());
        }
      } catch (_) {}
    }

    const pageMarginPts = 14.0;
    const headerReservePts = 18.0;
    const footerReservePts = 16.0;
    final printableWidth = PdfPageFormat.a4.width - (pageMarginPts * 2);
    final printableHeight = PdfPageFormat.a4.height -
        (pageMarginPts * 2) -
        ((batchName != null || pageNote != null) ? headerReservePts : 0) -
        (effectiveShowPageNum ? footerReservePts : 0);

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

      final startSerial = pageVouchers.first.serialNumber;
      final endSerial = pageVouchers.last.serialNumber;
      final serialRange = (startSerial != null && endSerial != null)
          ? '$startSerial - $endSerial'
          : null;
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

      final pageLabel = pageNumFormat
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
                            style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.grey700,
                            ),
                          ),
                        if (serialRange != null)
                          pw.Text(
                            'الأرقام: $serialRange',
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
        template,
        bgImage,
        tableRows,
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

    final showQr = defaultShowQr && (template?.showQrCode ?? true);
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
    final fontSize = (template?.fontSize ?? 9.5).clamp(6.0, 14.0);
    final titleFontSize = (template?.titleFontSize ?? 10.0).clamp(7.0, 15.0);

    final qrData =
        'http://login.hotspot/?user=${voucher.username}&pass=${voucher.password}';

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: bgColor,
        image: bgImage != null
            ? pw.DecorationImage(image: bgImage, fit: pw.BoxFit.cover)
            : null,
        border: pw.Border.all(color: borderColor, width: borderWidth),
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
      ),
      padding: const pw.EdgeInsets.all(5),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 5),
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
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: titleFontSize * 0.85,
                    ),
                    maxLines: 1,
                  ),
                ),
                if (showProfile)
                  pw.Text(
                    voucher.profile,
                    style: pw.TextStyle(
                      color: PdfColors.teal100,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: fontSize * 0.78,
                    ),
                  ),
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
                  width: (cellHeight * 0.32).clamp(24.0, 42.0),
                  height: (cellHeight * 0.32).clamp(24.0, 42.0),
                ),
              if (showQr && (showPrice || showValidity)) pw.SizedBox(width: 6),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (showPrice)
                    pw.Text(
                      '${voucher.price.toStringAsFixed(0)} YER',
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
                      style: pw.TextStyle(
                        fontSize: fontSize * 0.78,
                        color: PdfColors.grey700,
                      ),
                    ),
                  if (voucher.serialNumber != null &&
                      voucher.serialNumber!.isNotEmpty)
                    pw.Text(
                      'SN: ${voucher.serialNumber}',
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
              height: 16,
              drawText: false,
            ),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 4),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Column(
              children: [
                if (showUser)
                  pw.Text(
                    'Code: ${voucher.username}',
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
                    style: pw.TextStyle(
                      fontSize: fontSize * 0.82,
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
    VoucherTemplatesTableData? template,
    pw.MemoryImage? bgImage,
    List<dynamic> tableRows,
  ) {
    final bgColor =
        _resolveColor(template?.backgroundColorHex, PdfColors.white);
    final borderColor =
        _resolveColor(template?.borderColorHex, PdfColors.grey500);
    final borderWidth = template?.borderWidth ?? 1.0;
    final borderRadius = template?.borderRadius ?? 6.0;
    final fontSize = (template?.fontSize ?? 8.5).clamp(6.0, 12.0);
    final netName = template?.headerText?.isNotEmpty == true
        ? template!.headerText!
        : (voucher.networkName ?? defaultNetworkName);

    final visibleRows = <pw.Widget>[];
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
          val = voucher.password.isEmpty ? '-' : voucher.password;
          break;
        case 'profile':
          val = voucher.profile;
          break;
        case 'validity':
          val = voucher.validity ?? '-';
          break;
        case 'price':
          val = '${voucher.price.toStringAsFixed(0)} YER';
          break;
        case 'serialNumber':
          val = voucher.serialNumber ?? '-';
          break;
        default:
          val = raw['customValue']?.toString() ?? '';
      }

      visibleRows.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5, horizontal: 3),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.4),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(title,
                  style: pw.TextStyle(
                      fontSize: fontSize * 0.85, color: PdfColors.grey700)),
              pw.Text(val,
                  style: pw.TextStyle(
                      fontSize: fontSize, fontWeight: pw.FontWeight.bold)),
            ],
          ),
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
      padding: const pw.EdgeInsets.all(4),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: visibleRows,
      ),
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

    final children = <pw.Widget>[];

    for (final entry in elements.entries) {
      final key = entry.key;
      final el = entry.value;
      if (el is! Map<String, dynamic>) continue;

      final isVisible =
          (el['visible'] as bool?) ?? (el['isVisible'] as bool?) ?? true;
      if (!isVisible) continue;

      // Support both 0..100 percentage (`x`/`y`) and 0..1 normalized (`xPercent`/`yPercent`)
      double xFrac = (el['xPercent'] as num?)?.toDouble() ??
          (((el['x'] as num?)?.toDouble() ?? 50.0) / 100.0);
      double yFrac = (el['yPercent'] as num?)?.toDouble() ??
          (((el['y'] as num?)?.toDouble() ?? 50.0) / 100.0);
      xFrac = xFrac.clamp(0.02, 0.92);
      yFrac = yFrac.clamp(0.02, 0.90);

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
        final qrSize = (cellHeight * 0.34).clamp(22.0, 42.0);
        final qrData =
            'http://login.hotspot/?user=${voucher.username}&pass=${voucher.password}';
        children.add(
          pw.Positioned(
            left: (xFrac * (cellWidth - qrSize)).clamp(2.0, cellWidth - qrSize - 2),
            top: (yFrac * (cellHeight - qrSize)).clamp(2.0, cellHeight - qrSize - 2),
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
          text = '${voucher.price.toStringAsFixed(0)} YER';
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
      }

      if (text.isEmpty) continue;

      pw.Widget textWidget = pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: (fontSize * 0.72).clamp(5.5, 18.0),
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontStyle: isItalic ? pw.FontStyle.italic : pw.FontStyle.normal,
          font: isMonospace ? pw.Font.courier() : null,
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
        pw.Positioned(
          left: (xFrac * (cellWidth - 20)).clamp(2.0, cellWidth - 18),
          top: (yFrac * (cellHeight - 14)).clamp(2.0, cellHeight - 12),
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
      child: pw.Stack(children: children),
    );
  }

  /// Generate Single Thermal Receipt PDF (58mm or 80mm format)
  static Future<Uint8List> generateThermalReceiptPdf({
    required VoucherCardData voucher,
    String networkName = 'MikroManager Pro',
    bool is80mm = false,
    VoucherTemplatesTableData? template,
  }) async {
    await ensureFontsLoaded();
    final theme = _resolveTheme();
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
                headerText,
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
                  pw.Text('Profile: ${voucher.profile}',
                      style: const pw.TextStyle(fontSize: 9)),
                  pw.Text('${voucher.price.toStringAsFixed(0)} YER',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold, fontSize: 9)),
                ],
              ),
              if (voucher.validity != null) ...[
                pw.SizedBox(height: 2),
                pw.Text('Validity: ${voucher.validity}',
                    style: const pw.TextStyle(fontSize: 8)),
              ],
              if (voucher.serialNumber != null &&
                  voucher.serialNumber!.isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text('SN: ${voucher.serialNumber}',
                    style: const pw.TextStyle(fontSize: 8)),
              ],
              pw.SizedBox(height: 6),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: qrData,
                width: 44,
                height: 44,
              ),
              pw.SizedBox(height: 6),
              pw.Text('Code / Voucher:',
                  style: const pw.TextStyle(fontSize: 8)),
              pw.Text(voucher.username,
                  style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold, fontSize: 13)),
              if (voucher.password != voucher.username &&
                  voucher.password.isNotEmpty)
                pw.Text('Pass: ${voucher.password}',
                    style: const pw.TextStyle(fontSize: 9)),
              pw.Divider(thickness: 0.5),
              pw.Text(
                footerText,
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

    return await pdf.save();
  }
}
