import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

typedef _VersionNative = ffi.Uint32 Function();
typedef _VersionDart = int Function();

typedef _AllocI64Native = ffi.Pointer<ffi.Int64> Function(ffi.Size len);
typedef _AllocI64Dart = ffi.Pointer<ffi.Int64> Function(int len);

typedef _FreeI64Native = ffi.Void Function(
    ffi.Pointer<ffi.Int64> ptr, ffi.Size len);
typedef _FreeI64Dart = void Function(ffi.Pointer<ffi.Int64> ptr, int len);

typedef _AllocU8Native = ffi.Pointer<ffi.Uint8> Function(ffi.Size len);
typedef _AllocU8Dart = ffi.Pointer<ffi.Uint8> Function(int len);

typedef _FreeU8Native = ffi.Void Function(
    ffi.Pointer<ffi.Uint8> ptr, ffi.Size len);
typedef _FreeU8Dart = void Function(ffi.Pointer<ffi.Uint8> ptr, int len);

typedef _AggregateBytesNative = ffi.Int64 Function(
  ffi.Pointer<ffi.Int64> dayEpochs,
  ffi.Pointer<ffi.Int64> bytesIn,
  ffi.Pointer<ffi.Int64> bytesOut,
  ffi.Size len,
  ffi.Int64 startEpoch,
  ffi.Int64 endEpoch,
);
typedef _AggregateBytesDart = int Function(
  ffi.Pointer<ffi.Int64> dayEpochs,
  ffi.Pointer<ffi.Int64> bytesIn,
  ffi.Pointer<ffi.Int64> bytesOut,
  int len,
  int startEpoch,
  int endEpoch,
);

typedef _AggregateSalesNative = ffi.Void Function(
  ffi.Pointer<ffi.Int64> firstSeenEpochs,
  ffi.Pointer<ffi.Int64> pricesCents,
  ffi.Pointer<ffi.Uint8> isApproxFlags,
  ffi.Size len,
  ffi.Int64 startEpoch,
  ffi.Int64 endEpoch,
  ffi.Uint8 includeApprox,
  ffi.Pointer<ffi.Int64> outCardsCount,
  ffi.Pointer<ffi.Int64> outRevenueCents,
);
typedef _AggregateSalesDart = void Function(
  ffi.Pointer<ffi.Int64> firstSeenEpochs,
  ffi.Pointer<ffi.Int64> pricesCents,
  ffi.Pointer<ffi.Uint8> isApproxFlags,
  int len,
  int startEpoch,
  int endEpoch,
  int includeApprox,
  ffi.Pointer<ffi.Int64> outCardsCount,
  ffi.Pointer<ffi.Int64> outRevenueCents,
);

typedef _GenCodesNative = ffi.Size Function(
  ffi.Uint64 seed,
  ffi.Size count,
  ffi.Size codeLen,
  ffi.Pointer<ffi.Uint8> charsetPtr,
  ffi.Size charsetLen,
  ffi.Pointer<ffi.Uint8> outBuf,
  ffi.Size outCap,
);
typedef _GenCodesDart = int Function(
  int seed,
  int count,
  int codeLen,
  ffi.Pointer<ffi.Uint8> charsetPtr,
  int charsetLen,
  ffi.Pointer<ffi.Uint8> outBuf,
  int outCap,
);

typedef _BucketSessionsNative = ffi.Size Function(
  ffi.Pointer<ffi.Int64> dayEpochs,
  ffi.Pointer<ffi.Int64> dlBytes,
  ffi.Pointer<ffi.Int64> ulBytes,
  ffi.Size len,
  ffi.Pointer<ffi.Int64> outDays,
  ffi.Pointer<ffi.Int64> outTotals,
  ffi.Size outCap,
);
typedef _BucketSessionsDart = int Function(
  ffi.Pointer<ffi.Int64> dayEpochs,
  ffi.Pointer<ffi.Int64> dlBytes,
  ffi.Pointer<ffi.Int64> ulBytes,
  int len,
  ffi.Pointer<ffi.Int64> outDays,
  ffi.Pointer<ffi.Int64> outTotals,
  int outCap,
);

/// Native Rust FFI bridge (`rust/mikromanager_core`) with automatic graceful
/// fallback to pure Dart when running on hosts without a bundled native binary.
class NativeComputeEngine {
  static ffi.DynamicLibrary? _lib;
  static bool _attemptedLoad = false;
  static _AllocI64Dart? _allocI64;
  static _FreeI64Dart? _freeI64;
  static _AllocU8Dart? _allocU8;
  static _FreeU8Dart? _freeU8;
  static _AggregateBytesDart? _aggregateBytesFn;
  static _AggregateSalesDart? _aggregateSalesFn;
  static _GenCodesDart? _genCodesFn;
  static _BucketSessionsDart? _bucketSessionsFn;

