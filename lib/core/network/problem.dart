import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:dio/dio.dart';

/// Runs one API call and turns what can go wrong into a [Failure], so repositories never throw for an expected problem.
///
/// [request] does the call and parses the response. A [DioException] becomes the matching failure
/// ([failureFromDio]); a response the app can't read (a [FormatException], or json_serializable's
/// `CheckedFromJsonException` in checked mode) becomes an [UnexpectedFailure], because it means the API changed or the
/// app has a bug.
Future<Result<T>> guard<T>(Future<T> Function() request) async {
  try {
    return Ok(await request());
  } on DioException catch (error) {
    return Err(failureFromDio(error));
  } on Exception catch (error) {
    return Err(UnexpectedFailure(error));
  }
}

/// The `data` member of the platform's JSON envelope (`{"data": …}`, platform SPEC §13).
///
/// Throws a [FormatException] when the body has another shape, which [guard] reports as an [UnexpectedFailure].
T dataOf<T>(Response<Object?> response) {
  final body = response.data;
  if (body is Map<String, dynamic>) {
    final data = body['data'];
    if (data is T) {
      return data;
    }
  }
  throw FormatException('Expected {"data": $T} from ${response.requestOptions.path}');
}

/// Maps a failed request to a [Failure], following the platform's problem+json `code`s (platform SPEC §13).
Failure failureFromDio(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
    case DioExceptionType.connectionError:
      return const NetworkFailure();
    case DioExceptionType.badResponse:
      final response = error.response;
      return response == null ? UnexpectedFailure(error.message) : failureFromResponse(response);
    case DioExceptionType.badCertificate:
    case DioExceptionType.cancel:
    case DioExceptionType.unknown:
      // The cause only goes to the logs (CLAUDE.md rule 7): the exception's own text, never the request body.
      return UnexpectedFailure(error.error ?? error.type.name);
  }
}

/// Maps an error response to a [Failure] by its status, reading the problem+json body where the status needs it.
Failure failureFromResponse(Response<Object?> response) {
  final problem = Problem.fromBody(response.data);
  final status = response.statusCode ?? 0;

  return switch (status) {
    401 => const UnauthenticatedFailure(),
    403 => const ForbiddenFailure(),
    404 => const NotFoundFailure(),
    422 => RejectedFailure(
      code: problem.code ?? 'validation_failed',
      message: problem.detail ?? problem.title ?? '',
      fieldErrors: problem.errors,
    ),
    429 => RateLimitedFailure(retryAfter: _retryAfter(response.headers.value('retry-after'))),
    >= 500 => const ServerFailure(),
    _ => UnexpectedFailure('HTTP $status ${problem.code ?? ''}'.trim()),
  };
}

/// `Retry-After` in seconds. The platform never sends the HTTP-date form.
Duration? _retryAfter(String? header) {
  final seconds = int.tryParse(header?.trim() ?? '');
  return seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
}

/// The members of an RFC 9457 `application/problem+json` body that the app reads.
final class Problem {
  const new({this.code, this.title, this.detail, this.errors = const {}});

  /// Reads [body] leniently: an error page from a proxy, or no body at all, gives an empty problem rather than throwing.
  factory fromBody(Object? body) {
    if (body is! Map<String, dynamic>) {
      return const Problem();
    }

    final errors = <String, List<String>>{};
    final rawErrors = body['errors'];
    if (rawErrors is Map<String, dynamic>) {
      for (final MapEntry(:key, :value) in rawErrors.entries) {
        if (value is List) {
          errors[key] = [for (final message in value) '$message'];
        }
      }
    }

    return Problem(
      code: _string(body['code']),
      title: _string(body['title']),
      detail: _string(body['detail']),
      errors: errors,
    );
  }

  /// The machine-readable reason, such as `validation_failed`, `domain_rule` or `sync_reset_required`.
  final String? code;

  final String? title;

  /// Already in the signed-in person's language: the platform follows `users.locale`.
  final String? detail;

  /// Validation messages per field, such as `{"code": ["That code is wrong or has expired."]}`.
  final Map<String, List<String>> errors;

  static String? _string(Object? value) => value is String && value.isNotEmpty ? value : null;
}
