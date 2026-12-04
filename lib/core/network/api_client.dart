import 'package:chama_ledger/core/network/interceptors.dart';
import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// The dio client for the platform's REST API v1 (SPEC §5, platform SPEC §13).
///
/// [origin] is the flavor's `API_BASE_URL` (a bare origin), and paths are relative to `/api/v1/`, so a repository asks
/// for `groups/$id`. The interceptors run in this order:
/// 1. [ConnectivityInterceptor]: no connection, no request.
/// 2. [AuthInterceptor]: the bearer token, and [onUnauthenticated] on a 401.
/// 3. [RetryInterceptor]: GETs that failed on the way, at most twice.
/// 4. [ApiLogInterceptor]: method, path, status and time, in debug builds only ([log]).
///
/// [adapter] replaces the HTTP layer in tests.
Dio createApiClient({
  required Uri origin,
  required SessionStore sessions,
  required NetworkStatus network,
  required VoidCallback onUnauthenticated,
  bool log = kDebugMode,
  HttpClientAdapter? adapter,
  Future<void> Function(Duration delay)? retrySleep,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: origin.resolve('/api/v1/').toString(),
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Accept': 'application/json'},
    ),
  );

  if (adapter != null) {
    dio.httpClientAdapter = adapter;
  }

  dio.interceptors.addAll([
    ConnectivityInterceptor(network),
    AuthInterceptor(sessions: sessions, onUnauthenticated: onUnauthenticated),
    RetryInterceptor(dio: dio, sleep: retrySleep),
    if (log) ApiLogInterceptor(),
  ]);

  return dio;
}
