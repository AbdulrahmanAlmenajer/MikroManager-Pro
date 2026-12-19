import 'dart:async';
import 'routeros_exceptions.dart';

class RawSocketTransport {
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    throw UnsupportedError('Raw TCP sockets are not supported on Web.');
  }

  void add(List<int> bytes) {}

  Future<dynamic> flush() async {}

  void destroy() {}

  static Future<RawSocketTransport> connect({
    required String host,
    required int port,
    required bool useSsl,
    required bool acceptSelfSigned,
    required String? pinnedSha256,
    required Duration timeout,
    required void Function(String sha256Hex) onCertificateObserved,
  }) async {
    throw RouterOsPortClosedException(
      'اتصال TCP Socket الخام (منفذ $port) غير متاح داخل المتصفح؛ استخدم REST API (v7) أو وضع المعاينة التجريبي.',
    );
  }

  static Future<bool> probeTcpPort(
    String host,
    int port,
    Duration timeout,
  ) async {
    return false;
  }
}
