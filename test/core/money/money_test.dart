import 'package:chama_ledger/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parse', () {
    for (final (input, minor) in [
      ('1234.50', 123450),
      ('1,234.5', 123450),
      ('KES 1,234.50', 123450),
      ('kes 500', 50000),
      ('Kes 7.5', 750),
      ('0.05', 5),
      ('-20', -2000),
      ('  7 ', 700),
    ]) {
      test('"$input" is $minor cents', () => expect(Money.parse(input).minor, minor));
    }

    test('refuses a third decimal place instead of rounding', () {
      expect(() => Money.parse('10.005'), throwsFormatException);
    });

    test('refuses text that is not an amount', () {
      for (final input in ['', 'abc', '1.2.3', '12e3', '--5']) {
        expect(() => Money.parse(input), throwsFormatException, reason: input);
      }
    });
  });

  group('format', () {
    for (final (minor, text) in [
      (0, 'KES 0.00'),
      (5, 'KES 0.05'),
      (123450, 'KES 1,234.50'),
      (100000000, 'KES 1,000,000.00'),
      (-50, '-KES 0.50'),
      (-123456, '-KES 1,234.56'),
    ]) {
      test('$minor cents is "$text", as on the platform', () => expect(Money.ofMinor(minor).format(), text));
    }

    test('is the same in Kiswahili', () {
      expect(const Money.ofMinor(123450).format(locale: 'sw'), 'KES 1,234.50');
      expect(const Money.ofMinor(-123456).format(locale: 'sw'), '-KES 1,234.56');
    });

    test("uses the locale's separators from intl", () {
      expect(const Money.ofMinor(123450).format(locale: 'de'), 'KES 1.234,50');
    });

    test('stays exact beyond the range a double can hold', () {
      // 2^53 + 1 cents: a double would round this to ...992. On the web an int is a double, so this holds on the VM
      // only; 2^53 cents is KES 90 trillion, far beyond any chama.
      // ignore: avoid_js_rounded_ints
      expect(const Money.ofMinor(9007199254740993).format(), 'KES 90,071,992,547,409.93');
    }, testOn: 'vm');

    test('keeps the JSON string in English whatever the locale', () {
      expect(const Money.ofMinor(123450).toJson()['formatted'], 'KES 1,234.50');
    });

    test('gives a plain decimal for form fields', () {
      expect(const Money.ofMinor(123450).toDecimalString(), '1234.50');
      expect(const Money.ofMinor(-5).toDecimalString(), '-0.05');
    });
  });

  group('basis points round HALF_UP like the platform', () {
    for (final (name, minor, bp, expected) in [
      ('exact', 100000, 1000, 10000),
      ('half rounds up', 12345, 1000, 1235),
      ('below half rounds down', 12344, 1000, 1234),
      ('negative half rounds away from zero', -12345, 1000, -1235),
      ('zero rate', 99999, 0, 0),
    ]) {
      test(name, () => expect(Money.ofMinor(minor).basisPoints(bp).minor, expected));
    }
  });

  test('splits evenly, with the last part taking the remainder', () {
    expect(const Money.ofMinor(1000).splitEvenly(3).map((m) => m.minor), [333, 333, 334]);
    expect(const Money.ofMinor(1001).splitEvenly(1).single.minor, 1001);
    expect(() => const Money.ofMinor(-1).splitEvenly(2), throwsStateError);
    expect(() => const Money.ofMinor(10).splitEvenly(0), throwsArgumentError);
  });

  test('adds, subtracts and compares', () {
    const a = Money.ofMinor(500);
    const b = Money.ofMinor(200);

    expect((a + b).minor, 700);
    expect((a - b).minor, 300);
    expect((b - a).isNegative, isTrue);
    expect((b - a).abs, const Money.ofMinor(300));
    expect(a > b, isTrue);
    expect(a.compareTo(b), 1);
    expect(a.times(3).minor, 1500);
    expect(Money.zero.isZero, isTrue);
  });

  test('reads and writes the platform JSON', () {
    expect(
      Money.fromJson(const {'minor': 123450, 'currency': 'KES', 'formatted': 'KES 1,234.50'}),
      const Money.ofMinor(123450),
    );
    expect(Money.fromJson(5), const Money.ofMinor(5));
    expect(const Money.ofMinor(123450).toJson(), {'minor': 123450, 'currency': 'KES', 'formatted': 'KES 1,234.50'});
    expect(() => Money.fromJson('12'), throwsFormatException);
  });

  test('refuses results that leave the 64-bit range', () {
    expect(() => roundHalfUp(BigInt.parse('99999999999999999999999'), BigInt.one), throwsStateError);
  });
}
