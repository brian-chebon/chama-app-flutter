import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';

/// What every fake repository shares: a delay, and a switch to make calls fail.
///
/// The demo flavor and the tests both use the fakes (CLAUDE.md: every repository has one).
abstract base class FakeRepository {
  new({this.latency = const Duration(milliseconds: 400)});

  /// How long each call takes, so the demo shows its loading skeletons. Tests pass [Duration.zero].
  final Duration latency;

  /// When set, every call fails with it, to show and test error states.
  Failure? failure;

  /// Waits [latency], then fails with [failure] if it is set, or gives what [answer] returns.
  Future<Result<T>> respond<T>(Result<T> Function() answer) async {
    await Future<void>.delayed(latency);
    return switch (failure) {
      final failure? => Err(failure),
      null => answer(),
    };
  }

  /// [value], or the platform's answer for a missing record: [NotFoundFailure].
  Result<T> found<T extends Object>(T? value) => value == null ? const Err(NotFoundFailure()) : Ok(value);
}
