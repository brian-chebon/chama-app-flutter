import 'dart:math';

import 'package:chama_sync/chama_sync.dart';
import 'package:test/test.dart';

void main() {
  test('grows the ceiling exponentially from the base', () {
    final backoff = Backoff(random: _Max());

    expect(backoff.delayFor(1), const Duration(seconds: 5));
    expect(backoff.delayFor(2), const Duration(seconds: 10));
    expect(backoff.delayFor(5), const Duration(seconds: 80));
  });

  test('caps every delay at 30 minutes', () {
    final backoff = Backoff(random: _Max());

    expect(backoff.delayFor(12), const Duration(minutes: 30));
    expect(backoff.delayFor(1000), const Duration(minutes: 30));
  });

  test('spreads delays between zero and the ceiling (full jitter)', () {
    final backoff = Backoff(random: Random(7));
    final delays = [for (var i = 0; i < 200; i++) backoff.delayFor(4)];

    expect(delays.every((d) => d >= Duration.zero && d <= const Duration(seconds: 40)), isTrue);
    expect(delays.toSet().length, greaterThan(100));
  });

  test('has no delay before the first failure', () {
    expect(Backoff().delayFor(0), Duration.zero);
  });
}

/// Always picks the top of the range.
final class _Max implements Random {
  @override
  int nextInt(int max) => max - 1;

  @override
  double nextDouble() => 1;

  @override
  bool nextBool() => true;
}
