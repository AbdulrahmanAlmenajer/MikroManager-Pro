import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:drift/drift.dart' as drift;
import '../../../core/constants/app_colors.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/local_file_helper.dart';
import '../../hotspot/domain/hotspot_notifier.dart';
import '../../routers/domain/routers_notifier.dart';
import '../../userman/domain/userman_notifier.dart';
import '../domain/unified_card_model.dart';
import '../domain/voucher_generator_engine.dart';
import '../domain/vouchers_notifier.dart';

class TabularCardRow {
  final String id;
  String title;
  String type; // netName, username, password, validity, price, printDate, serialNumber, customText
  String? customValue;
  bool isVisible;

  TabularCardRow({
    required this.id,
    required this.title,
    required this.type,
    this.customValue,
    this.isVisible = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        if (customValue != null) 'customValue': customValue,
        'isVisible': isVisible,
      };

  factory TabularCardRow.fromJson(Map<String, dynamic> json) => TabularCardRow(
        id: json['id'] as String? ?? UniqueKey().toString(),
        title: json['title'] as String? ?? '',
        type: json['type'] as String? ?? 'username',
        customValue: json['customValue'] as String?,
        isVisible: json['isVisible'] as bool? ?? true,
      );
}

class VoucherGeneratorScreen extends ConsumerStatefulWidget {
  final bool initialIsUserManager;
  final String? initialProfile;

  const VoucherGeneratorScreen({
    super.key,
    this.initialIsUserManager = false,
    this.initialProfile,
  });

