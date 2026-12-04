import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:dio/dio.dart';

/// chama_sync's [SyncTransport] over the API client, for one group (platform SPEC §14).
///
/// Every failure becomes a [SyncTransportException] carrying the HTTP status and the problem+json `code`, which is
/// what the engine decides on: 401/403 stop the run, 410 `sync_reset_required` drops the local copy and pulls again,
/// anything else backs off and retries.
final class DioSyncTransport implements SyncTransport {
  new(this._dio, this.groupId);

  final Dio _dio;
  final String groupId;

  @override
  Future<PushResponse> push(List<OutboxMutation> batch) => _send(() async {
    final response = await _dio.post<Object?>(
      'groups/$groupId/sync/push',
      data: {
        'mutations': [for (final mutation in batch) mutation.toWire()],
      },
    );
    return PushResponse.fromJson(_body(response));
  });

  @override
  Future<PullResponse> pull(String? cursor) => _send(() async {
    final response = await _dio.get<Object?>('groups/$groupId/sync/pull', queryParameters: {'cursor': ?cursor});
    return PullResponse.fromJson(_body(response));
  });

  static Future<T> _send<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (error) {
      final response = error.response;
      final problem = Problem.fromBody(response?.data);
      throw SyncTransportException(
        problem.detail ?? problem.title ?? error.message ?? error.type.name,
        statusCode: response?.statusCode,
        code: problem.code,
      );
    } on FormatException catch (error) {
      // A 200 the app can't read: the engine treats it as a failed attempt and backs off.
      throw SyncTransportException('Unreadable sync response: ${error.message}');
    }
  }

  static Map<String, Object?> _body(Response<Object?> response) {
    final body = response.data;
    if (body is Map<String, dynamic>) {
      return body;
    }
    throw FormatException('Expected a JSON object from ${response.requestOptions.path}');
  }
}
