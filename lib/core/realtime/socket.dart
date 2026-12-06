import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

/// The text frames of one WebSocket connection. An interface, so the protocol code is tested without a network.
abstract interface class SocketConnection {
  /// Frames from the server. Ends when the connection closes, from either side.
  Stream<String> get messages;

  void send(String text);

  Future<void> close();
}

/// Opens a connection to [uri], or throws if it can't.
typedef SocketConnector = Future<SocketConnection> Function(Uri uri);

/// The real thing: `package:web_socket_channel`, on every platform including the web.
Future<SocketConnection> connectWebSocket(Uri uri) async {
  final channel = WebSocketChannel.connect(uri);
  await channel.ready;
  return _WebSocketConnection(channel);
}

final class _WebSocketConnection implements SocketConnection {
  new(this._channel);

  final WebSocketChannel _channel;

  @override
  late final Stream<String> messages = _channel.stream.where((frame) => frame is String).cast<String>();

  @override
  void send(String text) => _channel.sink.add(text);

  @override
  Future<void> close() => _channel.sink.close();
}
