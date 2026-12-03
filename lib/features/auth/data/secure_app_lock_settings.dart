import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the app-lock setting next to the session, in the Keystore or Keychain, so it can't be switched off by editing
/// the app's ordinary files on a rooted phone.
final class SecureAppLockSettings implements AppLockSettings {
  new([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const _key = 'app_lock';

  @override
  Future<bool> isEnabled() async {
    try {
      return await _storage.read(key: _key) == 'on';
    } on Object {
      return false;
    }
  }

  @override
  Future<void> setEnabled({required bool enabled}) =>
      enabled ? _storage.write(key: _key, value: 'on') : _storage.delete(key: _key);
}
