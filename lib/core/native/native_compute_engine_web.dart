/// Web fallback for NativeComputeEngine (runs pure Dart on browser).
class NativeComputeEngine {
  static bool get isRustLoaded => false;

  static int aggregatePeriodBytes({
    required List<int> dayEpochs,
    required List<int> bytesIn,
    required List<int> bytesOut,
    int startEpoch = -1,
    int endEpoch = -1,
  }) {
    var total = 0;
    for (var i = 0; i < dayEpochs.length; i++) {
      final d = dayEpochs[i];
      if (startEpoch >= 0 && d < startEpoch) continue;
      if (endEpoch >= 0 && d > endEpoch) continue;
      if (bytesIn[i] > 0) total += bytesIn[i];
      if (bytesOut[i] > 0) total += bytesOut[i];
    }
    return total;
  }

  static ({int cardsCount, double totalRevenue}) aggregatePeriodSales({
    required List<int> firstSeenEpochs,
    required List<double> prices,
    required List<bool> isApproxFlags,
    int startEpoch = -1,
    int endEpoch = -1,
    bool includeApprox = false,
  }) {
    var count = 0;
    var rev = 0.0;
    for (var i = 0; i < firstSeenEpochs.length; i++) {
      if (!includeApprox && isApproxFlags[i]) continue;
      final t = firstSeenEpochs[i];
      if (startEpoch >= 0 && t < startEpoch) continue;
      if (endEpoch >= 0 && t > endEpoch) continue;
      count++;
      if (prices[i] > 0) rev += prices[i];
    }
    return (cardsCount: count, totalRevenue: rev);
  }

  static List<String>? generateUniqueCodesNative({
    required int seed,
    required int count,
    required int codeLength,
    required String charset,
  }) =>
      null;

  /// Aggregates `(dayEpoch, dlBytes, ulBytes)` rows into unique day totals.
  static Map<int, int> bucketSessionsByDay({
    required List<int> dayEpochs,
    required List<int> dlBytes,
    required List<int> ulBytes,
  }) {
    final result = <int, int>{};
    for (var i = 0; i < dayEpochs.length; i++) {
      final sum = (dlBytes[i] > 0 ? dlBytes[i] : 0) +
          (ulBytes[i] > 0 ? ulBytes[i] : 0);
      if (sum <= 0) continue;
      result[dayEpochs[i]] = (result[dayEpochs[i]] ?? 0) + sum;
    }
    return result;
  }
}
