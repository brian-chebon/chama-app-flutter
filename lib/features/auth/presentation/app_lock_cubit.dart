import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_lock_cubit.freezed.dart';

@freezed
sealed class AppLockState with _$AppLockState {
  /// Before the setting has been read, for a moment at launch.
  const factory checking() = AppLockChecking;

  /// [enabled]: the person turned the lock on. [available]: the phone can check its owner, so the lock can be offered.
  const factory unlocked({required bool enabled, required bool available}) = AppLockUnlocked;

  /// [failed] after a check that didn't pass, so the lock screen can say so.
  const factory locked({@Default(false) bool authenticating, @Default(false) bool failed}) = AppLockLocked;
}

/// The app lock (SPEC §3.1, §3.12): once turned on, a returning person unlocks with a fingerprint, face or the phone's
/// PIN at launch and after [timeout] in the background. Signing in with a code never needs it.
class AppLockCubit extends Cubit<AppLockState> {
  new({
    required this._authenticator,
    required this._settings,
    DateTime Function()? now,
    this.timeout = const Duration(minutes: 5),
  }) : _now = now ?? DateTime.now,
       super(const AppLockState.checking());

  final DeviceAuthenticator _authenticator;
  final AppLockSettings _settings;
  final DateTime Function() _now;
  final Duration timeout;
  DateTime? _backgroundedAt;

  /// Reads the setting. [returning] when the app opened on a saved session: the lock applies then, but not straight
  /// after signing in with a code.
  ///
  /// A phone that can no longer check its owner (its screen lock was removed) opens unlocked rather than locking the
  /// person out; whoever removed the screen lock knew its PIN.
  Future<void> start({required bool returning}) async {
    final available = await _authenticator.canAuthenticate();
    final enabled = await _settings.isEnabled();
    emit(
      enabled && available && returning
          ? const AppLockState.locked()
          : AppLockState.unlocked(enabled: enabled, available: available),
    );
  }

  /// Shows the phone's prompt with [reason], and unlocks if it passes.
  Future<void> unlock({required String reason}) async {
    if (state case AppLockLocked(authenticating: false)) {
      emit(const AppLockState.locked(authenticating: true));
      final passed = await _check(reason);
      emit(
        passed ? const AppLockState.unlocked(enabled: true, available: true) : const AppLockState.locked(failed: true),
      );
    }
  }

  /// Turns the lock on or off. Turning it on first asks the owner to pass the check with [reason], so nobody turns
  /// on a lock they can't open.
  Future<void> setEnabled({required bool enabled, required String reason}) async {
    if (state case AppLockUnlocked(:final available)) {
      if (enabled && !(available && await _check(reason))) {
        return;
      }

      await _settings.setEnabled(enabled: enabled);
      emit(AppLockState.unlocked(enabled: enabled, available: available));
    }
  }

  /// The app went to the background.
  void backgrounded() => _backgroundedAt ??= _now();

  /// The app came back: locks if it was away for [timeout] or more.
  void resumed() {
    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (since != null &&
        state == const AppLockState.unlocked(enabled: true, available: true) &&
        _now().difference(since) >= timeout) {
      emit(const AppLockState.locked());
    }
  }

  /// After signing out: the lock belonged to that person, so it is turned off for the next one.
  Future<void> reset() async {
    await _settings.setEnabled(enabled: false);
    _backgroundedAt = null;
    emit(AppLockState.unlocked(enabled: false, available: await _authenticator.canAuthenticate()));
  }

  Future<bool> _check(String reason) async {
    try {
      return await _authenticator.authenticate(reason: reason);
    } on Object {
      // A lockout after too many tries, or a prompt the system cancelled: the person can try again or sign out.
      return false;
    }
  }
}
