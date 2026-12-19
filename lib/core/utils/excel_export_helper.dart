import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../database/app_database.dart';
import '../../features/reports/data/reports_repository.dart';
import 'mikrotik_date_parser.dart';
import 'pdf_generator_helper.dart';

/// Multi-sheet RTL Excel (`.xlsx`) workbook builder and native file sharer
/// for financial/usage reports and generated voucher batches.
class ExcelExportHelper {
  /// Builds an Excel `.xlsx` workbook for the selected report period containing:
  /// 1) Summary sheet  2) Profiles breakdown  3) Access Points breakdown
  /// 4) Card usage details  5) Recorded cash payments
  static Uint8List buildPeriodReportWorkbookBytes({
    required PeriodUsageReport periodReport,
    required String periodTitle,
    List<PaymentsTableData> payments = const [],
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();

    // Sheet 1: Summary
    final summary = excel['ملخص_التقرير'];
    summary.isRTL = true;
    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#0F766E'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    );

    void styleRow(Sheet sheet, int rowIndex, int colCount) {
      for (int c = 0; c < colCount; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(
                columnIndex: c, rowIndex: rowIndex))
            .cellStyle = headerStyle;
      }
    }

    summary.appendRow([TextCellValue('البند'), TextCellValue('القيمة')]);
    styleRow(summary, 0, 2);
    summary.appendRow([TextCellValue('الفترة'), TextCellValue(periodTitle)]);
    summary.appendRow([
      TextCellValue('تاريخ التصدير'),
      TextCellValue(DateFormat('yyyy/MM/dd HH:mm').format(DateTime.now())),
    ]);
    summary.appendRow([
      TextCellValue('عدد الكروت المستخدمة'),
      IntCellValue(periodReport.totalCardsUsed),
    ]);
    summary.appendRow([
      TextCellValue('إجمالي المبيعات (ر.ي)'),
      DoubleCellValue(double.parse(periodReport.totalRevenue.toStringAsFixed(2))),
    ]);
    summary.appendRow([
      TextCellValue('إجمالي السحب / الاستهلاك'),
      TextCellValue(periodReport.formattedTotalGb),
    ]);
    final totalPayments = payments.fold<double>(0.0, (a, p) => a + p.amount);
    summary.appendRow([
      TextCellValue('إجمالي التحصيل النقدي المسجل (ر.ي)'),
      DoubleCellValue(double.parse(totalPayments.toStringAsFixed(2))),
    ]);

    // Sheet 2: Profiles breakdown
    final profSheet = excel['المبيعات_حسب_الباقة'];
    profSheet.isRTL = true;
    profSheet.appendRow([
      TextCellValue('الباقة'),
      TextCellValue('عدد الكروت'),
      TextCellValue('الإجمالي (ر.ي)'),
      TextCellValue('البيانات المسجلة'),
    ]);
    styleRow(profSheet, 0, 4);

    final Map<String, ({int count, double sales, int bytes})> byProfile = {};
    for (final item in periodReport.items) {
      final cur = byProfile[item.profile] ?? (count: 0, sales: 0.0, bytes: 0);
      byProfile[item.profile] = (
        count: cur.count + 1,
        sales: cur.sales + item.price,
        bytes: cur.bytes + item.totalBytes,
      );
    }
    final sortedProfiles = byProfile.entries.toList()
      ..sort((a, b) => b.value.sales.compareTo(a.value.sales));
    for (final e in sortedProfiles) {
      profSheet.appendRow([
        TextCellValue(e.key),
        IntCellValue(e.value.count),
        DoubleCellValue(double.parse(e.value.sales.toStringAsFixed(2))),
        TextCellValue(MikrotikDateParser.formatGigabytes(e.value.bytes)),
      ]);
    }

    // Sheet 3: Access Points breakdown
    final apSheet = excel['نقاط_البث'];
    apSheet.isRTL = true;
    apSheet.appendRow([
      TextCellValue('نقطة البث'),
      TextCellValue('عدد الكروت'),
      TextCellValue('المبيعات (ر.ي)'),
      TextCellValue('الاستهلاك'),
    ]);
    styleRow(apSheet, 0, 4);
    for (final ap in periodReport.byAccessPoint) {
      apSheet.appendRow([
        TextCellValue(ap.apName),
        IntCellValue(ap.cardsCount),
        DoubleCellValue(double.parse(ap.totalSales.toStringAsFixed(2))),
        TextCellValue(ap.formattedGb),
      ]);
    }

    // Sheet 4: Detailed Cards
    final cardsSheet = excel['تفاصيل_البطاقات'];
    cardsSheet.isRTL = true;
    cardsSheet.appendRow([
      TextCellValue('الكرت'),
      TextCellValue('الباقة'),
      TextCellValue('النظام'),
      TextCellValue('التاريخ'),
      TextCellValue('السعر (ر.ي)'),
      TextCellValue('الاستهلاك'),
      TextCellValue('المدة'),
      TextCellValue('نقطة البث'),
      TextCellValue('MAC'),
    ]);
    styleRow(cardsSheet, 0, 9);

    final dateFmt = DateFormat('yyyy/MM/dd HH:mm');
    for (final item in periodReport.items) {
      cardsSheet.appendRow([
        TextCellValue(item.cardName),
        TextCellValue(item.profile),
        TextCellValue(
            item.cardType == 'usermanager' ? 'User Manager' : 'Hotspot'),
        TextCellValue(dateFmt.format(item.usedAt)),
        DoubleCellValue(double.parse(item.price.toStringAsFixed(2))),
        TextCellValue(item.formattedGb),
        TextCellValue(item.uptimeText ?? '-'),
        TextCellValue(item.apName),
        TextCellValue(item.userMac ?? '-'),
      ]);
    }

    // Sheet 5: Payments
    if (payments.isNotEmpty) {
      final paySheet = excel['التحصيل_النقدي'];
      paySheet.isRTL = true;
      paySheet.appendRow([
        TextCellValue('التاريخ'),
        TextCellValue('المبلغ (ر.ي)'),
        TextCellValue('ملاحظة'),
      ]);
      styleRow(paySheet, 0, 3);
      for (final p in payments) {
        paySheet.appendRow([
          TextCellValue(dateFmt.format(p.receivedAt)),
          DoubleCellValue(double.parse(p.amount.toStringAsFixed(2))),
          TextCellValue(p.note ?? '-'),
        ]);
      }
    }

    if (defaultSheet != null &&
        defaultSheet != 'ملخص_التقرير' &&
        excel.tables.containsKey(defaultSheet)) {
      excel.delete(defaultSheet);
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const []);
  }

