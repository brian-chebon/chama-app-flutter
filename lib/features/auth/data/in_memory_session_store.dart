import 'package:chama_ledger/features/auth/domain/auth.dart';

/// A session store that forgets everything when the app stops: the demo's (every visit starts at sign-in) and the
/// tests'.
final class InMemorySessionStore implements SessionStore {
  new([this._session]);

  Session? _session;

  @override
  Future<Session?> read() async => _session;

  @override
  Future<void> write(Session session) async => _session = session;

  @override
  Future<void> clear() async => _session = null;
}
