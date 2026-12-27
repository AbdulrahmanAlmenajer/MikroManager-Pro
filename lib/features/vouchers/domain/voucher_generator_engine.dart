import 'dart:isolate';
import 'dart:math';
import '../../../core/native/native_compute_engine.dart';
import '../../../core/utils/pdf_generator_helper.dart';

enum VoucherCodeType {
  numeric, // 0-9
  alphanumeric, // 2-9, A-Z (excluding confusing 0/O, 1/I)
  alphaUpper, // A-Z
}

enum CredentialMode {
  identical, // اسم مستخدم وكلمة مرور متطابقان
  usernameOnly, // اسم مستخدم فقط (بدون كلمة مرور)
  usernameAndPassword, // اسم مستخدم + كلمة مرور منفصلة
}

class VoucherGeneratorEngine {
  static const String _digits = '0123456789';
  static const String _safeDigits = '23456789';
  static const String _fullAlphanumeric = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const String _safeAlphanumeric = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  static const String _fullAlpha = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const String _safeAlpha = 'ABCDEFGHJKMNPQRSTUVWXYZ';

  /// Async wrapper that offloads large batches (500..10000+) to a background isolate.
  static Future<List<VoucherCardData>> generateBatchAsync({
    required int quantity,
    required String profile,
    required double price,
    String prefix = '',
    int codeLength = 8,
    VoucherCodeType codeType = VoucherCodeType.numeric,
    bool excludeConfusingChars = false,
    CredentialMode credentialMode = CredentialMode.identical,
    bool? sameUserAndPass,
    int passwordLength = 4,
    VoucherCodeType passwordCodeType = VoucherCodeType.numeric,
    String? validity,
    String? networkName,
    bool enableSerial = false,
    String serialPrefix = 'SN-',
    int serialStart = 1,
    int serialPadding = 4,
  }) async {
    if (quantity < 500) {
      return generateBatch(
        quantity: quantity,
        profile: profile,
        price: price,
        prefix: prefix,
        codeLength: codeLength,
        codeType: codeType,
        excludeConfusingChars: excludeConfusingChars,
        credentialMode: credentialMode,
        sameUserAndPass: sameUserAndPass,
        passwordLength: passwordLength,
        passwordCodeType: passwordCodeType,
        validity: validity,
        networkName: networkName,
        enableSerial: enableSerial,
        serialPrefix: serialPrefix,
        serialStart: serialStart,
        serialPadding: serialPadding,
      );
    }

    try {
      return await Isolate.run(() => generateBatch(
            quantity: quantity,
            profile: profile,
            price: price,
            prefix: prefix,
            codeLength: codeLength,
            codeType: codeType,
            excludeConfusingChars: excludeConfusingChars,
            credentialMode: credentialMode,
            sameUserAndPass: sameUserAndPass,
            passwordLength: passwordLength,
            passwordCodeType: passwordCodeType,
            validity: validity,
            networkName: networkName,
            enableSerial: enableSerial,
            serialPrefix: serialPrefix,
            serialStart: serialStart,
            serialPadding: serialPadding,
          ));
    } catch (_) {
      return generateBatch(
        quantity: quantity,
        profile: profile,
        price: price,
        prefix: prefix,
        codeLength: codeLength,
        codeType: codeType,
        excludeConfusingChars: excludeConfusingChars,
        credentialMode: credentialMode,
        sameUserAndPass: sameUserAndPass,
        passwordLength: passwordLength,
        passwordCodeType: passwordCodeType,
        validity: validity,
        networkName: networkName,
        enableSerial: enableSerial,
        serialPrefix: serialPrefix,
        serialStart: serialStart,
        serialPadding: serialPadding,
      );
    }
  }

