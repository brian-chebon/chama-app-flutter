/// Why a request failed, in terms a screen can act on.
///
/// The network layer turns every error into one of these, following the platform's problem+json `code`s (platform
/// SPEC §13), so blocs and widgets never see a dio exception or an HTTP status. The class is sealed, so a `switch` over
/// a failure must handle every kind.
sealed class Failure {
  const new();

  /// Whether doing the same thing again might work, so the screen offers "Try again".
  bool get isRetryable;
}

/// No connection, or the request timed out.
final class NetworkFailure extends Failure {
  const new();

  @override
  bool get isRetryable => true;
}

/// 401 `unauthenticated`: the session has ended, so the user must sign in again.
final class UnauthenticatedFailure extends Failure {
  const new();

  @override
  bool get isRetryable => false;
}

/// 403 `forbidden`: the user's role in this group may not do this.
final class ForbiddenFailure extends Failure {
  const new();

  @override
  bool get isRetryable => false;
}

/// 404 `not_found`. A record in another group is a 404 too.
final class NotFoundFailure extends Failure {
  const new();

  @override
  bool get isRetryable => false;
}

/// 422 `validation_failed` or `domain_rule`: the server refused the request.
///
/// [message] comes from the server, already in the user's language (the platform follows `users.locale`).
/// [fieldErrors] holds the messages per form field, for validation failures.
final class RejectedFailure extends Failure {
  const new({required this.code, required this.message, this.fieldErrors = const {}});

  /// `validation_failed` or `domain_rule`.
  final String code;

  final String message;

  final Map<String, List<String>> fieldErrors;

  @override
  bool get isRetryable => false;
}

/// 429 `rate_limited`, such as too many OTP requests. [retryAfter] comes from the `Retry-After` header, when sent.
final class RateLimitedFailure extends Failure {
  const new({this.retryAfter});

  final Duration? retryAfter;

  @override
  bool get isRetryable => true;
}

/// 5xx `server_error`. Not the user's fault, and often brief.
final class ServerFailure extends Failure {
  const new();

  @override
  bool get isRetryable => true;
}

/// Anything else, which means a bug in the app or an API change it doesn't know yet.
///
/// [cause] is for the logs, with no personal data (CLAUDE.md rule 7), and is never shown to the user.
final class UnexpectedFailure extends Failure {
  const new(this.cause);

  final Object? cause;

  @override
  bool get isRetryable => true;
}