  static void _ensureLoaded() {
    if (_attemptedLoad) return;
    _attemptedLoad = true;
    try {
      final libName = Platform.isAndroid || Platform.isLinux
          ? 'libmikromanager_core.so'
          : Platform.isWindows
              ? 'mikromanager_core.dll'
              : Platform.isMacOS
                  ? 'libmikromanager_core.dylib'
                  : '';
      if (libName.isEmpty) return;
      final lib = ffi.DynamicLibrary.open(libName);
      final versionFn =
          lib.lookupFunction<_VersionNative, _VersionDart>('mm_engine_version');
      if (versionFn() >= 100) {
        _lib = lib;
        _allocI64 =
            lib.lookupFunction<_AllocI64Native, _AllocI64Dart>('mm_alloc_i64');
        _freeI64 =
            lib.lookupFunction<_FreeI64Native, _FreeI64Dart>('mm_free_i64');
        _allocU8 =
            lib.lookupFunction<_AllocU8Native, _AllocU8Dart>('mm_alloc_u8');
        _freeU8 = lib.lookupFunction<_FreeU8Native, _FreeU8Dart>('mm_free_u8');
        _aggregateBytesFn = lib.lookupFunction<_AggregateBytesNative,
            _AggregateBytesDart>('mm_aggregate_period_bytes');
        _aggregateSalesFn = lib.lookupFunction<_AggregateSalesNative,
            _AggregateSalesDart>('mm_aggregate_period_sales');
        _genCodesFn = lib.lookupFunction<_GenCodesNative, _GenCodesDart>(
            'mm_generate_unique_codes');
        try {
          _bucketSessionsFn =
              lib.lookupFunction<_BucketSessionsNative, _BucketSessionsDart>(
                  'mm_bucket_sessions_by_day');
        } catch (_) {
          _bucketSessionsFn = null;
        }
      }
    } catch (_) {
      _lib = null;
    }
  }

  static bool get isRustLoaded {
    _ensureLoaded();
    return _lib != null;
  }

  /// Aggregates byte counters across `[startEpoch, endEpoch]` in native Rust when available.
  static int aggregatePeriodBytes({
    required List<int> dayEpochs,
    required List<int> bytesIn,
    required List<int> bytesOut,
    int startEpoch = -1,
    int endEpoch = -1,
  }) {
    final len = dayEpochs.length;
    if (len == 0) return 0;

    _ensureLoaded();
    final fn = _aggregateBytesFn;
    final alloc = _allocI64;
    final free = _freeI64;
    if (fn != null && alloc != null && free != null) {
      try {
        final pDays = alloc(len);
        final pIn = alloc(len);
        final pOut = alloc(len);
        try {
          if (pDays != ffi.nullptr &&
              pIn != ffi.nullptr &&
              pOut != ffi.nullptr) {
            pDays.asTypedList(len).setAll(0, dayEpochs);
            pIn.asTypedList(len).setAll(0, bytesIn);
            pOut.asTypedList(len).setAll(0, bytesOut);
            return fn(pDays, pIn, pOut, len, startEpoch, endEpoch);
          }
        } finally {
          free(pDays, len);
          free(pIn, len);
          free(pOut, len);
        }
      } catch (_) {
        // Fall through to safe Dart implementation if native FFI fails on any ABI
      }
    }

    var total = 0;
    for (var i = 0; i < len; i++) {
      final d = dayEpochs[i];
      if (startEpoch >= 0 && d < startEpoch) continue;
      if (endEpoch >= 0 && d > endEpoch) continue;
      if (bytesIn[i] > 0) total += bytesIn[i];
      if (bytesOut[i] > 0) total += bytesOut[i];
    }
    return total;
  }

