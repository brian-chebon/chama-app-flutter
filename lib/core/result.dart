import 'package:chama_ledger/core/errors/failure.dart';

/// What a repository call returns: a value, or the [Failure] that stopped it.
///
/// Repositories never throw for an expected failure (offline, refused, not found), so a bloc handles both outcomes
/// with a `switch` the compiler checks:
///
/// ```dart
/// switch (await repository.summary(groupId)) {
///   case Ok(:final value): emit(HomeLoaded(value));
///   case Err(:final failure): emit(HomeFailed(failure));
/// }
/// ```
sealed class Result<T> {
  const new();
}

final class Ok<T> extends Result<T> {
  const new(this.value);

  final T value;
}

final class Err<T> extends Result<T> {
  const new(this.failure);

  final Failure failure;
}
