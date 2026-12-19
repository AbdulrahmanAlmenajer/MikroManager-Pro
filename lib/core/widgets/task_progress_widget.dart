import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

class TaskProgressState {
  final int currentStage;
  final int totalStages;
  final String stageTitle;
  final String? detailText;
  final double? progressPercent; // 0.01 to 1.0, null = indeterminate
  final bool isCancelling;
  final bool isCancelled;
  final bool isError;
  final bool isCompleted;

  const TaskProgressState({
    this.currentStage = 1,
    this.totalStages = 3,
    required this.stageTitle,
    this.detailText,
    this.progressPercent,
    this.isCancelling = false,
    this.isCancelled = false,
    this.isError = false,
    this.isCompleted = false,
  });

  TaskProgressState copyWith({
    int? currentStage,
    int? totalStages,
    String? stageTitle,
    String? detailText,
    double? progressPercent,
    bool? isCancelling,
    bool? isCancelled,
    bool? isError,
    bool? isCompleted,
  }) {
    return TaskProgressState(
      currentStage: currentStage ?? this.currentStage,
      totalStages: totalStages ?? this.totalStages,
      stageTitle: stageTitle ?? this.stageTitle,
      detailText: detailText ?? this.detailText,
      progressPercent: progressPercent ?? this.progressPercent,
      isCancelling: isCancelling ?? this.isCancelling,
      isCancelled: isCancelled ?? this.isCancelled,
      isError: isError ?? this.isError,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }
}

/// Unified cancellable progress banner for heavy operations
class AppTaskProgressBanner extends StatelessWidget {
  final TaskProgressState progress;
  final VoidCallback? onCancel;

  const AppTaskProgressBanner({
    super.key,
    required this.progress,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final percentVal = progress.progressPercent?.clamp(0.0, 1.0);
    final int? roundedPercent = percentVal != null
        ? (progress.isCompleted
            ? 100
            : (percentVal * 100).round().clamp(1, 99))
        : null;
    final percentText = roundedPercent != null ? '$roundedPercent%' : null;
    final accentColor = progress.isError
        ? AppColors.danger
        : progress.isCancelled
            ? AppColors.warning
            : progress.isCompleted
                ? AppColors.addGreen
                : AppColors.cyanAccent;

    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    progress.isError
                        ? 'فشلت العملية'
                        : progress.isCancelled
                            ? 'تم الإلغاء'
                            : progress.isCompleted
                                ? 'مكتمل'
                                : 'المرحلة ${progress.currentStage} من ${progress.totalStages}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    progress.stageTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (percentText != null)
                  Text(
                    percentText,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: accentColor,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: percentVal,
                minHeight: 6,
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF1E293B)
                    : Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
            if (progress.detailText != null ||
                (onCancel != null &&
                    !progress.isCompleted &&
                    !progress.isError &&
                    !progress.isCancelled)) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      progress.detailText ?? '',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onCancel != null &&
                      !progress.isCompleted &&
                      !progress.isError &&
                      !progress.isCancelled)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: progress.isCancelling ? null : onCancel,
                      icon: progress.isCancelling
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.danger,
                              ),
                            )
                          : const Icon(Icons.cancel_outlined, size: 16),
                      label: Text(
                        progress.isCancelling
                            ? 'جاري الإلغاء...'
                            : 'إلغاء المهمة',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
