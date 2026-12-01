import 'dart:math';

/// Exponential backoff with full jitter: each delay is a random duration between zero and
/// `min(cap, base * 2^(attempt - 1))`.
///
/// Full jitter spreads retries out, so phones that lost signal together don't all hit the server at the same moment when
/// it comes back.
final class Backoff {
  /// Creates a backoff policy.
  Backoff({this.base = const Duration(seconds: 5), this.cap = const Duration(minutes: 30), Random? random})
    : _random = random ?? Random();

  /// The ceiling for the first retry.
  final Duration base;

  /// The longest a mutation ever waits (SPEC §4).
  final Duration cap;

  final Random _random;

  /// The delay before retry number [attempt] (1 for the first retry).
  Duration delayFor(int attempt) {
    if (attempt < 1) {
      return Duration.zero;
    }

    final exponent = min(attempt - 1, 30);
    final ceiling = min(cap.inMilliseconds, base.inMilliseconds * pow(2, exponent).toInt());

    return Duration(milliseconds: _random.nextInt(ceiling + 1));
  }
}
