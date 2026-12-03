/// The phone's own check that the person holding it is its owner: fingerprint, face, or the screen lock's PIN,
/// pattern or password (SPEC §6: local_auth, falling back to the device PIN).
abstract interface class DeviceAuthenticator {
  /// Whether the phone can do the check at all. False on the web, and on a phone with no screen lock.
  Future<bool> canAuthenticate();

  /// Shows the phone's prompt with [reason]. True when the owner passed it; false when they cancelled or failed.
  Future<bool> authenticate({required String reason});
}

/// Whether the person turned on the app lock (SPEC §3.12).
abstract interface class AppLockSettings {
  Future<bool> isEnabled();

  Future<void> setEnabled({required bool enabled});
}
