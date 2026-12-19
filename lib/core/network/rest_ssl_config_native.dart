import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

void configureDioSsl({
  required Dio dio,
  required bool useSsl,
  required bool acceptSelfSigned,
  required String? pinnedSha256,
  required void Function(String sha256Hex) onCertificateObserved,
}) {
  if (useSsl && acceptSelfSigned) {
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => HttpClient()
        ..badCertificateCallback = (certificate, host, port) {
          final fingerprint = sha256.convert(certificate.der).toString();
          onCertificateObserved(fingerprint);
          if (pinnedSha256 != null) {
            return pinnedSha256.toLowerCase() == fingerprint.toLowerCase();
          }
          return acceptSelfSigned;
        },
    );
  }
}
