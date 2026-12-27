import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/excel_export_helper.dart';
import '../../../core/utils/pdf_generator_helper.dart';
import '../../routers/domain/routers_notifier.dart';
import '../data/pdf_archive_repository.dart';
import '../data/vouchers_repository.dart';
import '../domain/vouchers_notifier.dart';

enum PrintLayoutType { a4Grid, thermal58, thermal80 }

class PrintPreviewScreen extends ConsumerStatefulWidget {
  const PrintPreviewScreen({super.key});

  @override
  ConsumerState<PrintPreviewScreen> createState() => _PrintPreviewScreenState();
}

class _PrintPreviewScreenState extends ConsumerState<PrintPreviewScreen> {
  PrintLayoutType _selectedLayout = PrintLayoutType.a4Grid;
  int _cardsPerRow = 3;
  int _cardsPerPage = 12;
  bool _showQrCode = true;
  bool _showPageNumbers = true;
  VoucherTemplatesTableData? _selectedTemplate;
  bool _initializedFromDraft = false;
  bool _isCommitting = false;

  // Memoized PDF buffer so 5000-card PDF isn't regenerated on UI progress rebuilds
  Uint8List? _cachedPdfBytes;
  String? _cachedPdfKey;

  bool _extractPageNumbersFlag(VoucherTemplatesTableData? t) {
    if (t?.configJson == null || t!.configJson!.isEmpty) return true;
    try {
      final map = jsonDecode(t.configJson!) as Map<String, dynamic>;
      return map['enablePageNumber'] as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  void _applyTemplateSelection(VoucherTemplatesTableData t) {
    _selectedTemplate = t;
    _cardsPerRow = t.cardsPerRow.clamp(1, 8);
    _cardsPerPage = t.cardsPerPage.clamp(1, 240);
    _showQrCode = t.showQrCode;
    _showPageNumbers = _extractPageNumbersFlag(t);
    _cachedPdfBytes = null;
  }

  void _syncTemplateWithCurrentLayout() {
    if (_selectedTemplate == null) return;
    Map<String, dynamic> config = {};
    if (_selectedTemplate!.configJson != null &&
        _selectedTemplate!.configJson!.isNotEmpty) {
      try {
        config = Map<String, dynamic>.from(
          jsonDecode(_selectedTemplate!.configJson!) as Map,
        );
      } catch (_) {}
    }
    config['enablePageNumber'] = _showPageNumbers;
    _selectedTemplate = _selectedTemplate!.copyWith(
      cardsPerRow: _cardsPerRow,
      cardsPerPage: _cardsPerPage,
      showQrCode: _showQrCode,
      configJson: drift.Value(jsonEncode(config)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final voucherState = ref.watch(vouchersControllerProvider);
    final templatesAsync = ref.watch(voucherTemplatesStreamProvider);
    final vouchers = voucherState.currentVouchers;

    // Inherit exact template snapshot & settings from Card Designer or saved batch once
    if (!_initializedFromDraft) {
      final snap =
          voucherState.draftParams?.templateSnapshot ?? voucherState.previewTemplate;
      if (snap != null) {
        _applyTemplateSelection(snap);
        _showQrCode =
            voucherState.draftParams?.showQrCode ?? voucherState.previewShowQr;
        _initializedFromDraft = true;
      } else if (voucherState.draftParams != null) {
        _showQrCode = voucherState.draftParams!.showQrCode;
        _initializedFromDraft = true;
      }
    }

    templatesAsync.whenData((templates) {
      if (_selectedTemplate == null && templates.isNotEmpty) {
        final def = templates.firstWhere(
          (t) => t.isDefault,
          orElse: () => templates.first,
        );
        _selectedTemplate = def;
        _cardsPerRow = def.cardsPerRow.clamp(1, 8);
        _cardsPerPage = def.cardsPerPage.clamp(1, 240);
        _showPageNumbers = _extractPageNumbersFlag(def);
      }
    });

    final totalPages = vouchers.isEmpty
        ? 0
        : (vouchers.length / _cardsPerPage.clamp(1, 240)).ceil();

    return PopScope(
      canPop: !voucherState.isDraft,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _confirmCancelDraft(context);
        if (shouldPop && context.mounted) {
          ref.read(vouchersControllerProvider.notifier).discardDraft();
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(voucherState.isDraft
              ? 'معاينة وطباعة (${vouchers.length} كرت)'
              : 'معاينة وطباعة الكروت'),
          actions: [
            if (vouchers.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.bookmark_add_outlined),
                tooltip: 'حفظ في أرشيف PDF',
                onPressed: () async {
                  final bytes = await _buildPdfData(vouchers);
                  final activeRouter =
                      ref.read(routersControllerProvider).activeRouter;
                  final connectionId = activeRouter?.id ?? 1;
                  final first = vouchers.first.serialNumber;
                  final last = vouchers.last.serialNumber;
                  final batchName = (first != null && last != null)
                      ? '${vouchers.first.profile}_${first}_$last'
                      : vouchers.first.profile;
                  await ref.read(pdfArchiveRepositoryProvider).saveToArchive(
                        connectionId: connectionId,
                        batchId: batchName,
                        pdfBytes: bytes,
                        templateId: (_selectedTemplate != null &&
                                _selectedTemplate!.id > 0)
                            ? _selectedTemplate!.id
                            : null,
                      );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم حفظ ملف PDF في الأرشيف بنجاح!'),
                        backgroundColor: AppColors.success,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
            if (vouchers.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.grid_on_rounded),
                tooltip: 'تصدير الكروت كملف Excel (.xlsx)',
                onPressed: () async {
                  try {
                    final bytes =
                        ExcelExportHelper.buildVoucherBatchWorkbookBytes(
                      vouchers: vouchers,
                      networkName: voucherState.draftParams?.networkName ??
                          _selectedTemplate?.name,
                    );
                    final ts = DateTime.now().millisecondsSinceEpoch;
                    await ExcelExportHelper.shareBytesFile(
                      bytes: bytes,
                      fileName: 'vouchers_${vouchers.length}_$ts.xlsx',
                      mimeType:
                          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                      subject: 'دفعة كروت (${vouchers.length} كرت)',
                    );
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('تعذر تصدير Excel: $e'),
                          backgroundColor: AppColors.danger,
                        ),
                      );
                    }
                  }
                },
              ),
            IconButton(
              icon: const Icon(Icons.folder_zip_outlined),
              tooltip: 'أرشيف PDF',
              onPressed: () => context.push('/pdf-archive'),
            ),
            IconButton(
              icon: const Icon(Icons.tune),
              tooltip: 'خيارات التخطيط',
              onPressed: () => _showLayoutSettingsDialog(context),
            ),
          ],
        ),
        body: vouchers.isEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.print_disabled_outlined,
                        size: 64,
                        color: AppColors.textSecondary.withValues(alpha: 0.5)),
                    const SizedBox(height: 16),
                    const Text('لا توجد كروت جاهزة للطباعة حالياً',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                    const SizedBox(height: 8),
                    const Text(
                        'قم بتوليد دفعة جديدة أولاً من شاشة "تصميم وتوليد الكروت"',
                        style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () =>
                          context.pushReplacement('/vouchers/generate'),
                      icon: const Icon(Icons.style_rounded),
                      label: const Text('الانتقال لتوليد الكروت'),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  if (voucherState.isDraft)
                    Container(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline,
                              color: AppColors.warning, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'معاينة مسودة: ${vouchers.length} كرت ($totalPages صفحة A4) — لم تُرفع للراوتر بعد.',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: AppColors.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (voucherState.errorMessage != null)
                    Container(
                      color: AppColors.danger.withValues(alpha: 0.12),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: AppColors.danger, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              voucherState.errorMessage!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.danger,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Layout selector bar
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: const Text('ورق A4'),
                            selected: _selectedLayout == PrintLayoutType.a4Grid,
                            onSelected: (val) {
                              if (val) {
                                setState(() {
                                  _selectedLayout = PrintLayoutType.a4Grid;
                                  _cachedPdfBytes = null;
                                });
                              }
                            },
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: const Text('حراري 58mm'),
                            selected:
                                _selectedLayout == PrintLayoutType.thermal58,
                            onSelected: (val) {
                              if (val) {
                                setState(() {
                                  _selectedLayout = PrintLayoutType.thermal58;
                                  _cachedPdfBytes = null;
                                });
                              }
                            },
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: const Text('حراري 80mm'),
                            selected:
                                _selectedLayout == PrintLayoutType.thermal80,
                            onSelected: (val) {
                              if (val) {
                                setState(() {
                                  _selectedLayout = PrintLayoutType.thermal80;
                                  _cachedPdfBytes = null;
                                });
                              }
                            },
                          ),
                          const SizedBox(width: 10),
                          FilterChip(
                            label: Text(
                              _showQrCode ? 'QR مفعّل' : 'بدون QR (سريع)',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: _showQrCode,
                            onSelected: (v) {
                              setState(() {
                                _showQrCode = v;
                                _cachedPdfBytes = null;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ),

                  // PDF Viewer
                  Expanded(
                    child: PdfPreview(
                      key: ValueKey(
                          '${vouchers.length}_${vouchers.first.username}_${vouchers.last.serialNumber}_${_selectedLayout.name}_${_selectedTemplate?.id}_${_selectedTemplate?.configJson?.hashCode}_${_cardsPerRow}_${_cardsPerPage}_${_showQrCode}_$_showPageNumbers'),
                      build: (format) => _buildPdfData(vouchers),
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                      allowPrinting: true,
                      allowSharing: true,
                      pdfFileName:
                          'Vouchers_${vouchers.length}_${DateTime.now().millisecondsSinceEpoch}.pdf',
                    ),
                  ),
                ],
              ),
        bottomNavigationBar: (voucherState.isDraft && vouchers.isNotEmpty)
            ? Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // CPU Protection Mode Bar (responsive Wrap prevents narrow-phone clipping)
                      if (!voucherState.isUploading)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.speed_rounded,
                                        size: 16, color: AppColors.addGreen),
                                    SizedBox(width: 4),
                                    Text(
                                      'حماية معالج الراوتر:',
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                ChoiceChip(
                                  label: Text(
                                    'قصوى 0-1% CPU',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: voucherState.cpuSafetyMode ==
                                              CpuSafetyMode.ultraLowCpu
                                          ? Colors.white
                                          : Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                    ),
                                  ),
                                  selectedColor: AppColors.addGreen,
                                  checkmarkColor: Colors.white,
                                  selected: voucherState.cpuSafetyMode ==
                                      CpuSafetyMode.ultraLowCpu,
                                  onSelected: (_) => ref
                                      .read(vouchersControllerProvider.notifier)
                                      .setCpuSafetyMode(
                                          CpuSafetyMode.ultraLowCpu),
                                  visualDensity: VisualDensity.compact,
                                ),
                                ChoiceChip(
                                  label: Text(
                                    'سريع آمن',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: voucherState.cpuSafetyMode ==
                                              CpuSafetyMode.balanced
                                          ? Colors.white
                                          : Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                    ),
                                  ),
                                  selectedColor: AppColors.primary,
                                  checkmarkColor: Colors.white,
                                  selected: voucherState.cpuSafetyMode ==
                                      CpuSafetyMode.balanced,
                                  onSelected: (_) => ref
                                      .read(vouchersControllerProvider.notifier)
                                      .setCpuSafetyMode(CpuSafetyMode.balanced),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (voucherState.isUploading) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'رفع (${voucherState.uploadedCount} / ${voucherState.totalCount})'
                              '${voucherState.routerCpuLoad != null ? " • CPU: ${voucherState.routerCpuLoad}%" : ""}',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            Row(
                              children: [
                                Text(
                                  '${(voucherState.uploadProgress * 100).toInt()}%',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  onTap: () => ref
                                      .read(vouchersControllerProvider.notifier)
                                      .cancelGeneration(),
                                  child: const Text(
                                    'إيقاف',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.danger),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: voucherState.uploadProgress,
                          backgroundColor: Colors.grey.shade200,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primary),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.danger,
                                side: const BorderSide(color: AppColors.danger),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _isCommitting
                                  ? null
                                  : () async {
                                      final discard =
                                          await _confirmCancelDraft(context);
                                      if (discard && context.mounted) {
                                        ref
                                            .read(vouchersControllerProvider
                                                .notifier)
                                            .discardDraft();
                                        Navigator.pop(context);
                                      }
                                    },
                              icon: const Icon(Icons.close, size: 18),
                              label: const Text('إلغاء',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.addGreen,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _isCommitting
                                  ? null
                                  : () => _handleCommit(context),
                              icon: _isCommitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Icon(Icons.cloud_upload_outlined),
                              label: Text(
                                _isCommitting
                                    ? 'جاري الرفع للراوتر...'
                                    : 'اعتماد ورفع للراوتر',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Future<bool> _confirmCancelDraft(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('إلغاء المسودة؟'),
            content: const Text(
                'هل تريد بالتأكيد إلغاء هذه المسودة والعودة لشاشة التوليد؟\nلن يتم إضافة أي كروت إلى الراوتر.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('متابعة المعاينة'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('نعم، إلغاء المسودة'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _handleCommit(BuildContext context) async {
    setState(() => _isCommitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    // Show live elapsed-timer upload modal while committing to MikroTik
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _UploadProgressModal(),
    );

    bool success = false;
    try {
      success = await ref
          .read(vouchersControllerProvider.notifier)
          .commitDraftBatch();
    } finally {
      if (mounted && navigator.canPop()) {
        navigator.pop();
      }
      if (mounted) {
        setState(() => _isCommitting = false);
      }
    }

    if (mounted && success) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
              'تم اعتماد الكروت ورفعها إلى الراوتر بنجاح! يمكنك الآن الطباعة أو الحفظ.'),
          backgroundColor: AppColors.success,
          duration: Duration(seconds: 4),
        ),
      );
    }
  }

  Future<Uint8List> _buildPdfData(List<VoucherCardData> vouchers) async {
    final key =
        '${vouchers.length}_${vouchers.first.username}_${vouchers.last.serialNumber}_${_selectedLayout.name}_${_selectedTemplate?.id}_${_selectedTemplate?.configJson?.hashCode}_${_cardsPerRow}_${_cardsPerPage}_${_showQrCode}_$_showPageNumbers';
    if (_cachedPdfBytes != null && _cachedPdfKey == key) {
      return _cachedPdfBytes!;
    }

    Uint8List result;
    switch (_selectedLayout) {
      case PrintLayoutType.a4Grid:
        result = await PdfGeneratorHelper.generateA4VouchersPdf(
          vouchers: vouchers,
          cardsPerRow: _cardsPerRow,
          cardsPerPage: _cardsPerPage,
          showQrCode: _showQrCode,
          showPageNumbers: _showPageNumbers,
          template: _selectedTemplate,
        );
        break;
      case PrintLayoutType.thermal58:
        result = await PdfGeneratorHelper.generateThermalReceiptsPdf(
          vouchers: vouchers,
          is80mm: false,
          showQrCode: _showQrCode,
          template: _selectedTemplate,
        );
        break;
      case PrintLayoutType.thermal80:
        result = await PdfGeneratorHelper.generateThermalReceiptsPdf(
          vouchers: vouchers,
          is80mm: true,
          showQrCode: _showQrCode,
          template: _selectedTemplate,
        );
        break;
    }

    _cachedPdfBytes = result;
    _cachedPdfKey = key;
    return result;
  }

  void _showLayoutSettingsDialog(BuildContext context) {
    final templates =
        ref.read(voucherTemplatesStreamProvider).valueOrNull ?? [];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إعدادات وقالب الطباعة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (templates.isNotEmpty) ...[
                  DropdownButtonFormField<VoucherTemplatesTableData>(
                    decoration: const InputDecoration(
                      labelText: 'اختر قالب التصميم',
                      prefixIcon: Icon(Icons.palette_outlined),
                    ),
                    value: templates.any((t) => t.id == _selectedTemplate?.id)
                        ? templates
                            .firstWhere((t) => t.id == _selectedTemplate?.id)
                        : null,
                    items: templates.map((t) {
                      return DropdownMenuItem(
                        value: t,
                        child: Text(
                          '${t.name} (${t.paperSize})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => _applyTemplateSelection(val));
                        setState(() => _applyTemplateSelection(val));
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                Builder(builder: (context) {
                  final rowChoices = <int>{2, 3, 4, 5, _cardsPerRow}.toList()
                    ..sort();
                  const rowLabels = <int, String>{
                    2: 'كرتان في الصف (2)',
                    3: '3 كروت في الصف (مستحسن)',
                    4: '4 كروت في الصف (4)',
                    5: '5 كروت في الصف (مكثف)',
                  };
                  return DropdownButtonFormField<int>(
                    decoration:
                        const InputDecoration(labelText: 'عدد الكروت في كل صف'),
                    value: _cardsPerRow,
                    items: rowChoices
                        .map((v) => DropdownMenuItem(
                              value: v,
                              child: Text(rowLabels[v] ?? '$v كروت في الصف'),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => _cardsPerRow = val);
                        setState(() {
                          _cardsPerRow = val;
                          _syncTemplateWithCurrentLayout();
                          _cachedPdfBytes = null;
                        });
                      }
                    },
                  );
                }),
                const SizedBox(height: 12),
                Builder(builder: (context) {
                  final pageChoices =
                      <int>{8, 12, 18, 24, 40, 50, _cardsPerPage}.toList()
                        ..sort();
                  const pageLabels = <int, String>{
                    8: '8 كروت بالصفحة',
                    12: '12 كرت بالصفحة (مستحسن)',
                    18: '18 كرت بالصفحة',
                    24: '24 كرت بالصفحة (موفر ورق)',
                    40: '40 كرت بالصفحة (كميات كبيرة)',
                    50: '50 كرت بالصفحة (طباعة 5000+)',
                  };
                  return DropdownButtonFormField<int>(
                    decoration: const InputDecoration(
                        labelText: 'إجمالي الكروت في الصفحة'),
                    value: _cardsPerPage,
                    items: pageChoices
                        .map((v) => DropdownMenuItem(
                              value: v,
                              child:
                                  Text(pageLabels[v] ?? '$v كرت بالصفحة'),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => _cardsPerPage = val);
                        setState(() {
                          _cardsPerPage = val;
                          _syncTemplateWithCurrentLayout();
                          _cachedPdfBytes = null;
                        });
                      }
                    },
                  );
                }),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إظهار رمز الاستجابة السريعة (QR Code)'),
                  value: _showQrCode,
                  onChanged: (val) {
                    setDialogState(() => _showQrCode = val ?? true);
                    setState(() {
                      _showQrCode = val ?? true;
                      _syncTemplateWithCurrentLayout();
                      _cachedPdfBytes = null;
                    });
                  },
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إظهار ترقيم الصفحات (صفحة X من Y)'),
                  value: _showPageNumbers,
                  onChanged: (val) {
                    setDialogState(() => _showPageNumbers = val ?? true);
                    setState(() {
                      _showPageNumbers = val ?? true;
                      _syncTemplateWithCurrentLayout();
                      _cachedPdfBytes = null;
                    });
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق وتطبيق'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live Upload Progress Modal showing real elapsed time, uploaded/total count,
/// current card code, MikroTik CPU reading, and a safe cancel action.
class _UploadProgressModal extends ConsumerStatefulWidget {
  const _UploadProgressModal();

  @override
  ConsumerState<_UploadProgressModal> createState() =>
      _UploadProgressModalState();
}

class _UploadProgressModalState extends ConsumerState<_UploadProgressModal> {
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _stopwatch.start();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _stopwatch.stop();
    super.dispose();
  }

  String _formatElapsed(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(vouchersControllerProvider);
    final total = st.totalCount > 0 ? st.totalCount : st.currentVouchers.length;
    final done = st.uploadedCount.clamp(0, total);
    final pct = total > 0
        ? ((st.uploadProgress * 100).round().clamp(done > 0 ? 1 : 0, 100))
        : 0;
    final currentCard = (done > 0 && done <= st.currentVouchers.length)
        ? st.currentVouchers[done - 1].username
        : (st.currentVouchers.isNotEmpty
            ? st.currentVouchers.first.username
            : '');

    return PopScope(
      canPop: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.cloud_upload_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'جاري رفع الكروت للراوتر',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _formatElapsed(_stopwatch.elapsed),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'تم إضافة $done / $total',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                Text(
                  '$pct%',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: total > 0 ? st.uploadProgress.clamp(0.01, 1.0) : null,
                minHeight: 10,
                backgroundColor: Colors.grey.withValues(alpha: 0.2),
                valueColor:
                    const AlwaysStoppedAnimation<Color>(AppColors.addGreen),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الوقت المستغرق: ${_formatElapsed(_stopwatch.elapsed)}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                if (st.routerCpuLoad != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: (st.routerCpuLoad! > 70
                              ? AppColors.danger
                              : AppColors.addGreen)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'CPU: ${st.routerCpuLoad}%',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: st.routerCpuLoad! > 70
                            ? AppColors.danger
                            : AppColors.addGreen,
                      ),
                    ),
                  ),
              ],
            ),
            if (currentCard.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'الكرت الحالي: $currentCard',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: st.isCancelled
                ? null
                : () => ref
                    .read(vouchersControllerProvider.notifier)
                    .cancelGeneration(),
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: Text(st.isCancelled ? 'جاري الإيقاف...' : 'إيقاف الرفع'),
          ),
        ],
      ),
    );
  }
}