  @override
  ConsumerState<VoucherGeneratorScreen> createState() =>
      _VoucherGeneratorScreenState();
}

class _VoucherGeneratorScreenState extends ConsumerState<VoucherGeneratorScreen>
    with SingleTickerProviderStateMixin {
  late TabController _mainTabController;

  // System & Profiles
  late bool _isUserManager;
  String _selectedUmProfile = '';
  String _selectedHsProfile = '';

  // Generator Basic Controls
  final _quantityCtrl = TextEditingController(text: '20');
  final _prefixCtrl = TextEditingController(text: '');
  final _priceCtrl = TextEditingController(text: '500');
  final _netNameCtrl = TextEditingController(text: 'MikroManager Hotspot');
  final _validityCtrl = TextEditingController(text: '1 شهر');
  final _dataLimitCtrl = TextEditingController(text: '10 GB');

  // Serial Number controls
  bool _enableSerial = true;
  final _serialPrefixCtrl = TextEditingController(text: 'SN-');
  final _serialStartCtrl = TextEditingController(text: '1');
  int _serialPadding = 4;

  int _codeLength = 6;
  int _passwordLength = 4;
  VoucherCodeType _codeType = VoucherCodeType.numeric;
  bool _excludeConfusingChars = true;
  CredentialMode _credentialMode = CredentialMode.identical;

  // Template State & Selection
  VoucherTemplatesTableData? _selectedTemplate;
  final _templateNameCtrl = TextEditingController(text: 'قالب كروت جديد');
  String? _bgImagePath;
  bool _showQr = true;

  // Group A: Page Data
  int _columnsCount = 3;
  int _rowsCount = 4;
  bool _autoFitA4 = true;
  double _marginH = 4.0; // mm
  double _marginV = 4.0; // mm
  final _pageNoteCtrl = TextEditingController();
  bool _enablePageNumber = true;
  double _pageNumberSize = 8.0;
  String _pageNumberFormat = 'صفحة {page} من {total}';
  final _pageNumberFormatCtrl =
      TextEditingController(text: 'صفحة {page} من {total}');

  // Group B: Card Specs
  double _borderWidth = 1.2;
  Color _borderColor = const Color(0xFFCBD5E1);
  double _borderRadius = 10.0;
  bool _useTabularLayout = false;
  late List<TabularCardRow> _tableRows;

  // Group C: Card Elements
  String _selectedElementKey = 'username';
  double _movementStepMm = 1.0;

  // Elements Configuration map (key -> attributes)
  late Map<String, Map<String, dynamic>> _elementsConfig;

  @override
  void initState() {
    super.initState();
    _isUserManager = widget.initialIsUserManager;
    if (widget.initialProfile != null && widget.initialProfile!.isNotEmpty) {
      if (_isUserManager) {
        _selectedUmProfile = widget.initialProfile!;
      } else {
        _selectedHsProfile = widget.initialProfile!;
      }
    }
    _mainTabController = TabController(length: 2, vsync: this);

    _initDefaultTableRows();
    _initDefaultElementsConfig();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initSuggestedSerial();
    });
  }

  void _initDefaultTableRows() {
    _tableRows = [
      TabularCardRow(id: '1', title: 'اسم الشبكة', type: 'netName'),
      TabularCardRow(id: '2', title: 'اسم المستخدم', type: 'username'),
      TabularCardRow(id: '3', title: 'كلمة المرور', type: 'password'),
      TabularCardRow(id: '4', title: 'الصلاحية', type: 'validity'),
      TabularCardRow(id: '5', title: 'السعر', type: 'price'),
      TabularCardRow(id: '6', title: 'الرقم التسلسلي', type: 'serialNumber'),
    ];
  }

  void _initDefaultElementsConfig() {
    _elementsConfig = {
      'username': {
        'label': 'اسم المستخدم',
        'visible': true,
        'x': 34.0,
        'y': 38.0,
        'fontSize': 13.0,
        'bold': true,
        'italic': false,
        'color': 0xFF0F172A,
      },
      'password': {
        'label': 'كلمة المرور',
        'visible': true,
        'x': 34.0,
        'y': 60.0,
        'fontSize': 11.0,
        'bold': false,
        'italic': false,
        'color': 0xFF334155,
      },
      'qrCode': {
        'label': 'الباركود / QR',
        'visible': true,
        'x': 84.0,
        'y': 46.0,
        'size': 36.0,
      },
      'networkName': {
        'label': 'اسم الشبكة',
        'visible': true,
        'x': 50.0,
        'y': 10.0,
        'fontSize': 12.0,
        'bold': true,
        'italic': false,
        'color': 0xFF0F766E,
      },
      'price': {
        'label': 'السعر',
        'visible': true,
        'x': 14.0,
        'y': 88.0,
        'fontSize': 11.0,
        'bold': true,
        'italic': false,
        'color': 0xFF0D7A5F,
      },
      'validity': {
        'label': 'الصلاحية',
        'visible': true,
        'x': 50.0,
        'y': 88.0,
        'fontSize': 9.5,
        'bold': false,
        'italic': false,
        'color': 0xFF64748B,
      },
      'printDate': {
        'label': 'تاريخ الطبعة',
        'visible': false,
        'x': 14.0,
        'y': 12.0,
        'fontSize': 8.5,
        'bold': false,
        'italic': false,
        'color': 0xFF94A3B8,
      },
      'serialNumber': {
        'label': 'الرقم التسلسلي',
        'visible': true,
        'x': 86.0,
        'y': 88.0,
        'fontSize': 8.5,
        'bold': false,
        'italic': false,
        'color': 0xFF64748B,
      },
    };
  }

  String _previewSerialSample() {
    final start = int.tryParse(_serialStartCtrl.text.trim()) ?? 1;
    final safeStart = start < 0 ? 1 : start;
    return '${_serialPrefixCtrl.text}${safeStart.toString().padLeft(_serialPadding, '0')}';
  }

  void _setSerialEnabled(bool enabled) {
    setState(() {
      _enableSerial = enabled;
      _elementsConfig['serialNumber']?['visible'] = enabled;
      for (final row in _tableRows) {
        if (row.type == 'serialNumber') {
          row.isVisible = enabled;
        }
      }
    });
  }

  Future<void> _initSuggestedSerial() async {
    final activeRouter = ref.read(routersControllerProvider).activeRouter;
    if (activeRouter != null) {
      final repo = ref.read(vouchersRepositoryProvider);
      final lastSerial = await repo.getLastSerialEnd(activeRouter.id);
      if (lastSerial != null && mounted) {
        setState(() {
          _serialStartCtrl.text = (lastSerial + 1).toString();
        });
      }
    }
  }

  @override
  void dispose() {
    _mainTabController.dispose();
    _quantityCtrl.dispose();
    _prefixCtrl.dispose();
    _priceCtrl.dispose();
    _netNameCtrl.dispose();
    _validityCtrl.dispose();
    _dataLimitCtrl.dispose();
    _serialPrefixCtrl.dispose();
    _serialStartCtrl.dispose();
    _templateNameCtrl.dispose();
    _pageNoteCtrl.dispose();
    _pageNumberFormatCtrl.dispose();
    super.dispose();
  }

  void _applyTemplate(VoucherTemplatesTableData t) {
    setState(() {
      _selectedTemplate = t;
      _templateNameCtrl.text = t.name;
      _columnsCount = t.cardsPerRow.clamp(1, 8);
      _rowsCount = (t.cardsPerPage / _columnsCount).ceil().clamp(1, 30);
      _marginH = t.marginMm;
      _marginV = t.marginMm;
      _borderWidth = t.borderWidth;
      _borderRadius = t.borderRadius;
      _borderColor = Color(t.borderColorHex);
      _bgImagePath = t.logoPath;
      _showQr = t.showQrCode;
      if (t.headerText != null && t.headerText!.trim().isNotEmpty) {
        _netNameCtrl.text = t.headerText!;
      }

      if (t.configJson != null && t.configJson!.isNotEmpty) {
        try {
          final decoded = jsonDecode(t.configJson!) as Map<String, dynamic>;
          if (decoded['useTabular'] != null) {
            _useTabularLayout = decoded['useTabular'] as bool;
          }
          if (decoded['autoFitA4'] is bool) {
            _autoFitA4 = decoded['autoFitA4'] as bool;
          }
          if (decoded['marginH'] is num) {
            _marginH = (decoded['marginH'] as num).toDouble();
          }
          if (decoded['marginV'] is num) {
            _marginV = (decoded['marginV'] as num).toDouble();
          }
          if (decoded['pageNote'] is String) {
            _pageNoteCtrl.text = decoded['pageNote'] as String;
          }
          if (decoded['enablePageNumber'] is bool) {
            _enablePageNumber = decoded['enablePageNumber'] as bool;
          }
          if (decoded['pageNumberSize'] is num) {
            _pageNumberSize = (decoded['pageNumberSize'] as num).toDouble();
          }
          if (decoded['pageNumberFormat'] is String) {
            _pageNumberFormat = decoded['pageNumberFormat'] as String;
            _pageNumberFormatCtrl.text = _pageNumberFormat;
          }
          if (decoded['enableSerial'] is bool) {
            _enableSerial = decoded['enableSerial'] as bool;
          }
          if (decoded['serialPrefix'] is String) {
            _serialPrefixCtrl.text = decoded['serialPrefix'] as String;
          }
          if (decoded['serialPadding'] is int) {
            _serialPadding = (decoded['serialPadding'] as int).clamp(1, 8);
          }
          if (decoded['showQr'] is bool) {
            _showQr = decoded['showQr'] as bool;
          }
          if (decoded['tableRows'] is List) {
            _tableRows = (decoded['tableRows'] as List)
                .map((e) => TabularCardRow.fromJson(e as Map<String, dynamic>))
                .toList();
          }
          if (decoded['elements'] is Map) {
            final elMap = decoded['elements'] as Map<String, dynamic>;
            elMap.forEach((k, v) {
              if (_elementsConfig.containsKey(k) && v is Map) {
                _elementsConfig[k]!.addAll(Map<String, dynamic>.from(v));
              }
            });
          }
        } catch (_) {}
      }
      _elementsConfig['qrCode']?['visible'] = _showQr;
      _elementsConfig['serialNumber']?['visible'] = _enableSerial;
    });
  }

  Map<String, dynamic> _buildConfigMap() => {
        'useTabular': _useTabularLayout,
        'tableRows': _tableRows.map((r) => r.toJson()).toList(),
        'elements': _elementsConfig,
        'pageNote': _pageNoteCtrl.text,
        'autoFitA4': _autoFitA4,
        'marginH': _marginH,
        'marginV': _marginV,
        'enablePageNumber': _enablePageNumber,
        'pageNumberSize': _pageNumberSize,
        'pageNumberFormat': _pageNumberFormat,
        'enableSerial': _enableSerial,
        'serialPrefix': _serialPrefixCtrl.text,
        'serialPadding': _serialPadding,
        'showQr': _showQr,
      };

  VoucherTemplatesTableData _buildTemplateSnapshot() {
    final name = _templateNameCtrl.text.trim().isEmpty
        ? 'قالب ${_isUserManager ? "User Manager" : "Hotspot"}'
        : _templateNameCtrl.text.trim();
    return VoucherTemplatesTableData(
      id: _selectedTemplate?.id ?? 0,
      name: name,
      paperSize: 'A4',
      cardsPerRow: _columnsCount,
      cardsPerPage: _columnsCount * _rowsCount,
      cardWidthMm: null,
      cardHeightMm: null,
      marginMm: _marginH,
      fontSize: 10.0,
      titleFontSize: 12.0,
      primaryColorHex: 0xFF0F766E,
      backgroundColorHex: 0xFFFFFFFF,
      textColorHex: 0xFF1E293B,
      titleColorHex: 0xFF0F172A,
      borderColorHex: _borderColor.toARGB32(),
      borderWidth: _borderWidth,
      borderRadius: _borderRadius,
      showQrCode: _showQr,
      showBarcode: false,
      showLogo: false,
      logoPath: _bgImagePath,
      headerText: _netNameCtrl.text,
      footerText: null,
      fontFamily: 'Cairo',
      showProfile: true,
      showPrice: _elementsConfig['price']?['visible'] as bool? ?? true,
      showValidity: _elementsConfig['validity']?['visible'] as bool? ?? true,
      showUsername: _elementsConfig['username']?['visible'] as bool? ?? true,
      showPassword: _elementsConfig['password']?['visible'] as bool? ?? true,
      showInstructions: false,
      instructionsText: null,
      contactPhone: null,
      customText: _pageNoteCtrl.text.trim().isEmpty ? null : _pageNoteCtrl.text.trim(),
      targetCardType: _isUserManager ? 'usermanager' : 'hotspot',
      configJson: jsonEncode(_buildConfigMap()),
      isDefault: false,
      createdAt: _selectedTemplate?.createdAt ?? DateTime.now(),
    );
  }

  Future<void> _saveCurrentTemplate() async {
    final db = ref.read(databaseProvider);
    final name = _templateNameCtrl.text.trim().isEmpty
        ? 'قالب ${_isUserManager ? "User Manager" : "Hotspot"}'
        : _templateNameCtrl.text.trim();

    final config = _buildConfigMap();

    final companion = VoucherTemplatesTableCompanion(
      name: drift.Value(name),
      paperSize: const drift.Value('A4'),
      cardsPerRow: drift.Value(_columnsCount),
      cardsPerPage: drift.Value(_columnsCount * _rowsCount),
      marginMm: drift.Value(_marginH),
      borderWidth: drift.Value(_borderWidth),
      borderRadius: drift.Value(_borderRadius),
      borderColorHex: drift.Value(_borderColor.toARGB32()),
      showQrCode: drift.Value(_showQr),
      logoPath: drift.Value(_bgImagePath),
      configJson: drift.Value(jsonEncode(config)),
      headerText: drift.Value(_netNameCtrl.text),
      targetCardType: drift.Value(_isUserManager ? 'usermanager' : 'hotspot'),
    );

    if (_selectedTemplate != null && _selectedTemplate!.id > 0) {
      await (db.update(db.voucherTemplatesTable)
            ..where((t) => t.id.equals(_selectedTemplate!.id)))
          .write(companion);
      final updated = await (db.select(db.voucherTemplatesTable)
            ..where((t) => t.id.equals(_selectedTemplate!.id)))
          .getSingleOrNull();
      if (updated != null && mounted) {
        setState(() => _selectedTemplate = updated);
      }
    } else {
      final newId = await db.into(db.voucherTemplatesTable).insert(companion);
      final inserted = await (db.select(db.voucherTemplatesTable)
            ..where((t) => t.id.equals(newId)))
          .getSingleOrNull();
      if (inserted != null && mounted) {
        setState(() => _selectedTemplate = inserted);
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم حفظ قالب تصميم الكرت بنجاح!'),
          backgroundColor: AppColors.addGreen,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _deleteCurrentTemplate() async {
    if (_selectedTemplate == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف القالب'),
        content: Text('هل أنت متأكد من حذف القالب "${_selectedTemplate!.name}"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.deleteRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final db = ref.read(databaseProvider);
      await (db.delete(db.voucherTemplatesTable)
            ..where((t) => t.id.equals(_selectedTemplate!.id)))
          .go();
      setState(() {
        _selectedTemplate = null;
        _templateNameCtrl.text = 'قالب جديد';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حذف القالب')),
        );
      }
    }
  }

  Future<void> _handlePdfPreview() async {
    final session = ref.read(sessionControllerProvider).session;
    if (session != null && !session.canPrintVouchers) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            RouterSession.deniedMessageFor(RouterActionPermission.printCards),
          ),
          backgroundColor: AppColors.deleteRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final qty = int.tryParse(_quantityCtrl.text.trim()) ?? 0;
    if (qty < 1 || qty > 50000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال كمية صحيحة بين 1 و 50,000 كرت.'),
          backgroundColor: AppColors.deleteRed,
        ),
      );
      return;
    }

    final price = double.tryParse(_priceCtrl.text.trim()) ?? 500.0;
    final prefix = _prefixCtrl.text.trim();
    final profile = _isUserManager ? _selectedUmProfile : _selectedHsProfile;

    if (profile.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى اختيار باقة/بروفايل أولاً لتوليد الكروت.'),
          backgroundColor: AppColors.deleteRed,
        ),
      );
      return;
    }

    final includeQr =
        _showQr && (_elementsConfig['qrCode']?['visible'] as bool? ?? true);

    try {
      await ref
          .read(vouchersControllerProvider.notifier)
          .generateDraftVouchersAsync(
            quantity: qty,
            profile: profile,
            price: price,
            prefix: prefix,
            codeLength: _codeLength,
            codeType: _codeType,
            excludeConfusingChars: _excludeConfusingChars,
            credentialMode: _credentialMode,
            passwordLength: _passwordLength,
            validity: _validityCtrl.text,
            networkName: _netNameCtrl.text,
            enableSerial: _enableSerial,
            serialPrefix: _serialPrefixCtrl.text,
            serialStart: int.tryParse(_serialStartCtrl.text) ?? 1,
            serialPadding: _serialPadding,
            isUserManager: _isUserManager,
            systemType: _isUserManager
                ? CardSystemType.usermanV7
                : CardSystemType.hotspot,
            templateSnapshot: _buildTemplateSnapshot(),
            showQrCode: includeQr,
          );
      if (!mounted) return;
      await context.push('/print-preview');
      if (mounted) {
        _initSuggestedSerial();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذّر توليد الكروت: $e'),
          backgroundColor: AppColors.deleteRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hotspotState = ref.watch(hotspotControllerProvider);
    final usermanState = ref.watch(usermanControllerProvider);
    final templatesAsync = ref.watch(voucherTemplatesStreamProvider);
    final batchesAsync = ref.watch(voucherBatchesStreamProvider);
    final isGenerating = ref.watch(
      vouchersControllerProvider.select((s) => s.isGenerating),
    );
    final theme = Theme.of(context);

    // Initial Profile Sync
    if (_isUserManager) {
      if (usermanState.parsedProfiles.isNotEmpty) {
        final matched = usermanState.parsedProfiles
            .where((p) => p.name == _selectedUmProfile)
            .firstOrNull;
        final target = matched ?? usermanState.parsedProfiles.first;
        if (matched == null) {
          _selectedUmProfile = target.name;
        }
        if (_priceCtrl.text == '500' && target.price > 0) {
          _priceCtrl.text = target.price.toStringAsFixed(0);
        }
        if (_validityCtrl.text == '1 شهر' &&
            target.validity != null &&
            target.validity!.trim().isNotEmpty) {
          _validityCtrl.text = target.validity!.trim();
        }
      }
    } else {
      if (hotspotState.profiles.isNotEmpty &&
          (_selectedHsProfile.isEmpty ||
              !hotspotState.profiles.any((p) => p['name'] == _selectedHsProfile))) {
        _selectedHsProfile =
            hotspotState.profiles.first['name']?.toString() ?? 'default';
      }
    }

    final templates = templatesAsync.value ?? [];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          _isUserManager ? 'تصميم وتوليد كروت User Manager' : 'تصميم وتوليد كروت Hotspot',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        bottom: TabBar(
          controller: _mainTabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.palette_outlined), text: 'تصميم ومواصفات الكرت'),
            Tab(icon: Icon(Icons.history_rounded), text: 'سجل الدفعات المولدة'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _mainTabController,
        children: [
          // Tab 1: Design & Generator Dock
          Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 2.1 Top Bar: Template Actions & Package Linkers
                      _buildTopTemplateBar(templates),
                      const SizedBox(height: 12),

                      // Package linkers with explicit separation
                      _buildPackageLinkers(hotspotState, usermanState),
                      const SizedBox(height: 12),

                      // Batch quantity, pricing, prefix & QR controls
                      _buildBatchGeneratorCard(),
                      const SizedBox(height: 14),

                      // 2.2 Clean Accordion Expansion Cards
                      // Group A: بيانات الصفحة
                      _buildPageDataAccordion(),
                      const SizedBox(height: 10),

                      // Group B: مواصفات الكرت
                      _buildCardSpecsAccordion(),
                      const SizedBox(height: 10),

                      // Group C: عناصر الكرت
                      _buildCardElementsAccordion(),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),

              // 2.3 Sticky Live Preview Dock
              _buildStickyLivePreviewDock(isGenerating: isGenerating),
            ],
          ),

          // Tab 2: Batches History
          _buildBatchesHistoryTab(batchesAsync),
        ],
      ),
    );
  }

  // =========================================================================
  // 2.1 Top Bar & Package Linkers
  // =========================================================================

  Widget _buildTopTemplateBar(List<VoucherTemplatesTableData> templates) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? Colors.white12 : AppColors.border;
    final matchedTemplate = _selectedTemplate == null
        ? null
        : templates.where((t) => t.id == _selectedTemplate!.id).firstOrNull;
    final canDelete = matchedTemplate != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Action Buttons: حفظ القالب | جديد | حذف
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.addGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _saveCurrentTemplate,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('حفظ القالب',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF475569),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _selectedTemplate = null;
                      _templateNameCtrl.text =
                          'قالب مخصص ${DateTime.now().millisecond}';
                    });
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('جديد',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: canDelete ? _deleteCurrentTemplate : null,
                borderRadius: BorderRadius.circular(10),
                child: Opacity(
                  opacity: canDelete ? 1.0 : 0.45,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.deleteRed.withValues(alpha: 0.16)
                          : AppColors.deletePink,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.deleteRed.withValues(alpha: 0.35)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.delete_outline_rounded,
                            size: 18, color: AppColors.deleteRed),
                        SizedBox(width: 4),
                        Text('حذف',
                            style: TextStyle(
                                color: AppColors.deleteRed,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Template Selector & Editable Name
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<VoucherTemplatesTableData>(
                  isExpanded: true,
                  value: matchedTemplate,
                  decoration: InputDecoration(
                    labelText: 'القالب المحفوظ',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: templates.map((t) {
                    return DropdownMenuItem(
                      value: t,
                      child:
                          Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) _applyTemplate(val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _templateNameCtrl,
                  decoration: InputDecoration(
                    labelText: 'اسم القالب',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPackageLinkers(HotspotState hotspotState, UsermanState usermanState) {
    final theme = Theme.of(context);
    final borderColor =
        theme.brightness == Brightness.dark ? Colors.white12 : AppColors.border;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Keep User Manager primary (right side in RTL) and both choices visible on narrow screens.
          Row(
            children: [
              Expanded(
                child: _buildSystemChoice(
                  isUserManager: true,
                  label: 'يوزر مانجر',
                  icon: Icons.manage_accounts_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSystemChoice(
                  isUserManager: false,
                  label: 'هوتسبوت',
                  icon: Icons.wifi_tethering_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Distinct Package Dropdowns
          if (_isUserManager) ...[
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const ValueKey('userman-profile-dropdown'),
                    isExpanded: true,
                    value: usermanState.parsedProfiles
                            .any((p) => p.name == _selectedUmProfile)
                        ? _selectedUmProfile
                        : null,
                    hint: Text(
                      usermanState.isLoading
                          ? 'جارٍ تحميل البروفايلات...'
                          : usermanState.errorMessage != null
                              ? 'تعذر تحميل بروفايلات User Manager'
                              : 'لا توجد بروفايلات User Manager',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    decoration: InputDecoration(
                      labelText: 'ربطه مع باقة يوزرمنجر',
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: usermanState.parsedProfiles.map((p) {
                      return DropdownMenuItem(
                        value: p.name,
                        child: Text(
                          '${p.name} (${p.price.toStringAsFixed(0)} YER)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        final selected = usermanState.parsedProfiles
                            .where((p) => p.name == val)
                            .firstOrNull;
                        setState(() {
                          _selectedUmProfile = val;
                          if (selected != null) {
                            if (selected.price > 0) {
                              _priceCtrl.text =
                                  selected.price.toStringAsFixed(0);
                            }
                            if (selected.validity != null &&
                                selected.validity!.trim().isNotEmpty) {
                              _validityCtrl.text = selected.validity!.trim();
                            }
                          }
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6).withValues(alpha: 0.1),
                    shape: const CircleBorder(),
                  ),
                  icon: const Icon(Icons.refresh_rounded, color: Color(0xFF8B5CF6)),
                  tooltip: 'تحديث باقات اليوزر منجر من الراوتر',
                  onPressed: () => ref.read(usermanControllerProvider.notifier).refreshAll(),
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const ValueKey('hotspot-profile-dropdown'),
                    isExpanded: true,
                    value: hotspotState.profiles
                            .any((p) => p['name']?.toString() == _selectedHsProfile)
                        ? _selectedHsProfile
                        : null,
                    hint: Text(
                      hotspotState.isLoading
                          ? 'جارٍ تحميل البروفايلات...'
                          : hotspotState.errorMessage != null
                              ? 'تعذر تحميل بروفايلات Hotspot'
                              : 'لا توجد بروفايلات Hotspot',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    decoration: InputDecoration(
                      labelText: 'ربطه مع باقة هوتسبوت',
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: hotspotState.profiles.map((p) {
                      final name = p['name']?.toString() ?? 'default';
                      return DropdownMenuItem(
                        value: name,
                        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedHsProfile = val);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7).withValues(alpha: 0.1),
                    shape: const CircleBorder(),
                  ),
                  icon: const Icon(Icons.refresh_rounded, color: Color(0xFF0284C7)),
                  tooltip: 'تحديث باقات الهوتسبوت من الراوتر',
                  onPressed: () => ref.read(hotspotControllerProvider.notifier).refreshAll(),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSystemChoice({
    required bool isUserManager,
    required String label,
    required IconData icon,
  }) {
    final selected = _isUserManager == isUserManager;
    final color = isUserManager ? const Color(0xFF8B5CF6) : const Color(0xFF0284C7);

    return Semantics(
      key: ValueKey(isUserManager ? 'system-usermanager' : 'system-hotspot'),
      button: true,
      selected: selected,
      label: label,
      child: OutlinedButton.icon(
        onPressed: () {
          if (_isUserManager != isUserManager) {
            setState(() => _isUserManager = isUserManager);
          }
        },
        icon: Icon(icon, size: 18),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, maxLines: 1),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: selected ? Colors.white : color,
          backgroundColor: selected ? color : Colors.transparent,
          side: BorderSide(color: color.withValues(alpha: selected ? 1 : 0.5)),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _buildBatchGeneratorCard() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? Colors.white12 : AppColors.border;
    final qtyVal = int.tryParse(_quantityCtrl.text.trim()) ?? 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.addGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.confirmation_number_rounded,
                  size: 18,
                  color: AppColors.addGreen,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'بيانات الدفعة والكمية (يدعم 5000+ كرت)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('batch-quantity-field'),
            controller: _quantityCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'عدد الكروت المطلوب توليدها (1 - 50,000)',
              prefixIcon: const Icon(Icons.layers_rounded, size: 20),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [50, 200, 1000, 5000].map((preset) {
              final selected = qtyVal == preset;
              return ChoiceChip(
                label: Text('$preset كرت'),
                selected: selected,
                selectedColor: AppColors.addGreen,
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  color: selected
                      ? Colors.white
                      : theme.colorScheme.onSurface,
                ),
                onSelected: (_) {
                  setState(() {
                    _quantityCtrl.text = preset.toString();
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _priceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'السعر (ر.ي)',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _validityCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'الصلاحية الظاهرة',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _netNameCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'اسم الشبكة على الكرت',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _prefixCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'بادئة الكود',
                    hintText: 'VIP-',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 14),
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'تضمين رمز QR في البطاقة',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                qtyVal >= 1000
                    ? 'يُنصح بتعطيل QR للدفعات الكبيرة (5000+) لتسريع PDF.'
                    : 'للدخول السريع بالكاميرا — عطّله لطباعة أسرع.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
              value: _showQr,
              activeColor: AppColors.addGreen,
              onChanged: (v) {
                setState(() {
                  _showQr = v;
                  _elementsConfig['qrCode']?['visible'] = v;
                });
              },
            ),
          ),
          const Divider(height: 8),
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'استبعاد الأحرف والأرقام المتشابهة',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'تجنب (0, 1, O, I, L) لوضوح القراءة عند الطباعة والبيع',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11),
              ),
              value: _excludeConfusingChars,
              activeColor: AppColors.addGreen,
              onChanged: (v) => setState(() => _excludeConfusingChars = v),
            ),
          ),
          const Divider(height: 8),
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'تضمين الرقم التسلسلي على الكرت',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _enableSerial
                    ? 'يبدأ من: ${_previewSerialSample()} (يُحفظ في السجل والراوتر)'
                    : 'عطّلته — لن تتم إضافة رقم تسلسلي على الكروت',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
              value: _enableSerial,
              activeColor: AppColors.addGreen,
              onChanged: _setSerialEnabled,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // 2.2 Clean Accordion Expansion Cards
  // =========================================================================

  // Group A: بيانات الصفحة
  Widget _buildPageDataAccordion() {
    return _buildCustomAccordion(
      title: 'بيانات الصفحة والترقيم',
      subtitle: 'الأعمدة، الصفوف (${_columnsCount * _rowsCount} كرت)، الهوامش والترقيم',
      icon: Icons.auto_stories_rounded,
      iconColor: AppColors.primary,
      children: [
        _buildStepper(
          label: 'عدد الأعمدة (Columns)',
          value: _columnsCount,
          min: 1,
          onDecrement: () => setState(() => _columnsCount = (_columnsCount - 1).clamp(1, 8)),
          onIncrement: () => setState(() => _columnsCount = (_columnsCount + 1).clamp(1, 8)),
        ),
        const SizedBox(height: 10),
        _buildStepper(
          label: 'عدد الصفوف (Rows)',
          value: _rowsCount,
          min: 1,
          onDecrement: () => setState(() => _rowsCount = (_rowsCount - 1).clamp(1, 30)),
          onIncrement: () => setState(() => _rowsCount = (_rowsCount + 1).clamp(1, 30)),
        ),
        const SizedBox(height: 10),
        // Calculated Info Card
        Builder(builder: (context) {
          final spacingXMm = _marginH * 0.6;
          final spacingYMm = _marginV * 0.6;
          final cardW = ((200.0 - spacingXMm * (_columnsCount - 1)) / _columnsCount)
              .clamp(10.0, 200.0);
          final footerMm = _enablePageNumber ? 9.0 : 0.0;
          final cardH =
              ((280.0 - footerMm - spacingYMm * (_rowsCount - 1)) / _rowsCount)
                  .clamp(8.0, 280.0);
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border:
                  Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('إجمالي الكروت بالصفحة:',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.bold)),
                    Text(
                      '$_columnsCount × $_rowsCount = ${_columnsCount * _rowsCount} كرت',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('مقاس الكرت التقديري (A4):',
                        style: TextStyle(
                            fontSize: 11.5, color: AppColors.textSecondary)),
                    Text(
                      '${cardW.toStringAsFixed(1)} × ${cardH.toStringAsFixed(1)} مم',
                      style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 10),
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ملاءمة تلقائية لمقاس الكرت حسب A4', style: TextStyle(fontSize: 13)),
            value: _autoFitA4,
            activeColor: AppColors.addGreen,
            onChanged: (v) => setState(() => _autoFitA4 = v),
          ),
        ),
        const Divider(height: 14),
        // Margins between cards
        _buildStepper(
          label: 'الهامش الأفقي بين الكروت (مم)',
          value: _marginH,
          unit: 'مم',
          min: 0,
          onDecrement: () => setState(() => _marginH = (_marginH - 1).clamp(0, 20)),
          onIncrement: () => setState(() => _marginH = (_marginH + 1).clamp(0, 20)),
        ),
        const SizedBox(height: 8),
        _buildStepper(
          label: 'الهامش الرأسي بين الكروت (مم)',
          value: _marginV,
          unit: 'مم',
          min: 0,
          onDecrement: () => setState(() => _marginV = (_marginV - 1).clamp(0, 20)),
          onIncrement: () => setState(() => _marginV = (_marginV + 1).clamp(0, 20)),
        ),
        const Divider(height: 14),
        // Page Note
        TextField(
          controller: _pageNoteCtrl,
          decoration: InputDecoration(
            labelText: 'ملاحظة أو عنوان أعلى الصفحة',
            hintText: 'مثال: شبكة الريان - كروت باقة 1 شهر',
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const Divider(height: 14),
        // Page Numbering
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('تفعيل ترقيم الصفحة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            subtitle: const Text('يدعم المتغيرات {page} و {total}', style: TextStyle(fontSize: 11)),
            value: _enablePageNumber,
            activeColor: AppColors.addGreen,
            onChanged: (v) => setState(() => _enablePageNumber = v),
          ),
        ),
        if (_enablePageNumber) ...[
          _buildStepper(
            label: 'حجم خط رقم الصفحة',
            value: _pageNumberSize,
            min: 6,
            onDecrement: () => setState(() => _pageNumberSize = (_pageNumberSize - 0.5).clamp(6, 16)),
            onIncrement: () => setState(() => _pageNumberSize = (_pageNumberSize + 0.5).clamp(6, 16)),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _pageNumberFormatCtrl,
            decoration: InputDecoration(
              labelText: 'صيغة ترقيم الصفحة',
              hintText: 'صفحة {page} من {total}',
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onChanged: (val) => setState(() => _pageNumberFormat = val),
          ),
        ],
      ],
    );
  }

  // Group B: مواصفات الكرت
  Widget _buildCardSpecsAccordion() {
    return _buildCustomAccordion(
      title: 'مواصفات وإطار وخلفية الكرت',
      subtitle: 'صورة القالب، الإطار، ونظام الجدول الافتراضي الموفر للحبر',
      icon: Icons.crop_portrait_rounded,
      iconColor: const Color(0xFF6366F1),
      children: [
        // Background Image Selection
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () {
                  _showImagePathDialog(context);
                },
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(
                  _bgImagePath != null ? 'تغيير صورة القالب' : 'إدراج صورة قالب من الهاتف',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
            if (_bgImagePath != null) ...[
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.clear, color: AppColors.deleteRed),
                tooltip: 'إلغاء الصورة واستخدام القالب الذكي',
                onPressed: () => setState(() => _bgImagePath = null),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        // Frame controls
        _buildStepper(
          label: 'سمك إطار الكرت (مم)',
          value: _borderWidth,
          min: 0,
          onDecrement: () => setState(() => _borderWidth = (_borderWidth - 0.2).clamp(0, 6)),
          onIncrement: () => setState(() => _borderWidth = (_borderWidth + 0.2).clamp(0, 6)),
        ),
        const SizedBox(height: 8),
        _buildStepper(
          label: 'استدارة حواف الكرت (Radius)',
          value: _borderRadius,
          min: 0,
          onDecrement: () => setState(() => _borderRadius = (_borderRadius - 1).clamp(0, 24)),
          onIncrement: () => setState(() => _borderRadius = (_borderRadius + 1).clamp(0, 24)),
        ),
        const Divider(height: 16),

        // Tabular Rows Mode (وضع القالب الجدولي الافتراضي)
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('تفعيل صفوف الكرت (القالب الجدولي)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            subtitle: const Text('تصميم منظم يستهلك حبراً أقل ومثالي للطابعات العادية',
                style: TextStyle(fontSize: 11)),
            value: _useTabularLayout,
            activeColor: AppColors.addGreen,
            onChanged: (v) => setState(() => _useTabularLayout = v),
          ),
        ),

        if (_useTabularLayout) ...[
          const SizedBox(height: 8),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _tableRows.length,
            itemBuilder: (context, idx) {
              final row = _tableRows[idx];
              final isCustom = row.type == 'customText';
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white12
                        : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        row.isVisible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                        color: row.isVisible
                            ? AppColors.addGreen
                            : AppColors.textSecondary,
                      ),
                      onPressed: () {
                        if (row.type == 'serialNumber') {
                          _setSerialEnabled(!row.isVisible);
                        } else {
                          setState(() => row.isVisible = !row.isVisible);
                        }
                      },
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.title,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              decoration: row.isVisible
                                  ? null
                                  : TextDecoration.lineThrough,
                            ),
                          ),
                          if (isCustom &&
                              row.customValue != null &&
                              row.customValue!.trim().isNotEmpty)
                            Text(
                              row.customValue!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.textSecondary),
                            ),
                        ],
                      ),
                    ),
                    if (isCustom)
                      IconButton(
                        tooltip: 'تعديل الصف',
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        onPressed: () => _showTabularRowDialog(existing: row),
                      ),
                    if (isCustom)
                      IconButton(
                        tooltip: 'حذف الصف',
                        icon: const Icon(Icons.delete_outline,
                            size: 16, color: AppColors.deleteRed),
                        onPressed: () =>
                            setState(() => _tableRows.removeAt(idx)),
                      ),
                    if (idx > 0)
                      IconButton(
                        icon: const Icon(Icons.arrow_upward, size: 16),
                        onPressed: () {
                          setState(() {
                            final item = _tableRows.removeAt(idx);
                            _tableRows.insert(idx - 1, item);
                          });
                        },
                      ),
                    if (idx < _tableRows.length - 1)
                      IconButton(
                        icon: const Icon(Icons.arrow_downward, size: 16),
                        onPressed: () {
                          setState(() {
                            final item = _tableRows.removeAt(idx);
                            _tableRows.insert(idx + 1, item);
                          });
                        },
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppColors.addGreen),
              onPressed: () => _showTabularRowDialog(),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('إضافة صف للجدول',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ],
    );
  }

  // Group C: عناصر الكرت
  Widget _buildCardElementsAccordion() {
    return _buildCustomAccordion(
      title: 'عناصر الكرت والتحكم بالاتجاهات',
      subtitle: 'تحريك موضع كل عنصر بالمليمتر، الخط، الحجم، وصنف الكود',
      icon: Icons.tune_rounded,
      iconColor: const Color(0xFFD97706),
      children: [
        // Movement step selector
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('دقة حركة السهم (خطوة مم):', style: TextStyle(fontSize: 12.5)),
            DropdownButton<double>(
              value: _movementStepMm,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: 0.25, child: Text('0.25 مم (دقيق جداً)')),
                DropdownMenuItem(value: 0.5, child: Text('0.5 مم (متوسط)')),
                DropdownMenuItem(value: 1.0, child: Text('1.0 مم (عادي)')),
                DropdownMenuItem(value: 2.0, child: Text('2.0 مم (سريع)')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _movementStepMm = v);
              },
            ),
          ],
        ),
        const Divider(height: 14),

        // Code & Serial generation settings
        ExpansionTile(
          initiallyExpanded: false,
          tilePadding: EdgeInsets.zero,
          title: const Text('إعدادات توليد الرموز والسيريال',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          leading: const Icon(Icons.password_rounded, color: AppColors.primary, size: 20),
          children: [
            _buildStepper(
              label: 'طول رمز الكرت (Username)',
              value: _codeLength.toDouble(),
              min: 3,
              max: 16,
              onDecrement: () => setState(() => _codeLength = (_codeLength - 1).clamp(3, 16)),
              onIncrement: () => setState(() => _codeLength = (_codeLength + 1).clamp(3, 16)),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('صنف الرمز:', style: TextStyle(fontSize: 12.5)),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<VoucherCodeType>(
                    isExpanded: true,
                    value: _codeType,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: VoucherCodeType.numeric, child: Text('أرقام فقط (0-9)', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: VoucherCodeType.alphanumeric, child: Text('حروف وأرقام', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: VoucherCodeType.alphaUpper, child: Text('حروف كبيرة فقط (A-Z)', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _codeType = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('نمط كلمة المرور:', style: TextStyle(fontSize: 12.5)),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<CredentialMode>(
                    isExpanded: true,
                    value: _credentialMode,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: CredentialMode.identical, child: Text('المستخدم وكلمة المرور متطابقان', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: CredentialMode.usernameAndPassword, child: Text('مستخدم وكلمة مرور منفصلة', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: CredentialMode.usernameOnly, child: Text('اسم مستخدم فقط (بدون كلمة مرور)', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _credentialMode = v);
                    },
                  ),
                ),
              ],
            ),
            if (_credentialMode == CredentialMode.usernameAndPassword) ...[
              const SizedBox(height: 8),
              _buildStepper(
                label: 'طول كلمة المرور',
                value: _passwordLength.toDouble(),
                min: 3,
                max: 16,
                onDecrement: () => setState(() => _passwordLength = (_passwordLength - 1).clamp(3, 16)),
                onIncrement: () => setState(() => _passwordLength = (_passwordLength + 1).clamp(3, 16)),
              ),
            ],
            const Divider(height: 14),
            Material(
              color: Colors.transparent,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تفعيل الرقم التسلسلي (Serial Number)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                value: _enableSerial,
                activeColor: AppColors.addGreen,
                onChanged: _setSerialEnabled,
              ),
            ),
            if (_enableSerial) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _serialPrefixCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'بادئة السيريال',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _serialStartCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'بداية السيريال',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildStepper(
                label: 'خانات التعبئة (Padding)',
                value: _serialPadding.toDouble(),
                min: 1,
                max: 8,
                onDecrement: () => setState(() => _serialPadding = (_serialPadding - 1).clamp(1, 8)),
                onIncrement: () => setState(() => _serialPadding = (_serialPadding + 1).clamp(1, 8)),
              ),
            ],
          ],
        ),
        const Divider(height: 14),

        // List of elements
        ..._elementsConfig.entries.map((entry) {
          final key = entry.key;
          final cfg = entry.value;
          final label = cfg['label']?.toString() ?? key;
          final visible = cfg['visible'] as bool? ?? true;
          final isSelected = _selectedElementKey == key;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.08)
                  : Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? AppColors.primary
                    : (Theme.of(context).brightness == Brightness.dark
                        ? Colors.white12
                        : AppColors.border),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              initiallyExpanded: isSelected,
              onExpansionChanged: (exp) {
                if (exp) setState(() => _selectedElementKey = key);
              },
              title: Row(
                children: [
                  Switch(
                    value: visible,
                    activeColor: AppColors.addGreen,
                    onChanged: (v) {
                      if (key == 'serialNumber') {
                        _setSerialEnabled(v);
                      } else {
                        setState(() {
                          cfg['visible'] = v;
                          if (key == 'qrCode') _showQr = v;
                        });
                      }
                    },
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        if (key == 'password' &&
                            _credentialMode != CredentialMode.usernameAndPassword)
                          Text(
                            _credentialMode == CredentialMode.usernameOnly
                                ? 'مخفي لأن النمط "اسم مستخدم فقط"'
                                : 'مطابق لاسم المستخدم حسب النمط المختار',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 10, color: AppColors.textSecondary),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                // Directional D-Pad Controls (kept visually LTR so Left/Right match card coords)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('تحريك المكان بالأسهم:', style: TextStyle(fontSize: 12)),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          _buildArrowButton(Icons.keyboard_arrow_left_rounded, () {
                            setState(() {
                              final x = (cfg['x'] as num).toDouble();
                              cfg['x'] = (x - _movementStepMm).clamp(5.0, 95.0);
                            });
                          }),
                          const SizedBox(width: 4),
                          _buildArrowButton(Icons.keyboard_arrow_up_rounded, () {
                            setState(() {
                              final y = (cfg['y'] as num).toDouble();
                              cfg['y'] = (y - _movementStepMm).clamp(5.0, 95.0);
                            });
                          }),
                          const SizedBox(width: 4),
                          _buildArrowButton(Icons.keyboard_arrow_down_rounded, () {
                            setState(() {
                              final y = (cfg['y'] as num).toDouble();
                              cfg['y'] = (y + _movementStepMm).clamp(5.0, 95.0);
                            });
                          }),
                          const SizedBox(width: 4),
                          _buildArrowButton(Icons.keyboard_arrow_right_rounded, () {
                            setState(() {
                              final x = (cfg['x'] as num).toDouble();
                              cfg['x'] = (x + _movementStepMm).clamp(5.0, 95.0);
                            });
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
                if (cfg.containsKey('size')) ...[
                  const SizedBox(height: 8),
                  _buildStepper(
                    label: 'حجم رمز QR',
                    value: (cfg['size'] as num).toDouble(),
                    min: 20,
                    max: 72,
                    onDecrement: () {
                      setState(() {
                        final sz = (cfg['size'] as num).toDouble();
                        cfg['size'] = (sz - 2.0).clamp(20.0, 72.0);
                      });
                    },
                    onIncrement: () {
                      setState(() {
                        final sz = (cfg['size'] as num).toDouble();
                        cfg['size'] = (sz + 2.0).clamp(20.0, 72.0);
                      });
                    },
                  ),
                ],
                if (cfg.containsKey('fontSize')) ...[
                  const SizedBox(height: 8),
                  _buildStepper(
                    label: 'حجم الخط',
                    value: (cfg['fontSize'] as num).toDouble(),
                    min: 6,
                    onDecrement: () {
                      setState(() {
                        final fs = (cfg['fontSize'] as num).toDouble();
                        cfg['fontSize'] = (fs - 0.5).clamp(6.0, 36.0);
                      });
                    },
                    onIncrement: () {
                      setState(() {
                        final fs = (cfg['fontSize'] as num).toDouble();
                        cfg['fontSize'] = (fs + 0.5).clamp(6.0, 36.0);
                      });
                    },
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      FilterChip(
                        label: const Text('غامق Bold'),
                        selected: cfg['bold'] as bool? ?? false,
                        onSelected: (v) => setState(() => cfg['bold'] = v),
                      ),
                      FilterChip(
                        label: const Text('مائل Italic'),
                        selected: cfg['italic'] as bool? ?? false,
                        onSelected: (v) => setState(() => cfg['italic'] = v),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildArrowButton(IconData icon, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.3),
          ),
        ),
        child: Icon(
          icon,
          size: 20,
          color: isDark ? AppColors.emeraldLight : AppColors.primary,
        ),
      ),
    );
  }

  // =========================================================================
  // 2.3 Sticky Live Preview Dock
  // =========================================================================

  Widget _buildStickyLivePreviewDock({bool isGenerating = false}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        theme.textTheme.bodySmall?.color ?? AppColors.textSecondary;
    final headerColor = isDark ? AppColors.emeraldLight : AppColors.primary;
    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white12 : AppColors.border,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.1),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Dock Header: معاينة + Active element
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.visibility_rounded,
                            size: 16, color: headerColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'معاينة: ${_elementsConfig[_selectedElementKey]?['label'] ?? _selectedElementKey}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: headerColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$_columnsCount × $_rowsCount = ${_columnsCount * _rowsCount} كرت/صفحة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: secondaryColor),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Live Card Render
              _buildLiveCardPreviewWidget(),
              const SizedBox(height: 8),

              // Wide Emerald PDF Preview Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.addGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: isGenerating ? null : _handlePdfPreview,
                  icon: isGenerating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.picture_as_pdf_rounded),
                  label: Text(
                    isGenerating ? 'جارٍ توليد الكروت...' : 'معاينة PDF (A4)',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveCardPreviewWidget() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
          height: 118,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(_borderRadius),
            border: Border.all(
              color:
                  _borderWidth <= 0 ? const Color(0xFFCBD5E1) : _borderColor,
              width: _borderWidth <= 0 ? 0.5 : _borderWidth,
            ),
            image: () {
              final imgProvider =
                  LocalFileHelper.imageProviderFromPath(_bgImagePath);
              if (imgProvider == null) return null;
              return DecorationImage(image: imgProvider, fit: BoxFit.cover);
            }(),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_borderRadius),
            child: _useTabularLayout
                ? _buildTabularLiveCard()
                : _buildFreeformLiveCard(),
          ),
        ),
      ),
    );
  }

  Widget _buildTabularLiveCard() {
    final activeRows = _tableRows.where((r) {
      if (!r.isVisible) return false;
      if (r.type == 'serialNumber' && !_enableSerial) return false;
      if (r.type == 'password' &&
          _credentialMode == CredentialMode.usernameOnly) {
        return false;
      }
      return true;
    }).toList();
    final sampleCode = '${_prefixCtrl.text.trim()}849201';
    final rowFontSize = activeRows.length >= 6 ? 8.5 : 9.5;
    final tableCol = Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: activeRows.map((r) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              r.title,
              style: TextStyle(
                  fontSize: rowFontSize, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _getMockValueForRow(r),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: rowFontSize + 0.8,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        );
      }).toList(),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: _showQr
          ? Row(
              children: [
                Expanded(child: tableCol),
                const SizedBox(width: 8),
                QrImageView(
                  data: 'http://login.hotspot/?user=$sampleCode',
                  size: 56,
                  padding: EdgeInsets.zero,
                ),
              ],
            )
          : tableCol,
    );
  }

  String _getMockValueForRow(TabularCardRow row) {
    final sampleCode = '${_prefixCtrl.text.trim()}849201';
    switch (row.type) {
      case 'netName':
        return _netNameCtrl.text;
      case 'username':
        return sampleCode;
      case 'password':
        if (_credentialMode == CredentialMode.usernameOnly) return '-';
        if (_credentialMode == CredentialMode.identical) return sampleCode;
        return '4591';
      case 'validity':
        return _validityCtrl.text;
      case 'price':
        return '${_priceCtrl.text} ر.ي';
      case 'printDate':
        return DateFormat('yyyy/MM/dd').format(DateTime.now());
      case 'serialNumber':
        return _enableSerial ? _previewSerialSample() : '-';
      case 'customText':
        return (row.customValue != null && row.customValue!.trim().isNotEmpty)
            ? row.customValue!.trim()
            : 'نص مخصص';
      default:
        return row.customValue ?? 'قيمة الكرت';
    }
  }

  Widget _buildFreeformLiveCard() {
    final sampleCode = '${_prefixCtrl.text.trim()}849201';
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        Widget positionedText(String key, String text, {double maxWidthFrac = 0.72}) {
          final cfg = _elementsConfig[key]!;
          if (!(cfg['visible'] as bool? ?? true) || text.trim().isEmpty) {
            return const SizedBox.shrink();
          }
          final xPct = ((cfg['x'] as num?)?.toDouble() ?? 50.0).clamp(5.0, 95.0);
          final yPct = ((cfg['y'] as num?)?.toDouble() ?? 50.0).clamp(5.0, 95.0);
          final fontSize = (cfg['fontSize'] as num?)?.toDouble() ?? 11.0;
          final isBold = cfg['bold'] as bool? ?? false;
          final isItalic = cfg['italic'] as bool? ?? false;
          final color = Color(cfg['color'] as int? ?? 0xFF0F172A);
          final isActive = _selectedElementKey == key;

          return Align(
            alignment: Alignment((xPct / 50.0) - 1.0, (yPct / 50.0) - 1.0),
            child: Container(
              constraints: BoxConstraints(maxWidth: w * maxWidthFrac),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: isActive
                  ? BoxDecoration(
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.65),
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(4),
                      color: AppColors.primary.withValues(alpha: 0.06),
                    )
                  : null,
              child: Text(
                text,
                textDirection: TextDirection.rtl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize.clamp(7.0, 22.0),
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
                  color: color,
                ),
              ),
            ),
          );
        }

        final qrCfg = _elementsConfig['qrCode']!;
        final qrVisible = _showQr && (qrCfg['visible'] as bool? ?? true);
        final qrX = ((qrCfg['x'] as num?)?.toDouble() ?? 82.0).clamp(10.0, 92.0);
        final qrY = ((qrCfg['y'] as num?)?.toDouble() ?? 55.0).clamp(15.0, 88.0);
        final qrSize = ((qrCfg['size'] as num?)?.toDouble() ?? 36.0)
            .clamp(22.0, (h * 0.65).clamp(24.0, 72.0));

        final showPass =
            _credentialMode == CredentialMode.usernameAndPassword;
        const passText = 'كلمة السر: 4591';
        final dateText = DateFormat('yyyy/MM/dd').format(DateTime.now());

        return Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Stack(
              children: [
                if (qrVisible)
                  Align(
                    alignment: Alignment((qrX / 50.0) - 1.0, (qrY / 50.0) - 1.0),
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: _selectedElementKey == 'qrCode'
                          ? BoxDecoration(
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.7),
                                width: 1,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            )
                          : null,
                      child: QrImageView(
                        data: 'http://login.hotspot/?user=$sampleCode',
                        size: qrSize,
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                positionedText('networkName', _netNameCtrl.text),
                positionedText('printDate', dateText, maxWidthFrac: 0.35),
                positionedText('username', 'كود: $sampleCode'),
                if (showPass) positionedText('password', passText),
                positionedText('price', '${_priceCtrl.text} ر.ي',
                    maxWidthFrac: 0.4),
                positionedText('validity', _validityCtrl.text,
                    maxWidthFrac: 0.45),
                if (_enableSerial)
                  positionedText(
                    'serialNumber',
                    _previewSerialSample(),
                    maxWidthFrac: 0.45,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // =========================================================================
  // Accordion Wrapper
  // =========================================================================

  Widget _buildCustomAccordion({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    final borderColor =
        theme.brightness == Brightness.dark ? Colors.white12 : AppColors.border;
    final secondaryColor =
        theme.textTheme.bodySmall?.color ?? AppColors.textSecondary;
    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: ExpansionTile(
        shape: const Border(),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 10.5, color: secondaryColor)),
        childrenPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        children: children,
      ),
    );
  }

  Widget _buildStepper({
    required String label,
    required num value,
    required VoidCallback onDecrement,
    required VoidCallback onIncrement,
    String? unit,
    num min = 0,
    num? max,
  }) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: onSurface),
          ),
        ),
        const SizedBox(width: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: value > min ? onDecrement : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.deletePink,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.deleteRed.withValues(alpha: 0.2)),
                  ),
                  child: const Icon(Icons.remove, size: 16, color: AppColors.deleteRed),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              constraints: const BoxConstraints(minWidth: 44),
              alignment: Alignment.center,
              child: Text(
                unit != null ? '$value $unit' : '$value',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: onSurface,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: (max == null || value < max) ? onIncrement : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.addGreen,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.add, size: 16, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showImagePathDialog(BuildContext context) {
    final ctrl = TextEditingController(text: _bgImagePath ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مسار صورة خلفية الكرت'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                hintText: '/storage/emulated/0/.../card_template.png',
                labelText: 'المسار المحلي للصورة',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.addGreen),
            onPressed: () {
              setState(() => _bgImagePath = ctrl.text.trim().isEmpty ? null : ctrl.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('تطبيق', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _showTabularRowDialog({TabularCardRow? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? 'صف مخصص');
    final valueCtrl = TextEditingController(text: existing?.customValue ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة صف مخصص' : 'تعديل الصف المخصص'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'عنوان الصف (يمين)',
                hintText: 'مثال: رقم الدعم الفني',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valueCtrl,
              decoration: const InputDecoration(
                labelText: 'القيمة المعروضة (يسار)',
                hintText: 'مثال: 777000111',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.addGreen),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      final t = titleCtrl.text.trim().isEmpty ? 'صف مخصص' : titleCtrl.text.trim();
      final v = valueCtrl.text.trim();
      setState(() {
        if (existing != null) {
          existing.title = t;
          existing.customValue = v.isEmpty ? null : v;
        } else {
          _tableRows.add(
            TabularCardRow(
              id: UniqueKey().toString(),
              title: t,
              type: 'customText',
              customValue: v.isEmpty ? null : v,
            ),
          );
        }
      });
    }
  }

  Future<void> _confirmDeleteBatch(VoucherBatchesTableData batch) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الدفعة من السجل'),
        content: Text('هل تريد حذف دفعة "${batch.profileName}" (${batch.quantity} كرت) من السجل المحلي؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(color: AppColors.deleteRed)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(vouchersControllerProvider.notifier).deleteBatch(batch.id);
    }
  }

  // =========================================================================
  // Tab 2: Batches History
  // =========================================================================

  Widget _buildBatchesHistoryTab(
      AsyncValue<List<VoucherBatchesTableData>> batchesAsync) {
    final secondaryColor = Theme.of(context).textTheme.bodySmall?.color ??
        AppColors.textSecondary;
    return batchesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ في تحميل سجل الدفعات: $e')),
      data: (batches) {
        if (batches.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history_toggle_off_rounded,
                      size: 64, color: secondaryColor.withValues(alpha: 0.7)),
                  const SizedBox(height: 12),
                  Text('لا توجد دفعات كروت سابقة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      )),
                  const SizedBox(height: 6),
                  Text(
                    'ستظهر هنا الدفعات المرفوعة للراوتر لسهولة متابعتها.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: secondaryColor),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.addGreen,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _mainTabController.animateTo(0),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('تصميم وتوليد دفعة'),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: batches.length,
          itemBuilder: (context, idx) {
            final b = batches[idx];
            final sysLabel = CardSystemType.fromString(b.systemType).labelArabic;
            String? serialText;
            if (b.serialStart != null && b.serialEnd != null) {
              final pad = b.serialPadding ?? 4;
              final pref = b.serialPrefix ?? '';
              final s1 = '$pref${b.serialStart!.toString().padLeft(pad, '0')}';
              final s2 = '$pref${b.serialEnd!.toString().padLeft(pad, '0')}';
              serialText = s1 == s2 ? s1 : '$s1 .. $s2';
            }
            void openBatchPreview() {
              ref.read(vouchersControllerProvider.notifier).loadFromBatch(
                    b,
                    templateSnapshot: _buildTemplateSnapshot(),
                    showQrCode: _showQr,
                  );
              context.push('/print-preview');
            }

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                onTap: openBatchPreview,
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                  child: const Icon(Icons.style_rounded, color: AppColors.primary),
                ),
                title: Text(
                  '${b.profileName} (${b.quantity} كرت)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  [
                    'النظام: $sysLabel',
                    if (serialText != null) 'تسلسلي: $serialText',
                    DateFormat('yyyy/MM/dd HH:mm').format(b.generatedAt),
                  ].join(' • '),
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${b.totalAmount.toStringAsFixed(0)} ر.ي',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: AppColors.addGreen),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'معاينة وإعادة طباعة',
                      icon: const Icon(Icons.print_rounded,
                          size: 20, color: AppColors.primary),
                      onPressed: openBatchPreview,
                    ),
                    IconButton(
                      tooltip: 'حذف الدفعة',
                      icon: const Icon(Icons.delete_outline,
                          size: 20, color: AppColors.deleteRed),
                      onPressed: () => _confirmDeleteBatch(b),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
