import 'package:flutter/services.dart';

/// Reads the sign-in code from the text the platform sends (SPEC §3.1, §6).
///
/// On Android it uses SMS User Consent (Kotlin, `chama/sms_consent`, docs/native.md): Android asks the person whether
/// the app may read that one message, so the app needs no SMS permission. Elsewhere, and in the demo, there is no
/// reader and the person types the code.
abstract interface class SmsCodeReader {
  /// Waits for the next sign-in text: its code once the person allows it, or null (declined, five minutes passed,
  /// no code in it, or not available).
  Future<String?> waitForCode();

  /// Stops waiting, when the person leaves the code screen.
  Future<void> stop();
}

/// The 6-digit code in [message], or null. A longer number (a phone number, an amount) is not a code.
String? otpFrom(String? message) => RegExp(r'(?<!\d)(\d{6})(?!\d)').firstMatch(message ?? '')?.group(1);

/// [SmsCodeReader] over the app's Kotlin `SmsConsentHandler`.
final class MethodChannelSmsCodeReader implements SmsCodeReader {
  new([this._channel = const MethodChannel('chama/sms_consent')]);

  final MethodChannel _channel;

  @override
  Future<String?> waitForCode() async {
    try {
      return otpFrom(await _channel.invokeMethod<String>('start'));
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException {
      // Nothing was waiting.
    } on MissingPluginException {
      // Not on Android.
    }
  }
}
