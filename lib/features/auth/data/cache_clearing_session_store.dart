import 'package:chama_ledger/core/storage/response_cache.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';

/// A [SessionStore] that wipes the [ResponseCache] whenever the session goes (sign-out, or an expired session), so
/// the next person to sign in on the phone never sees the last one's numbers, even offline. [onCleared] runs after,
/// for anything else that knew the person (the live connection).
///
/// The cache is looked up only when the session is cleared, so reading the session (as the API client does) never
/// opens the database.
final class CacheClearingSessionStore implements SessionStore {
  new(this._sessions, this._cache, {this.onCleared});

  final SessionStore _sessions;
  final ResponseCache Function() _cache;
  final Future<void> Function()? onCleared;

  @override
  Future<Session?> read() => _sessions.read();

  @override
  Future<void> write(Session session) => _sessions.write(session);

  @override
  Future<void> clear() async {
    await _sessions.clear();
    await _cache().clear();
    await onCleared?.call();
  }
}
