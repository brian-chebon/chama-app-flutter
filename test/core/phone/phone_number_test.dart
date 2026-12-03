import 'package:chama_ledger/core/phone/phone_number.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Includes every case in the platform's tests/Unit/Domain/Identity/PhoneNumberTest.php, so app and server agree on
  // what a phone number is.
  const kenyan = {
    '0712 345 678': '+254712345678',
    '0712-345-678': '+254712345678',
    '(0712) 345.678': '+254712345678',
    '712345678': '+254712345678',
    '254712345678': '+254712345678',
    '+254712345678': '+254712345678',
    '00254712345678': '+254712345678',
    ' 0110 123 456 ': '+254110123456',
    '0712345678': '+254712345678',
    '+254 712 345 678': '+254712345678',
    '+254-712-345-678': '+254712345678',
    ' (0712) 345678 ': '+254712345678',
  };

  for (final MapEntry(key: input, value: e164) in kenyan.entries) {
    test('reads "$input" as $e164', () => expect(PhoneNumber.tryParse(input)?.e164, e164));
  }

  test('reads other countries with their prefix', () {
    expect(PhoneNumber.tryParse('+256 772 123 456')?.e164, '+256772123456');
    expect(PhoneNumber.tryParse('0044 20 7946 0000')?.e164, '+442079460000');
    expect(PhoneNumber.tryParse('+44 7700 900123')?.e164, '+447700900123');
  });

  for (final input in [
    ...['', '07123', '0812345678', '+254812345678', '2547123456789', '+0712345678', 'abc', '+1234567'],
    ...['07123456789', '0212345678', '+254212345678', '+2547123456789', '+0123456789', '12345'],
  ]) {
    test('refuses "$input"', () => expect(PhoneNumber.tryParse(input), isNull));
  }

  test('masks all but the start and the last three digits', () {
    expect(PhoneNumber.tryParse('0712345678')!.masked, '+2547•••••678');
  });

  test('prints masked, so it never leaks into a log', () {
    expect('${PhoneNumber.tryParse('0712345678')}', isNot(contains('345')));
  });

  test('compares by number', () {
    expect(PhoneNumber.tryParse('0712 345 678'), PhoneNumber.tryParse('+254712345678'));
  });
}
