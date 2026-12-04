import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

Response<Object?> _response(int status, Object? body, {Map<String, List<String>> headers = const {}}) => Response(
  requestOptions: RequestOptions(path: '/api/v1/test'),
  statusCode: status,
  data: body,
  headers: Headers.fromMap(headers),
);

Failure _failure(int status, Object? body, {Map<String, List<String>> headers = const {}}) => failureFromDio(
  DioException.badResponse(
    statusCode: status,
    requestOptions: RequestOptions(path: '/api/v1/test'),
    response: _response(status, body, headers: headers),
  ),
);

void main() {
  group('failureFromDio maps the platform examples', () {
    test('422 validation_failed keeps the message and the field errors', () {
      final failure = _failure(422, fixture('errors.validation'));

      expect(failure, isA<RejectedFailure>());
      final rejected = failure as RejectedFailure;
      expect(rejected.code, 'validation_failed');
      expect(rejected.message, 'That code is wrong or has expired. Ask for a new one.');
      expect(rejected.fieldErrors, {
        'code': ['That code is wrong or has expired. Ask for a new one.'],
      });
      expect(rejected.isRetryable, isFalse);
    });

    test('401 is an ended session, 404 is not found', () {
      expect(_failure(401, fixture('errors.unauthenticated')), isA<UnauthenticatedFailure>());
      expect(_failure(404, fixture('errors.not-found')), isA<NotFoundFailure>());
    });
  });

  group('failureFromDio by status', () {
    test('422 domain_rule reads the detail', () {
      final failure = _failure(422, {'status': 422, 'code': 'domain_rule', 'detail': 'Michango imefungwa.'});

      expect(failure, isA<RejectedFailure>().having((f) => f.code, 'code', 'domain_rule'));
      expect((failure as RejectedFailure).message, 'Michango imefungwa.');
      expect(failure.fieldErrors, isEmpty);
    });

    test('403 is forbidden', () {
      expect(_failure(403, {'code': 'forbidden'}), isA<ForbiddenFailure>());
    });

    test('429 reads Retry-After in seconds', () {
      final failure = _failure(
        429,
        {'code': 'rate_limited'},
        headers: {
          'retry-after': ['42'],
        },
      );

      expect(failure, isA<RateLimitedFailure>());
      expect((failure as RateLimitedFailure).retryAfter, const Duration(seconds: 42));
      expect(failure.isRetryable, isTrue);
    });

    test('429 without Retry-After has no wait', () {
      expect((_failure(429, null) as RateLimitedFailure).retryAfter, isNull);
    });

    test("a 5xx is the server's, even with a proxy's HTML page as the body", () {
      expect(_failure(500, {'code': 'server_error'}), isA<ServerFailure>());
      expect(_failure(503, '<html>Bad gateway</html>'), isA<ServerFailure>());
    });

    test('any other status is unexpected', () {
      expect(_failure(418, null), isA<UnexpectedFailure>());
    });
  });

  group('failureFromDio for failures on the way', () {
    for (final type in [
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.transformTimeout,
    ]) {
      test('${type.name} is a network failure', () {
        expect(failureFromDio(DioException(requestOptions: RequestOptions(), type: type)), isA<NetworkFailure>());
      });
    }

    test('a bad certificate is unexpected, not something to retry blindly', () {
      expect(
        failureFromDio(DioException(requestOptions: RequestOptions(), type: DioExceptionType.badCertificate)),
        isA<UnexpectedFailure>(),
      );
    });
  });

  group('guard', () {
    test('passes the value through', () async {
      expect(await guard(() async => 7), isA<Ok<int>>().having((ok) => ok.value, 'value', 7));
    });

    test('turns a dio error into its failure', () async {
      final result = await guard<int>(
        () => throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError),
      );

      expect(result, isA<Err<int>>().having((err) => err.failure, 'failure', isA<NetworkFailure>()));
    });

    test('turns an unreadable response into an unexpected failure', () async {
      final result = await guard<int>(() => throw const FormatException('Expected {"data": …}'));

      expect(result, isA<Err<int>>().having((err) => err.failure, 'failure', isA<UnexpectedFailure>()));
    });
  });

  group('dataOf', () {
    test('reads the data member', () {
      expect(
        dataOf<Map<String, dynamic>>(
          _response(200, {
            'data': {'id': 'g1'},
          }),
        ),
        {'id': 'g1'},
      );
    });

    test('refuses another shape', () {
      expect(() => dataOf<List<dynamic>>(_response(200, {'data': <String, dynamic>{}})), throwsFormatException);
      expect(() => dataOf<List<dynamic>>(_response(200, 'text')), throwsFormatException);
    });
  });

  test('Problem reads a body leniently', () {
    expect(Problem.fromBody(null).code, isNull);
    expect(Problem.fromBody('<html>').errors, isEmpty);
    expect(Problem.fromBody({'code': '', 'title': 'Not found.'}).code, isNull);
    expect(Problem.fromBody({'code': '', 'title': 'Not found.'}).title, 'Not found.');
  });
}