  /// Generate a batch of unique voucher cards with optional sequential serial numbers
  static List<VoucherCardData> generateBatch({
    required int quantity,
    required String profile,
    required double price,
    String prefix = '',
    int codeLength = 8,
    VoucherCodeType codeType = VoucherCodeType.numeric,
    bool excludeConfusingChars = false,
    CredentialMode credentialMode = CredentialMode.identical,
    bool? sameUserAndPass, // For backward compatibility
    int passwordLength = 4,
    VoucherCodeType passwordCodeType = VoucherCodeType.numeric,
    String? validity,
    String? networkName,
    bool enableSerial = false,
    String serialPrefix = 'SN-',
    int serialStart = 1,
    int serialPadding = 4,
  }) {
    if (quantity <= 0) return const [];

    final Random random = Random.secure();
    final Set<String> generatedCodes = {};
    final List<VoucherCardData> vouchers = [];

    // Map legacy parameter if provided
    CredentialMode effectiveMode = credentialMode;
    if (sameUserAndPass != null) {
      effectiveMode = sameUserAndPass
          ? CredentialMode.identical
          : CredentialMode.usernameAndPassword;
    }

    String getCharPool(VoucherCodeType type) {
      switch (type) {
        case VoucherCodeType.numeric:
          return excludeConfusingChars ? _safeDigits : _digits;
        case VoucherCodeType.alphanumeric:
          return excludeConfusingChars ? _safeAlphanumeric : _fullAlphanumeric;
        case VoucherCodeType.alphaUpper:
          return excludeConfusingChars ? _safeAlpha : _fullAlpha;
      }
    }

    final charPool = getCharPool(codeType);
    final passCharPool = getCharPool(passwordCodeType);

    final targetLength = codeLength - prefix.length;
    int safeTargetLength = targetLength > 0 ? targetLength : 4;

    // Combination capacity guard: auto-expand suffix length if requested quantity
    // approaches combinatorial limit so 5000+ batch never spins on collisions.
    double possibleCombinations = pow(charPool.length, safeTargetLength).toDouble();
    while (possibleCombinations < quantity * 2.5 && safeTargetLength < 16) {
      safeTargetLength++;
      possibleCombinations = pow(charPool.length, safeTargetLength).toDouble();
    }

    // Fast native Rust code generation when libmikromanager_core.so is loaded
    if (quantity >= 50) {
      final seed = (DateTime.now().microsecondsSinceEpoch ^
              random.nextInt(1 << 31)) &
          0x7FFFFFFF;
      final nativeSuffixes = NativeComputeEngine.generateUniqueCodesNative(
        seed: seed,
        count: quantity,
        codeLength: safeTargetLength,
        charset: charPool,
      );
      if (nativeSuffixes != null && nativeSuffixes.length == quantity) {
        for (int i = 0; i < quantity; i++) {
          final code = '$prefix${nativeSuffixes[i]}';
          String password;
          switch (effectiveMode) {
            case CredentialMode.identical:
              password = code;
              break;
            case CredentialMode.usernameOnly:
              password = '';
              break;
            case CredentialMode.usernameAndPassword:
              final StringBuffer passBuffer = StringBuffer();
              for (int p = 0; p < passwordLength; p++) {
                passBuffer
                    .write(passCharPool[random.nextInt(passCharPool.length)]);
              }
              password = passBuffer.toString();
              break;
          }
          String? serialNumber;
          if (enableSerial) {
            final numStr = (serialStart + i)
                .toString()
                .padLeft(serialPadding, '0');
            serialNumber = '$serialPrefix$numStr';
          }
          vouchers.add(
            VoucherCardData(
              username: code,
              password: password,
              profile: profile,
              price: price,
              validity: validity,
              networkName: networkName,
              serialNumber: serialNumber,
            ),
          );
        }
        return vouchers;
      }
    }

    int serialIndex = 0;
    int consecutiveCollisions = 0;
    while (vouchers.length < quantity) {
      final StringBuffer codeBuffer = StringBuffer(prefix);
      for (int i = 0; i < safeTargetLength; i++) {
        codeBuffer.write(charPool[random.nextInt(charPool.length)]);
      }
      final code = codeBuffer.toString();

      if (!generatedCodes.contains(code)) {
        consecutiveCollisions = 0;
        generatedCodes.add(code);

        String password;
        switch (effectiveMode) {
          case CredentialMode.identical:
            password = code;
            break;
          case CredentialMode.usernameOnly:
            password = '';
            break;
          case CredentialMode.usernameAndPassword:
            final StringBuffer passBuffer = StringBuffer();
            for (int i = 0; i < passwordLength; i++) {
              passBuffer
                  .write(passCharPool[random.nextInt(passCharPool.length)]);
            }
            password = passBuffer.toString();
            break;
        }

        final serial = enableSerial
            ? '$serialPrefix${(serialStart + serialIndex).toString().padLeft(serialPadding, '0')}'
            : null;
        serialIndex++;

        vouchers.add(
          VoucherCardData(
            username: code,
            password: password,
            profile: profile,
            price: price,
            validity: validity,
            networkName: networkName,
            serialNumber: serial,
          ),
        );
      } else {
        consecutiveCollisions++;
        if (consecutiveCollisions > 2000 && safeTargetLength < 18) {
          safeTargetLength++;
          consecutiveCollisions = 0;
        }
      }
    }

    return vouchers;
  }
}
