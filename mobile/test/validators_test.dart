// Pure Dart tests (no fonts, no network): run with `flutter test`.
import 'package:flutter_test/flutter_test.dart';
import 'package:smartspend_mobile/core/models.dart';
import 'package:smartspend_mobile/core/validators.dart';

void main() {
  group('name (2–100 chars, D25: no digits)', () {
    test('valid', () => expect(validateName('Ayesha Khan'), isNull));
    test('Urdu letters', () => expect(validateName('عائشہ خان'), isNull));
    test('symbols allowed', () => expect(validateName("O'Brien-Khan"), isNull));
    test('initial with dot', () => expect(validateName('Muhammad A. Khan'), isNull));
    test('2 chars ok', () => expect(validateName('Li'), isNull));
    test('1 char', () => expect(validateName('A'), isNotNull));
    test('only spaces', () => expect(validateName('   '), isNotNull));
    test('101 chars', () => expect(validateName('A' * 101), isNotNull));
    test('only digits', () => expect(validateName('12345'), 'Name cannot contain numbers'));
    test('trailing digit', () => expect(validateName('Ali Raza 2'), isNotNull));
    test('leading digit', () => expect(validateName('4li Raza'), isNotNull));
    test('Urdu digits', () => expect(validateName('علی رضا ۱۲'), isNotNull));
    test('Arabic-Indic digit', () => expect(validateName('علی ٣'), isNotNull));
  });

  group('password (D7: 8–72 bytes, letter + digit)', () {
    test('valid', () => expect(validateNewPassword('Wallet2026'), isNull));
    test('7 chars', () => expect(validateNewPassword('Abc1234'), isNotNull));
    test('no digit', () => expect(validateNewPassword('abcdefgh'), isNotNull));
    test('no letter', () => expect(validateNewPassword('12345678'), isNotNull));
    test('72 bytes ok', () => expect(validateNewPassword('a1${'b' * 70}'), isNull));
    test('73 bytes rejected', () => expect(validateNewPassword('a1${'b' * 71}'), isNotNull));
    test('Urdu: 37 chars = 73 bytes rejected', () => expect(validateNewPassword('${'ب' * 36}1'), isNotNull));
  });

  group('email', () {
    for (final bad in ['', 'plainaddress', 'a@', '@example.com', 'a b@example.com']) {
      test('rejects "$bad"', () => expect(validateEmail(bad), isNotNull));
    }
    test('accepts padded mixed case', () => expect(validateEmail('  Ayesha.Khan@Example.com '), isNull));
  });

  group('amount (D10)', () {
    for (final bad in ['', '0', '0.00', '-5', '10.555', 'abc', '1e5', '10000000.01', '.5']) {
      test('rejects "$bad"', () => expect(validateAmount(bad), isNotNull));
    }
    for (final ok in ['1', '0.01', '1450.5', '10000000', '10,000.00']) {
      test('accepts "$ok"', () => expect(validateAmount(ok), isNull));
    }
    test('profile allows zero', () => expect(validateAmount('0', allowZero: true), isNull));
    test('normalize strips commas', () => expect(normalizeAmount(' 10,000.50 '), '10000.50'));
  });

  group('merchant', () {
    test('blank rejected', () => expect(validateMerchant('   '), isNotNull));
    test('101 chars rejected', () => expect(validateMerchant('A' * 101), isNotNull));
    test('emoji and Urdu ok', () => expect(validateMerchant('کراچی بیکری ☕'), isNull));
  });

  group('formatMoney', () {
    test('thousands', () => expect(formatMoney('48250.00'), 'Rs 48,250.00'));
    test('small', () => expect(formatMoney('5.5'), 'Rs 5.50'));
    test('millions', () => expect(formatMoney('10000000.00'), 'Rs 10,000,000.00'));
    test('expense sign', () => expect(formatMoney('1450.00', withSign: true, negative: true), '−Rs 1,450.00'));
  });

  group('client_ref', () {
    test('is a v4 UUID and unique', () {
      final a = newClientRef(), b = newClientRef();
      expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(a), isTrue);
      expect(a == b, isFalse);
    });
  });

  test('isoDate pads', () => expect(isoDate(DateTime(2026, 1, 5)), '2026-01-05'));
}