  /// Builds an Excel `.xlsx` file for a generated voucher batch (ready for resellers/accounting).
  static Uint8List buildVoucherBatchWorkbookBytes({
    required List<VoucherCardData> vouchers,
    String? networkName,
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    final sheet = excel['دفعة_الكروت'];
    sheet.isRTL = true;

    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#0F766E'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    );

    sheet.appendRow([
      TextCellValue('#'),
      TextCellValue('الرقم التسلسلي'),
      TextCellValue('اسم المستخدم'),
      TextCellValue('كلمة المرور'),
      TextCellValue('الباقة'),
      TextCellValue('السعر (ر.ي)'),
      TextCellValue('الشبكة'),
    ]);
    for (int c = 0; c < 7; c++) {
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
          .cellStyle = headerStyle;
    }

    for (int i = 0; i < vouchers.length; i++) {
      final v = vouchers[i];
      sheet.appendRow([
        IntCellValue(i + 1),
        TextCellValue(v.serialNumber ?? '-'),
        TextCellValue(v.username),
        TextCellValue(v.password),
        TextCellValue(v.profile),
        DoubleCellValue(double.parse(v.price.toStringAsFixed(2))),
        TextCellValue(v.networkName ?? networkName ?? 'MikroManager Pro'),
      ]);
    }

    if (defaultSheet != null &&
        defaultSheet != 'دفعة_الكروت' &&
        excel.tables.containsKey(defaultSheet)) {
      excel.delete(defaultSheet);
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const []);
  }

  /// Shares any in-memory file (`.xlsx`, `.png`, `.pdf`) via native OS share sheet
  /// across Android, Web, and Desktop.
  static Future<void> shareBytesFile({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? subject,
    String? text,
  }) async {
    final xFile = XFile.fromData(
      bytes,
      name: fileName,
      mimeType: mimeType,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [xFile],
        subject: subject,
        text: text,
      ),
    );
  }
}
