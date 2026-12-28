/// Utilities for parsing MikroTik RouterOS v6 & v7 dates, uptimes, and byte totals.
class MikrotikDateParser {
  static int calculateCounterDelta(int current, int previous) {
    if (previous < 0 || current < 0) return 0;
    if (current >= previous) return current - previous;
    return current;
  }
  static const Map<String, int> _months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  /// Parses RouterOS timestamps such as:
  /// - v6: `nov/29/2026 14:22:10` or `mar/05/2026`
  /// - v7: `2026-11-29 14:22:10` or ISO-8601 `2026-11-29T14:22:10`
  static DateTime? parseDateTime(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty || s == '-' || s == 'none' || s == 'never') return null;

    // 1. Standard ISO / v7 yyyy-MM-dd[ HH:mm:ss[.fff]]
    final normalizedIso = s.contains(' ') && !s.contains('/')
        ? s.replaceFirst(' ', 'T')
        : s;
    final direct = DateTime.tryParse(normalizedIso);
    if (direct != null) return direct;

    // 2. MikroTik v6 format: mmm/dd/yyyy[ HH:mm[:ss[.fff]]]
    final match = RegExp(
      r'^([a-zA-Z]{3})/(\d{1,2})/(\d{2,4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?)?$',
    ).firstMatch(s);
    if (match != null) {
      final month = _months[match.group(1)!.toLowerCase()];
      final day = int.tryParse(match.group(2)!);
      var year = int.tryParse(match.group(3)!);
      if (month == null || day == null || year == null) return null;
      if (year < 100) year += 2000;
      final hour = int.tryParse(match.group(4) ?? '0') ?? 0;
      final min = int.tryParse(match.group(5) ?? '0') ?? 0;
      final sec = int.tryParse(match.group(6) ?? '0') ?? 0;
      return DateTime(year, month, day, hour, min, sec);
    }

    // 3. Slash numeric format: yyyy/MM/dd[ HH:mm[:ss]]
    final slashIso = RegExp(
      r'^(\d{4})/(\d{1,2})/(\d{1,2})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
    ).firstMatch(s);
    if (slashIso != null) {
      final year = int.tryParse(slashIso.group(1)!);
      final month = int.tryParse(slashIso.group(2)!);
      final day = int.tryParse(slashIso.group(3)!);
      if (year != null && month != null && day != null) {
        final hour = int.tryParse(slashIso.group(4) ?? '0') ?? 0;
        final min = int.tryParse(slashIso.group(5) ?? '0') ?? 0;
        final sec = int.tryParse(slashIso.group(6) ?? '0') ?? 0;
        return DateTime(year, month, day, hour, min, sec);
      }
    }

    // 4. MikroTik v6 current-year format: mmm/dd HH:mm[:ss]
    final shortYearMatch = RegExp(
      r'^([a-zA-Z]{3})/(\d{1,2})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?$',
    ).firstMatch(s);
    if (shortYearMatch != null) {
      final month = _months[shortYearMatch.group(1)!.toLowerCase()];
      final day = int.tryParse(shortYearMatch.group(2)!);
      if (month == null || day == null) return null;
      final now = DateTime.now();
      final hour = int.tryParse(shortYearMatch.group(3) ?? '0') ?? 0;
      final min = int.tryParse(shortYearMatch.group(4) ?? '0') ?? 0;
      final sec = int.tryParse(shortYearMatch.group(5) ?? '0') ?? 0;
      return DateTime(now.year, month, day, hour, min, sec);
    }

