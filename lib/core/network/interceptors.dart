import 'dart:async';
import 'dart:developer' as developer;

import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_sync/chama_sync.dart' show Backoff;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Fails a request at once when the phone has no connection, instead of waiting for the connect timeout.
///
/// The error is a [DioExceptionType.connectionError], which becomes a `NetworkFailure`. It skips the other error
/// interceptors, so nothing retries a request that can't go anywhere.
final class ConnectivityInterceptor extends Interceptor {
  new(this._network);

  final NetworkStatus _network;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (await _network.isOnline) {
      handler.next(options);
    } else {
      handler.reject(DioException.connectionError(requestOptions: options, reason: 'The phone is offline.'));
    }
  }
}

/// Adds the signed-in session's bearer token, and reports when the platform says it is no longer valid (SPEC §5).
///
/// On a 401 to a request that carried a token, it calls `onUnauthenticated` and leaves the session alone: the auth
/// feature owns sign-in state, so it clears the store and sends the person to sign in. Clearing storage here would
/// leave the screens thinking someone is still signed in. See `SessionExpiry`.
final class AuthInterceptor extends Interceptor {
  new({required this._sessions, required this._onUnauthenticated});

  final SessionStore _sessions;
  final VoidCallback _onUnauthenticated;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = (await _sessions.read())?.token;
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // A 401 without a token (a wrong OTP flow, say) isn't an expired session.
    if (err.response?.statusCode == 401 && err.requestOptions.headers.containsKey('Authorization')) {
      _onUnauthenticated();
    }
    handler.next(err);
  }
}

/// Retries a GET that failed on the way (no connection, a timeout, or a gateway that couldn't reach the platform), up
/// to [maxRetries] times with backoff and jitter (SPEC §5).
///
/// Only GET and HEAD: they change nothing, so sending one twice is safe. A POST is never sent again from here. Sync
/// push retries through the outbox with its idempotency keys, and payments carry an `Idempotency-Key` that a person's
/// "try again" reuses. Other error responses (401, 404, 422, 429, 500) are answers, not accidents, so they aren't
/// retried either.
final class RetryInterceptor extends Interceptor {
  new({required this._dio, this.maxRetries = 2, Backoff? backoff, Future<void> Function(Duration delay)? sleep})
    : _backoff = backoff ?? Backoff(base: const Duration(milliseconds: 500), cap: const Duration(seconds: 4)),
      _sleep = sleep ?? Future<void>.delayed;

  final Dio _dio;
  final int maxRetries;
  final Backoff _backoff;
  final Future<void> Function(Duration delay) _sleep;

  static const _attemptKey = 'retry_attempt';

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final attempt = (options.extra[_attemptKey] as int? ?? 0) + 1;

    if (attempt > maxRetries || !_isIdempotent(options.method) || !_isTransient(err)) {
      handler.next(err);
      return;
    }

    await _sleep(_backoff.delayFor(attempt));
    options.extra[_attemptKey] = attempt;

    try {
      handler.resolve(await _dio.fetch<Object?>(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  static bool _isIdempotent(String method) => const {'GET', 'HEAD'}.contains(method.toUpperCase());

  static bool _isTransient(DioException err) => switch (err.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => true,
    DioExceptionType.badResponse => const {502, 503, 504}.contains(err.response?.statusCode),
    _ => false,
  };
}

/// Logs each request's method, path, status and duration in debug builds.
///
/// Never headers, query strings or bodies: they carry tokens, phone numbers and amounts (CLAUDE.md rule 7). The path
/// only holds IDs.
final class ApiLogInterceptor extends Interceptor {
  new({void Function(String line)? log}) : _log = log ?? _developerLog;

  final void Function(String line) _log;

  static const _startedKey = 'log_started';

  static void _developerLog(String line) => developer.log(line, name: 'api');

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startedKey] = DateTime.now();
    handler.next(options);
  }

  @override
  void onResponse(Response<Object?> response, ResponseInterceptorHandler handler) {
    _log('${response.statusCode} ${_describe(response.requestOptions)}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _log('${err.response?.statusCode ?? err.type.name} ${_describe(err.requestOptions)}');
    handler.next(err);
  }

  static String _describe(RequestOptions options) {
    final started = options.extra[_startedKey];
    final took = started is DateTime ? ' (${DateTime.now().difference(started).inMilliseconds} ms)' : '';
    return '${options.method} ${options.uri.path}$took';
  }
}
