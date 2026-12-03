import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';

/// The words for a [Failure].
extension FailureMessage on Failure {
  /// What went wrong, in the user's language. A rejection shows the server's own message, which the platform has
  /// already written in the user's language.
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    NetworkFailure() => l10n.failureNetwork,
    UnauthenticatedFailure() => l10n.failureUnauthenticated,
    ForbiddenFailure() => l10n.failureForbidden,
    NotFoundFailure() => l10n.failureNotFound,
    RejectedFailure(:final message) => message,
    RateLimitedFailure() => l10n.failureRateLimited,
    ServerFailure() => l10n.failureServer,
    UnexpectedFailure() => l10n.failureUnexpected,
  };
}
