import 'dart:async';
import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Sleek unified operation progress card matching modern operator dashboards:
/// - Rotating sync icon badge
/// - Clear Arabic title, subtitle & safety hint
/// - Real progress bar (1% -> 100%, or indeterminate when unknown)
/// - Live elapsed timer (`الوقت المستغرق: MM:SS`)
/// - Optional extra status pill (e.g. uploaded count / CPU%) & Cancel button
class OperationProgressCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final String hint;
  final double? progress; // 0.0..1.0 or null for indeterminate
  final String? badgeText;
  final int? cpuPercent;
  final VoidCallback? onCancel;
  final String cancelLabel;
  final Color? accentColor;

  const OperationProgressCard({
    super.key,
    required this.title,
    this.subtitle = 'جارِ تجهيز البيانات...',
    this.hint = 'يرجى الانتظار وعدم إغلاق التطبيق حتى تنتهي العملية.',
    this.progress,
    this.badgeText,
    this.cpuPercent,
    this.onCancel,
    this.cancelLabel = 'إيقاف العملية',
    this.accentColor,
  });

  @override
  State<OperationProgressCard> createState() => _OperationProgressCardState();
}

class _OperationProgressCardState extends State<OperationProgressCard>
    with SingleTickerProviderStateMixin {
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  late final AnimationController _spinCtrl;

  @override
  void initState() {
    super.initState();
    _stopwatch.start();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _stopwatch.stop();
    _spinCtrl.dispose();
    super.dispose();
  }

  static String formatElapsed(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final pct = widget.progress != null
        ? (widget.progress! * 100).round().clamp(1, 100)
        : null;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Material(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF334155)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Row: Sync Icon Badge + Title/Subtitle/Hint
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Center(
                      child: RotationTransition(
                        turns: _spinCtrl,
                        child: Icon(
                          Icons.sync_rounded,
                          color: accent,
                          size: 26,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.subtitle,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.hint,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? Colors.white60
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (pct != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$pct%',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: accent,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Smooth Rounded Progress Bar
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: widget.progress?.clamp(0.01, 1.0),
                  minHeight: 7,
                  backgroundColor: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                ),
              ),
              const SizedBox(height: 14),

              // Elapsed Timer Pill (matches reference screenshot)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFCBD5E1),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 18,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'الوقت المستغرق: ${formatElapsed(_stopwatch.elapsed)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'monospace',
                        color: isDark
                            ? Colors.white
                            : const Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),

              if (widget.badgeText != null || widget.cpuPercent != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (widget.badgeText != null &&
                        widget.badgeText!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          widget.badgeText!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                      ),
                    if (widget.cpuPercent != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (widget.cpuPercent! > 70
                                  ? AppColors.danger
                                  : AppColors.addGreen)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'CPU: ${widget.cpuPercent}%',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: widget.cpuPercent! > 70
                                ? AppColors.danger
                                : AppColors.addGreen,
                          ),
                        ),
                      ),
                  ],
                ),
              ],

              if (widget.onCancel != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: widget.onCancel,
                    icon: const Icon(Icons.stop_circle_outlined, size: 17),
                    label: Text(
                      widget.cancelLabel,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered dimmed overlay wrapping [OperationProgressCard] for inline screens.
class OperationProgressOverlay extends StatelessWidget {
  final String title;
  final String subtitle;
  final String hint;
  final double? progress;
  final String? badgeText;
  final int? cpuPercent;
  final VoidCallback? onCancel;
  final String cancelLabel;
  final Color? accentColor;

  const OperationProgressOverlay({
    super.key,
    required this.title,
    this.subtitle = 'جارِ تجهيز البيانات...',
    this.hint = 'يرجى الانتظار وعدم إغلاق التطبيق حتى تنتهي العملية.',
    this.progress,
    this.badgeText,
    this.cpuPercent,
    this.onCancel,
    this.cancelLabel = 'إيقاف العملية',
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.38),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: OperationProgressCard(
            title: title,
            subtitle: subtitle,
            hint: hint,
            progress: progress,
            badgeText: badgeText,
            cpuPercent: cpuPercent,
            onCancel: onCancel,
            cancelLabel: cancelLabel,
            accentColor: accentColor,
          ),
        ),
      ),
    );
  }
}