  /// Aggregates card counts and total revenue across `[startEpoch, endEpoch]` in native Rust.
  static ({int cardsCount, double totalRevenue}) aggregatePeriodSales({
    required List<int> firstSeenEpochs,
    required List<double> prices,
    required List<bool> isApproxFlags,
    int startEpoch = -1,
    int endEpoch = -1,
    bool includeApprox = false,
  }) {
    final len = firstSeenEpochs.length;
    if (len == 0) return (cardsCount: 0, totalRevenue: 0.0);

    _ensureLoaded();
    final fn = _aggregateSalesFn;
    final allocI64 = _allocI64;
    final freeI64 = _freeI64;
    final allocU8 = _allocU8;
    final freeU8 = _freeU8;
    if (fn != null &&
        allocI64 != null &&
        freeI64 != null &&
        allocU8 != null &&
        freeU8 != null) {
      try {
        final pEpochs = allocI64(len);
        final pPrices = allocI64(len);
        final pApprox = allocU8(len);
        final pOutCount = allocI64(1);
        final pOutRev = allocI64(1);
        try {
          if (pEpochs != ffi.nullptr &&
              pPrices != ffi.nullptr &&
              pApprox != ffi.nullptr &&
              pOutCount != ffi.nullptr &&
              pOutRev != ffi.nullptr) {
            final eList = pEpochs.asTypedList(len);
            final prList = pPrices.asTypedList(len);
            final apList = pApprox.asTypedList(len);
            for (var i = 0; i < len; i++) {
              eList[i] = firstSeenEpochs[i];
              prList[i] = (prices[i] * 100).round();
              apList[i] = isApproxFlags[i] ? 1 : 0;
            }
            fn(
              pEpochs,
              pPrices,
              pApprox,
              len,
              startEpoch,
              endEpoch,
              includeApprox ? 1 : 0,
              pOutCount,
              pOutRev,
            );
            return (
              cardsCount: pOutCount.value,
              totalRevenue: pOutRev.value / 100.0,
            );
          }
        } finally {
          freeI64(pEpochs, len);
          freeI64(pPrices, len);
          freeU8(pApprox, len);
          freeI64(pOutCount, 1);
          freeI64(pOutRev, 1);
        }
      } catch (_) {
        // Fall through to safe Dart implementation
      }
    }

    var count = 0;
    var rev = 0.0;
    for (var i = 0; i < len; i++) {
      if (!includeApprox && isApproxFlags[i]) continue;
      final t = firstSeenEpochs[i];
      if (startEpoch >= 0 && t < startEpoch) continue;
      if (endEpoch >= 0 && t > endEpoch) continue;
      count++;
      if (prices[i] > 0) rev += prices[i];
    }
    return (cardsCount: count, totalRevenue: rev);
  }

  /// Generates `count` unique codes from `charset` in native Rust (`null` if Rust not loaded).
  static List<String>? generateUniqueCodesNative({
    required int seed,
    required int count,
    required int codeLength,
    required String charset,
  }) {
    _ensureLoaded();
    final fn = _genCodesFn;
    final alloc = _allocU8;
    final free = _freeU8;
    if (fn == null || alloc == null || free == null) return null;

    try {
      final charsetBytes = ascii.encode(charset);
      final outCap = count * (codeLength + 1);
      final pCharset = alloc(charsetBytes.length);
      final pOut = alloc(outCap);
      try {
        if (pCharset == ffi.nullptr || pOut == ffi.nullptr) return null;
        pCharset.asTypedList(charsetBytes.length).setAll(0, charsetBytes);
        final written = fn(
          seed,
          count,
          codeLength,
          pCharset,
          charsetBytes.length,
          pOut,
          outCap,
        );
        if (written <= 0) return null;
        final raw = ascii.decode(pOut.asTypedList(written));
        return raw.split('\n').where((s) => s.isNotEmpty).toList();
      } finally {
        free(pCharset, charsetBytes.length);
        free(pOut, outCap);
      }
    } catch (_) {
      return null;
    }
  }

  /// Aggregates `(dayEpoch, dlBytes, ulBytes)` session rows into unique day totals
  /// in native Rust (v1.1.0+) with automatic pure-Dart fallback.
  static Map<int, int> bucketSessionsByDay({
    required List<int> dayEpochs,
    required List<int> dlBytes,
    required List<int> ulBytes,
  }) {
    final len = dayEpochs.length;
    if (len == 0) return const {};

    _ensureLoaded();
    final fn = _bucketSessionsFn;
    final alloc = _allocI64;
    final free = _freeI64;
    if (fn != null && alloc != null && free != null) {
      try {
        final outCap = len < 4096 ? len : 4096;
        final pDays = alloc(len);
        final pDl = alloc(len);
        final pUl = alloc(len);
        final pOutDays = alloc(outCap);
        final pOutTotals = alloc(outCap);
        try {
          if (pDays != ffi.nullptr &&
              pDl != ffi.nullptr &&
              pUl != ffi.nullptr &&
              pOutDays != ffi.nullptr &&
              pOutTotals != ffi.nullptr) {
            pDays.asTypedList(len).setAll(0, dayEpochs);
            pDl.asTypedList(len).setAll(0, dlBytes);
            pUl.asTypedList(len).setAll(0, ulBytes);
            final written =
                fn(pDays, pDl, pUl, len, pOutDays, pOutTotals, outCap);
            final daysView = pOutDays.asTypedList(written);
            final totalsView = pOutTotals.asTypedList(written);
            final map = <int, int>{};
            for (var i = 0; i < written; i++) {
              map[daysView[i]] = totalsView[i];
            }
            return map;
          }
        } finally {
          free(pDays, len);
          free(pDl, len);
          free(pUl, len);
          free(pOutDays, outCap);
          free(pOutTotals, outCap);
        }
      } catch (_) {}
    }

    final result = <int, int>{};
    for (var i = 0; i < len; i++) {
      final sum = (dlBytes[i] > 0 ? dlBytes[i] : 0) +
          (ulBytes[i] > 0 ? ulBytes[i] : 0);
      if (sum <= 0) continue;
      result[dayEpochs[i]] = (result[dayEpochs[i]] ?? 0) + sum;
    }
    return result;
  }
}
