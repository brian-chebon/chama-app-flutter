import 'package:chama_ledger/core/native/sms_code_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('otpFrom', () {
    test('finds the 6-digit code in the sign-in text', () {
      expect(otpFrom('Your Chama Ledger code is 482913. It expires in 5 minutes.'), '482913');
      expect(otpFrom('482913 is your code'), '482913');
    });

    test('is not fooled by phone numbers, amounts or short numbers', () {
      expect(otpFrom('Call 0712345678 for help'), isNull);
      expect(otpFrom('You paid KES 1,000 on 05/12'), isNull);
      expect(otpFrom(null), isNull);
    });
  });

  group('MethodChannelSmsCodeReader', () {
    const channel = MethodChannel('chama/sms_consent');
    final calls = <String>[];
    Object? answer;

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (answer case final PlatformException e) {
          throw e;
        }
        return answer;
      });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );

    test("asks Android to start, and gives back the allowed text's code", () async {
      answer = 'Your Chama Ledger code is 482913.';

      expect(await MethodChannelSmsCodeReader().waitForCode(), '482913');
      expect(calls, ['start']);
    });

    test('answers null when the person declines, or the platform fails', () async {
      answer = null;
      expect(await MethodChannelSmsCodeReader().waitForCode(), isNull);

      answer = PlatformException(code: 'error');
      expect(await MethodChannelSmsCodeReader().waitForCode(), isNull);
    });

    test('stops waiting', () async {
      answer = null;
      await MethodChannelSmsCodeReader().stop();

      expect(calls, ['stop']);
    });
  });
}
