import 'package:chama_ledger/features/auth/domain/app_lock.dart';

/// A phone check that passes or fails as told: for tests, and for the web demo, where there is no real one.
final class FakeDeviceAuthenticator implements DeviceAuthenticator {
  new({this.available = true, this.passes = true});

  bool available;
  bool passes;

  /// How many times the prompt was shown.
  int prompts = 0;

  @override
  Future<bool> canAuthenticate() async => available;

  @override
  Future<bool> authenticate({required String reason}) async {
    prompts++;
    return available && passes;
  }
}

final class InMemoryAppLockSettings implements AppLockSettings {
  new({this._enabled = false});

  bool _enabled;

  @override
  Future<bool> isEnabled() async => _enabled;

  @override
  Future<void> setEnabled({required bool enabled}) async => _enabled = enabled;
}
