import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// The phone's own check through local_auth: biometrics, falling back to the screen lock's PIN, pattern or password
/// (SPEC §6). Never available on the web, which local_auth doesn't support.
final class LocalAuthDeviceAuthenticator implements DeviceAuthenticator {
  new([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  /// True when the phone has biometrics or a screen lock. A phone with neither can't lock the app.
  @override
  Future<bool> canAuthenticate() async {
    if (kIsWeb) {
      return false;
    }

    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String reason}) =>
      // If the person switches apps mid-prompt, it comes back instead of failing.
      _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
}
