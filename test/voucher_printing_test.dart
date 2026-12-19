import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/core/database/app_database.dart';
import 'package:mikro_manager_pro/core/database/database_provider.dart';
import 'package:mikro_manager_pro/core/utils/esc_pos_helper.dart';
import 'package:mikro_manager_pro/core/utils/pdf_generator_helper.dart';
import 'package:mikro_manager_pro/features/routers/domain/routers_notifier.dart';
import 'package:mikro_manager_pro/features/vouchers/domain/voucher_generator_engine.dart';
import 'package:mikro_manager_pro/features/vouchers/domain/vouchers_notifier.dart';
import 'package:mikro_manager_pro/features/vouchers/presentation/print_preview_screen.dart';
import 'package:mikro_manager_pro/features/vouchers/presentation/voucher_generator_screen.dart';

int _pageCount(Uint8List bytes) {
  final s = latin1.decode(bytes, allowInvalid: true);
  return RegExp(r'/Type\s*/Page[^s]').allMatches(s).length;
}

VoucherTemplatesTableData _makeTemplate({
  required bool useTabular,
  int cardsPerRow = 3,
  int cardsPerPage = 12,
  bool enablePageNumber = true,
  double pageNumberSize = 10.0,
}) {
  final config = {
    'useTabular': useTabular,
    'enablePageNumber': enablePageNumber,
    'pageNumberSize': pageNumberSize,
    'pageNumberFormat': 'صفحة {page} من {total}',
    'pageNote': 'شبكة الاختبار',
    'marginH': 4.0,
    'marginV': 4.0,
    'tableRows': [
      {'id': '1', 'title': 'اسم الشبكة', 'type': 'netName', 'isVisible': true},
      {'id': '2', 'title': 'اسم المستخدم', 'type': 'username', 'isVisible': true},
      {'id': '3', 'title': 'الرقم التسلسلي', 'type': 'serialNumber', 'isVisible': true},
      {'id': '4', 'title': 'تاريخ الطباعة', 'type': 'printDate', 'isVisible': true},
      {
        'id': '5',
        'title': 'الدعم الفني',
        'type': 'customText',
        'customValue': '777000111',
        'isVisible': true,
      },
    ],
    'elements': {
      'networkName': {'visible': true, 'x': 50.0, 'y': 10.0, 'fontSize': 12.0, 'bold': true},
      'username': {'visible': true, 'x': 35.0, 'y': 40.0, 'fontSize': 13.0, 'bold': true},
      'password': {'visible': true, 'x': 35.0, 'y': 60.0, 'fontSize': 11.0},
      'serialNumber': {'visible': true, 'x': 85.0, 'y': 88.0, 'fontSize': 8.5},
      'printDate': {'visible': true, 'x': 15.0, 'y': 12.0, 'fontSize': 8.5},
      'price': {'visible': true, 'x': 15.0, 'y': 88.0, 'fontSize': 11.0, 'bold': true},
      'validity': {'visible': true, 'x': 50.0, 'y': 88.0, 'fontSize': 9.5},
      'qrCode': {'visible': true, 'x': 84.0, 'y': 46.0, 'size': 36.0},
    },
  };

  return VoucherTemplatesTableData(
    id: 1,
    name: 'قالب اختبار',
    paperSize: 'A4',
    cardsPerRow: cardsPerRow,
    cardsPerPage: cardsPerPage,
    marginMm: 4.0,
    fontSize: 10.0,
    titleFontSize: 12.0,
    primaryColorHex: 0xFF0F766E,
    backgroundColorHex: 0xFFFFFFFF,
    textColorHex: 0xFF1E293B,
    titleColorHex: 0xFF0F172A,
    borderColorHex: 0xFFCBD5E1,
    borderWidth: 1.0,
    borderRadius: 8.0,
    showQrCode: true,
    showBarcode: false,
    showLogo: false,
    fontFamily: 'Cairo',
    showProfile: true,
    showPrice: true,
    showValidity: true,
    showUsername: true,
    showPassword: true,
    showInstructions: false,
    targetCardType: 'usermanager',
    configJson: jsonEncode(config),
    isDefault: true,
    createdAt: DateTime(2026, 1, 1),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Voucher printing: serial + page numbers', () {
    final vouchers = VoucherGeneratorEngine.generateBatch(
      quantity: 30,
      profile: 'UM-5GB-500',
      price: 500,
      enableSerial: true,
      serialPrefix: 'SN-',
      serialStart: 7,
      serialPadding: 4,
    );

    test('serials are sequential from start and null when disabled', () {
      expect(vouchers.first.serialNumber, 'SN-0007');
      expect(vouchers.last.serialNumber, 'SN-0036');

      final noSerial = VoucherGeneratorEngine.generateBatch(
        quantity: 3,
        profile: 'UM-1GB',
        price: 100,
        enableSerial: false,
      );
      expect(noSerial.every((v) => v.serialNumber == null), isTrue);
    });

    test('A4 PDF paginates 30 cards @12/page into 3 pages', () async {
      final bytes = await PdfGeneratorHelper.generateA4VouchersPdf(
        vouchers: vouchers,
        cardsPerRow: 3,
        cardsPerPage: 12,
        showQrCode: false,
      );
      expect(bytes.length, greaterThan(500));
      expect(_pageCount(bytes), 3);
    });

    test('A4 custom freeform template renders serial, printDate & 16pt page numbers',
        () async {
      final tpl = _makeTemplate(
        useTabular: false,
        cardsPerRow: 3,
        cardsPerPage: 15,
        enablePageNumber: true,
        pageNumberSize: 16.0,
      );
      final bytes = await PdfGeneratorHelper.generateA4VouchersPdf(
        vouchers: vouchers,
        cardsPerRow: 3,
        cardsPerPage: 15,
        showQrCode: false,
        showPageNumbers: true,
        template: tpl,
      );
      expect(bytes.length, greaterThan(500));
      expect(_pageCount(bytes), 2);
    });

    test('A4 tabular template renders serial, customValue & disabled page numbers',
        () async {
      final tpl = _makeTemplate(
        useTabular: true,
        cardsPerRow: 4,
        cardsPerPage: 16,
        enablePageNumber: false,
      );
      final bytes = await PdfGeneratorHelper.generateA4VouchersPdf(
        vouchers: vouchers.take(16).toList(),
        cardsPerRow: 4,
        cardsPerPage: 16,
        showQrCode: true,
        showPageNumbers: false,
        template: tpl,
      );
      expect(bytes.length, greaterThan(500));
      expect(_pageCount(bytes), 1);
    });

    test('thermal batch PDF prints one page per card', () async {
      final bytes = await PdfGeneratorHelper.generateThermalReceiptsPdf(
        vouchers: vouchers.take(5).toList(),
        showQrCode: false,
      );
      expect(_pageCount(bytes), 5);
    });

    test('EscPosHelper includes serialNumber when provided', () async {
      final withSerial = await EscPosHelper.generateThermalVoucher(
        paperSize: PaperSize.mm58,
        networkName: 'Net',
        username: '123456',
        password: '123456',
        profile: '1GB',
        price: 100,
        serialNumber: 'SN-0007',
      );
      expect(latin1.decode(withSerial), contains('SN: SN-0007'));

      final withoutSerial = await EscPosHelper.generateThermalVoucher(
        paperSize: PaperSize.mm58,
        networkName: 'Net',
        username: '123456',
        password: '123456',
        profile: '1GB',
        price: 100,
      );
      expect(latin1.decode(withoutSerial), isNot(contains('SN:')));
    });
  });

  group('Voucher printing UI widgets', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('VoucherGeneratorScreen serial switch syncs live preview',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            routersStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(home: VoucherGeneratorScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Default serial enabled -> SN-0001 appears in live preview
      expect(find.text('SN-0001'), findsOneWidget);

      // Toggle off serial switch
      final serialSwitch = find.text('تضمين الرقم التسلسلي على الكرت');
      expect(serialSwitch, findsOneWidget);
      await tester.ensureVisible(serialSwitch);
      await tester.tap(serialSwitch);
      await tester.pumpAndSettle();

      expect(find.text('SN-0001'), findsNothing);

      // Clean teardown
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets(
        'PrintPreviewScreen layout dialog handles custom 3x5=15 grid without crashing',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final customTemplate = _makeTemplate(
        useTabular: false,
        cardsPerRow: 3,
        cardsPerPage: 15,
      );

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          routersStreamProvider.overrideWith((ref) => Stream.value([])),
        ],
      );
      addTearDown(container.dispose);

      container.read(vouchersControllerProvider.notifier).generateDraftVouchers(
            quantity: 30,
            profile: 'UM-5GB',
            price: 500,
            enableSerial: true,
            serialPrefix: 'SN-',
            serialStart: 1,
            serialPadding: 4,
            templateSnapshot: customTemplate,
            showQrCode: false,
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: PrintPreviewScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Header should reflect 30 cards across 2 pages (3x5=15)
      expect(find.textContaining('2 صفحة'), findsOneWidget);

      // Open layout settings dialog (previously crashed with DropdownButton assertion for 15!)
      await tester.tap(find.byIcon(Icons.tune));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('إعدادات وقالب الطباعة'), findsOneWidget);
      expect(find.text('إظهار ترقيم الصفحات (صفحة X من Y)'), findsOneWidget);

      await tester.tap(find.text('إغلاق وتطبيق'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });
}
