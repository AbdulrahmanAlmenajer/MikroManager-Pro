import 'package:dio/dio.dart';

void configureDioSsl({
  required Dio dio,
  required bool useSsl,
  required bool acceptSelfSigned,
  required String? pinnedSha256,
  required void Function(String sha256Hex) onCertificateObserved,
}) {
  // Browser TLS verification is managed directly by the browser runtime.
}
