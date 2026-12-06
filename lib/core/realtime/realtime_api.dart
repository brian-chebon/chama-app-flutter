import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:dio/dio.dart';

/// Where to connect, from `GET realtime`. [enabled] false means the platform has live updates off.
final class RealtimeSettings {
  const new({
    required this.enabled,
    this.key = '',
    this.host = '',
    this.port = 443,
    this.secure = true,
    this.userChannel = '',
  });

  factory fromJson(Map<String, dynamic> json) {
    if (json['enabled'] != true) {
      return const RealtimeSettings(enabled: false);
    }
    return RealtimeSettings(
      enabled: true,
      key: json['key'] as String,
      host: json['host'] as String,
      port: json['port'] as int,
      secure: json['scheme'] == 'https',
      userChannel: json['user_channel'] as String,
    );
  }

  final bool enabled;
  final String key;
  final String host;
  final int port;
  final bool secure;

  /// `private-user.{id}`: this person's own channel.
  final String userChannel;

  /// The Pusher protocol's WebSocket address for this app key.
  Uri get socketUri => Uri(
    scheme: secure ? 'wss' : 'ws',
    host: host,
    port: port,
    path: '/app/$key',
    queryParameters: const {'protocol': '7', 'client': 'chama-ledger', 'version': '1.0', 'flutter': 'true'},
  );
}

/// The two calls the live connection makes to the platform, with the session's token.
abstract interface class RealtimeGateway {
  Future<Result<RealtimeSettings>> settings();

  /// Signs this connection's ([socketId]) join of [channel]: the `auth` string Reverb checks.
  Future<Result<String>> authorize({required String socketId, required String channel});
}

/// [RealtimeGateway] over the platform's API (`GET realtime`, `POST broadcasting/auth`).
final class ApiRealtimeGateway implements RealtimeGateway {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<RealtimeSettings>> settings() => guard(() async {
    final response = await _dio.get<Object?>('realtime');
    return RealtimeSettings.fromJson(dataOf<Map<String, dynamic>>(response));
  });

  @override
  Future<Result<String>> authorize({required String socketId, required String channel}) => guard(() async {
    final response = await _dio.post<Object?>(
      'broadcasting/auth',
      data: {'socket_id': socketId, 'channel_name': channel},
    );
    return (response.data! as Map<String, dynamic>)['auth'] as String;
  });
}
