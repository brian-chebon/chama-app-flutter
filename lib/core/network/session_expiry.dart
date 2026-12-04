import 'dart:async';

/// Tells the app that the platform refused the session's token (a 401, SPEC §5).
///
/// The API client is created before any screen, and the auth feature's bloc after, so the client fires this signal and
/// the bloc listens: it clears the `SessionStore` and sends the person to sign in. The network layer never clears the
/// session itself.
final class SessionExpiry {
  final _expired = StreamController<void>.broadcast();

  /// One event per refused request. Several requests can fail together, so listeners should treat repeats as one.
  Stream<void> get stream => _expired.stream;

  /// Reports a refused token.
  void notify() {
    if (!_expired.isClosed) {
      _expired.add(null);
    }
  }

  Future<void> close() => _expired.close();
}