    // 5. MikroTik v6 same-day time-only format: HH:mm:ss
    final timeOnlyMatch =
        RegExp(r'^(\d{1,2}):(\d{2}):(\d{2})(?:\.\d+)?$').firstMatch(s);
    if (timeOnlyMatch != null) {
      final now = DateTime.now();
      final hour = int.tryParse(timeOnlyMatch.group(1) ?? '0') ?? 0;
      final min = int.tryParse(timeOnlyMatch.group(2) ?? '0') ?? 0;
      final sec = int.tryParse(timeOnlyMatch.group(3) ?? '0') ?? 0;
      if (hour >= 0 && hour < 24 && min >= 0 && min < 60 && sec >= 0 && sec < 60) {
        return DateTime(now.year, now.month, now.day, hour, min, sec);
      }
    }

    return null;
  }

  /// Parses RouterOS duration strings like `1w2d3h4m5s` into total seconds.
  static int parseUptimeSeconds(String? raw) {
    if (raw == null || raw.isEmpty) return 0;
    var total = 0;
    final regex = RegExp(r'(\d+)([wdhms])');
    for (final m in regex.allMatches(raw.toLowerCase())) {
      final val = int.tryParse(m.group(1) ?? '0') ?? 0;
      switch (m.group(2)) {
        case 'w':
          total += val * 7 * 86400;
          break;
        case 'd':
          total += val * 86400;
          break;
        case 'h':
          total += val * 3600;
          break;
        case 'm':
          total += val * 60;
          break;
        case 's':
          total += val;
          break;
      }
    }
    return total;
  }

  /// Formats bytes cleanly into MB or GB string (`1.45 GB` or `320.5 MB`).
  static String formatDataSize(int totalBytes) {
    if (totalBytes <= 0) return '0.00 GB';
    const bytesPerGb = 1024 * 1024 * 1024;
    const bytesPerMb = 1024 * 1024;
    if (totalBytes >= bytesPerGb) {
      return '${(totalBytes / bytesPerGb).toStringAsFixed(2)} GB';
    }
    if (totalBytes >= bytesPerMb) {
      final mb = totalBytes / bytesPerMb;
      if (mb >= 100) {
        return '${(totalBytes / bytesPerGb).toStringAsFixed(2)} GB';
      }
      return '${mb.toStringAsFixed(1)} MB';
    }
    return '${(totalBytes / 1024).toStringAsFixed(0)} KB';
  }

  /// Always formats in Gigabytes (`1.45 GB`) for unified GB totals.
  static String formatGigabytes(int totalBytes, {int decimals = 2}) {
    if (totalBytes <= 0) return '0.${'0' * decimals} GB';
    final gb = totalBytes / (1024 * 1024 * 1024);
    return '${gb.toStringAsFixed(decimals)} GB';
  }

  /// Formats seconds into clean `HH:mm:ss` or `Xd HH:mm:ss` string.
  static String formatDurationHms(int totalSeconds) {
    if (totalSeconds <= 0) return '00:00:00';
    final days = totalSeconds ~/ 86400;
    final rem = totalSeconds % 86400;
    final hours = (rem ~/ 3600).toString().padLeft(2, '0');
    final mins = ((rem % 3600) ~/ 60).toString().padLeft(2, '0');
    final secs = (rem % 60).toString().padLeft(2, '0');
    if (days > 0) {
      return '${days}d $hours:$mins:$secs';
    }
    return '$hours:$mins:$secs';
  }

  /// Computes remaining time from [sessionTimeLeft] or `[limitUptime] - [uptimeUsed]`.
  static String computeRemainingTime({
    String? sessionTimeLeft,
    String? limitUptime,
    String? uptimeUsed,
  }) {
    final direct = sessionTimeLeft?.trim() ?? '';
    if (direct.isNotEmpty && direct != '-' && direct != '0s') {
      final sec = parseUptimeSeconds(direct);
      return sec > 0 ? formatDurationHms(sec) : direct;
    }
    final limitSec = parseUptimeSeconds(limitUptime);
    if (limitSec <= 0) return 'غير محدد';
    final usedSec = parseUptimeSeconds(uptimeUsed);
    final remaining = (limitSec - usedSec).clamp(0, limitSec);
    return formatDurationHms(remaining);
  }
}
