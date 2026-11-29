import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_manager_pro/features/vouchers/domain/voucher_generator_engine.dart';

void main() {
  group('VoucherGeneratorEngine Tests', () {
    test('Generates requested quantity of unique vouchers', () {
      const quantity = 50;
      final vouchers = VoucherGeneratorEngine.generateBatch(
        quantity: quantity,
        profile: '1Hour',
        price: 200,
        prefix: 'VIP-',
        codeLength: 8,
        codeType: VoucherCodeType.numeric,
      );

      expect(vouchers.length, equals(quantity));

      // Verify all unique
      final set = vouchers.map((v) => v.username).toSet();
      expect(set.length, equals(quantity));

      // Verify prefix & length
      for (final v in vouchers) {
        expect(v.username.startsWith('VIP-'), isTrue);
        expect(v.username.length, equals(8));
        expect(v.profile, equals('1Hour'));
        expect(v.price, equals(200));
      }
    });

    test('Generates 500 unique vouchers batch', () {
      final vouchers = VoucherGeneratorEngine.generateBatch(
        quantity: 500,
        profile: '500-Cards',
        price: 100,
        codeLength: 8,
        codeType: VoucherCodeType.numeric,
      );

      expect(vouchers.length, equals(500));
      final uniqueSet = vouchers.map((v) => v.username).toSet();
      expect(uniqueSet.length, equals(500));
    });

    test('Supports 3 Credential Modes correctly', () {
      // 1. Identical mode
      final identicalList = VoucherGeneratorEngine.generateBatch(
        quantity: 5,
        profile: 'P1',
        price: 100,
        credentialMode: CredentialMode.identical,
      );
      for (final v in identicalList) {
        expect(v.username, equals(v.password));
      }

      // 2. Username Only mode
      final userOnlyList = VoucherGeneratorEngine.generateBatch(
        quantity: 5,
        profile: 'P2',
        price: 100,
        credentialMode: CredentialMode.usernameOnly,
      );
      for (final v in userOnlyList) {
        expect(v.username.isNotEmpty, isTrue);
        expect(v.password, isEmpty);
      }

      // 3. Username + Separate Password mode
      final separateList = VoucherGeneratorEngine.generateBatch(
        quantity: 5,
        profile: 'P3',
        price: 100,
        credentialMode: CredentialMode.usernameAndPassword,
        passwordLength: 6,
      );
      for (final v in separateList) {
        expect(v.username.isNotEmpty, isTrue);
        expect(v.password.length, equals(6));
        expect(v.username != v.password, isTrue);
      }
    });

    test('Generates sequential serial numbers with custom prefix and padding', () {
      final vouchers = VoucherGeneratorEngine.generateBatch(
        quantity: 10,
        profile: 'Serial-Test',
        price: 250,
        enableSerial: true,
        serialPrefix: 'SN-',
        serialStart: 101,
        serialPadding: 5,
      );

      expect(vouchers.length, equals(10));
      for (int i = 0; i < vouchers.length; i++) {
        final expectedSerial = 'SN-${(101 + i).toString().padLeft(5, '0')}';
        expect(vouchers[i].serialNumber, equals(expectedSerial));
      }
    });

    test('Omits serial number when enableSerial is false', () {
      final vouchers = VoucherGeneratorEngine.generateBatch(
        quantity: 5,
        profile: 'No-Serial',
        price: 150,
        enableSerial: false,
      );

      for (final v in vouchers) {
        expect(v.serialNumber, isNull);
      }
    });

    test('generateBatchAsync generates 1000 vouchers off main thread without error', () async {
      final vouchers = await VoucherGeneratorEngine.generateBatchAsync(
        quantity: 1000,
        profile: 'Async-1K',
        price: 500,
        prefix: 'ASYNC-',
        codeLength: 10,
        codeType: VoucherCodeType.numeric,
      );

      expect(vouchers.length, 1000);
      final uniqueSet = vouchers.map((v) => v.username).toSet();
      expect(uniqueSet.length, 1000);
      expect(vouchers.first.username.startsWith('ASYNC-'), isTrue);
    });

    test('Combinatorial capacity guard prevents infinite collision loops for 5000 batch', () {
      // Even if user requests codeLength=4 with 5000 quantity, engine automatically
      // expands length safely to guarantee unique generation in milliseconds.
      final vouchers = VoucherGeneratorEngine.generateBatch(
        quantity: 5000,
        profile: '5K-Vouchers',
        price: 300,
        codeLength: 4,
        codeType: VoucherCodeType.numeric,
      );

      expect(vouchers.length, 5000);
      final uniqueSet = vouchers.map((v) => v.username).toSet();
      expect(uniqueSet.length, 5000);
    });
  });
}
