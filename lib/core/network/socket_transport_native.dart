import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'routeros_exceptions.dart';

class RawSocketTransport {
  final Socket _socket;
  RawSocketTransport._(this._socket);

  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return _socket.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  void add(List<int> bytes) => _socket.add(bytes);

  Future<dynamic> flush() => _socket.flush();

  void destroy() => _socket.destroy();

  static Future<RawSocketTransport> connect({
    required String host,
    required int port,
    required bool useSsl,
    required bool acceptSelfSigned,
    required String? pinnedSha256,
    required Duration timeout,
    required void Function(String sha256Hex) onCertificateObserved,
  }) async {
    try {
      Socket socket;
      if (useSsl) {
        socket = await SecureSocket.connect(
          host,
          port,
          timeout: timeout,
          onBadCertificate: (cert) {
            final fingerprint = sha256.convert(cert.der).toString();
            onCertificateObserved(fingerprint);
            if (pinnedSha256 != null) {
              return pinnedSha256.toLowerCase() == fingerprint.toLowerCase();
            }
            return acceptSelfSigned;
          },
        );
      } else {
        socket = await Socket.connect(host, port, timeout: timeout);
      }
      return RawSocketTransport._(socket);
    } on SocketException catch (e) {
      final err = e.osError?.errorCode ?? 0;
      final msg = e.message.toLowerCase();
      if (err == 111 ||
          err == 10061 ||
          msg.contains('refused') ||
          msg.contains('closed')) {
        throw RouterOsPortClosedException(e.toString());
      } else if (err == 113 ||
          err == 10065 ||
          msg.contains('no route') ||
          msg.contains('unreachable')) {
        throw RouterOsUnreachableException(e.toString());
      }
      throw RouterOsPortClosedException(e.toString());
    } on TimeoutException catch (e) {
      throw RouterOsTimeoutException(e.toString());
    } on HandshakeException catch (e) {
      throw RouterOsTlsException(e.toString());
    } on TlsException catch (e) {
      throw RouterOsTlsException(e.toString());
    }
  }

  static Future<bool> probeTcpPort(
    String host,
    int port,
    Duration timeout,
  ) async {
    try {
      final s = await Socket.connect(host, port, timeout: timeout);
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }
}
