/// A source of the current time, injectable so tests can control it.
abstract interface class Clock {
  /// The current time in UTC.
  DateTime now();
}

/// The real clock.
final class SystemClock implements Clock {
  /// Creates the real clock.
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}
