import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/constants/app_colors.dart';

/// Smart 4-octet IPv4 input field (`10 . 0 . 0 . 1`) inspired by MKCards:
/// - Automatically moves focus to the next octet after 3 digits or `.`
/// - Supports pasting a complete IPv4 address (e.g. `192.168.88.1`)
/// - Keeps a synchronized [TextEditingController] holding the joined IPv4 string
class IpOctetInput extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  const IpOctetInput({
    super.key,
    required this.controller,
    this.onChanged,
  });

  @override
  State<IpOctetInput> createState() => _IpOctetInputState();
}

class _IpOctetInputState extends State<IpOctetInput> {
  late final List<TextEditingController> _octets;
  late final List<FocusNode> _nodes;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _octets = List.generate(4, (_) => TextEditingController());
    _nodes = List.generate(4, (_) => FocusNode());
    _applyFromExternal(widget.controller.text);
    widget.controller.addListener(_handleExternalControllerChange);
  }

  void _handleExternalControllerChange() {
    if (_isSyncing) return;
    final joined = _octets.map((c) => c.text.trim()).join('.');
    if (widget.controller.text.trim() != joined) {
      _applyFromExternal(widget.controller.text);
    }
  }

  void _applyFromExternal(String raw) {
    final parts = raw.trim().split('.');
    _isSyncing = true;
    for (int i = 0; i < 4; i++) {
      final val = i < parts.length ? parts[i].replaceAll(RegExp(r'[^0-9]'), '') : '';
      final clamped = val.length > 3 ? val.substring(0, 3) : val;
      if (_octets[i].text != clamped) {
        _octets[i].text = clamped;
      }
    }
    _isSyncing = false;
  }

  void _emitJoined() {
    _isSyncing = true;
    final joined = _octets.map((c) => c.text.trim()).join('.');
    widget.controller.text = joined;
    _isSyncing = false;
    widget.onChanged?.call(joined);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleExternalControllerChange);
    for (final c in _octets) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'العنوان (IP)',
            style: TextStyle(
              fontSize: 11,
              color: theme.textTheme.bodySmall?.color ?? AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lan_outlined,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 6),
                for (int i = 0; i < 4; i++) ...[
                  Expanded(
                    child: TextField(
                      controller: _octets[i],
                      focusNode: _nodes[i],
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 4),
                        hintText: '0',
                        filled: false,
                      ),
                      onChanged: (val) {
                        if (val.contains('.')) {
                          final pasted = val.split('.');
                          if (pasted.length >= 4) {
                            _applyFromExternal(val);
                            _emitJoined();
                            _nodes[3].requestFocus();
                            return;
                          }
                          final clean = val.replaceAll('.', '');
                          _octets[i].text =
                              clean.length > 3 ? clean.substring(0, 3) : clean;
                          _octets[i].selection = TextSelection.collapsed(
                              offset: _octets[i].text.length);
                          if (i < 3) _nodes[i + 1].requestFocus();
                        } else if (val.length > 3) {
                          _octets[i].text = val.substring(0, 3);
                          _octets[i].selection =
                              const TextSelection.collapsed(offset: 3);
                        }

                        final parsed = int.tryParse(_octets[i].text);
                        if (parsed != null && parsed > 255) {
                          _octets[i].text = '255';
                          _octets[i].selection =
                              const TextSelection.collapsed(offset: 3);
                        }

                        _emitJoined();
                        if (_octets[i].text.length == 3 && i < 3) {
                          _nodes[i + 1].requestFocus();
                        }
                      },
                    ),
                  ),
                  if (i < 3)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        '•',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
