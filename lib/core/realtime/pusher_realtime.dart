import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/realtime/realtime_api.dart';
import 'package:chama_ledger/core/realtime/socket.dart';
import 'package:chama_ledger/core/result.dart';

/// [Realtime] over Laravel Reverb, which speaks the Pusher protocol (version 7).
///
/// - **Only while something listens.** The first listener opens the connection and the last one closes it, so a phone
///   on the home screen alone keeps no socket open for screens nobody is looking at.
/// - **Private channels.** Each join is signed by the platform (`POST broadcasting/auth`) for this connection's socket
///   id; the platform refuses groups the person isn't active in.
/// - **Reconnects** after a drop with backoff (1 s, doubling, at most [maxBackoff]) and joins every channel again.
/// - **Keeps alive:** answers the server's pings, and pings after [RealtimeSettings]'s activity timeout of silence;
///   no answer within [pongTimeout] counts as a drop.
final class PusherRealtime implements Realtime {
  new(
    this._gateway, {
    this._connect = connectWebSocket,
    this.maxBackoff = const Duration(seconds: 30),
    this.pongTimeout = const Duration(seconds: 30),
  });

  final RealtimeGateway _gateway;
  final SocketConnector _connect;
  final Duration maxBackoff;
  final Duration pongTimeout;

  static const _mine = '@mine';

  final _channels = <String, _Channel>{};
  final _statusChanges = StreamController<RealtimeStatus>.broadcast();
  RealtimeStatus _status = RealtimeStatus.off;

  RealtimeSettings? _settings;
  SocketConnection? _socket;
  String? _socketId;
  bool _running = false;
  bool _disposed = false;
  bool _paused = false;
  int _failures = 0;
  Duration _activityTimeout = const Duration(seconds: 120);
  Timer? _silence;
  Completer<void>? _closed;

  @override
  Stream<RealtimeEvent> group(String groupId) => _listen('private-group.$groupId');

  @override
  Stream<RealtimeEvent> mine() => _listen(_mine);

  @override
  Stream<RealtimeStatus> get status {
    // Subscribed to the changes in onListen, synchronously, so no change between the first value and them is lost.
    late final StreamController<RealtimeStatus> controller;
    StreamSubscription<RealtimeStatus>? changes;
    controller = StreamController<RealtimeStatus>(
      onListen: () {
        controller.add(_status);
        changes = _statusChanges.stream.listen(controller.add);
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<void> forget() async {
    _settings = null;
    await _socket?.close();
    _onClosed();
  }

  @override
  void pause() {
    _paused = true;
    unawaited(_socket?.close());
    _onClosed();
  }

  @override
  void resume() {
    _paused = false;
    _start();
  }

  /// Closes the connection for good, when the app's services are torn down.
  Future<void> dispose() async {
    _disposed = true;
    _silence?.cancel();
    for (final channel in _channels.values) {
      for (final listener in [...channel.listeners]) {
        await listener.close();
      }
    }
    _channels.clear();
    await _socket?.close();
    await _statusChanges.close();
  }

  Stream<RealtimeEvent> _listen(String key) {
    late final StreamController<RealtimeEvent> listener;
    listener = StreamController<RealtimeEvent>(
      onListen: () {
        final channel = _channels.putIfAbsent(key, () => _Channel(key));
        channel.listeners.add(listener);
        if (channel.listeners.length == 1 && !_paused) {
          _socketId != null ? unawaited(_join(channel)) : _start();
        }
      },
      onCancel: () {
        final channel = _channels[key];
        if (channel == null) {
          return;
        }
        channel.listeners.remove(listener);
        if (channel.listeners.isEmpty) {
          _leave(channel);
        }
      },
    );
    return listener.stream;
  }

  bool get _wanted => !_disposed && !_paused && _channels.values.any((channel) => channel.listeners.isNotEmpty);

  void _start() {
    if (_running || !_wanted) {
      return;
    }
    _running = true;
    unawaited(_run().whenComplete(() => _running = false));
  }

  Future<void> _run() async {
    while (_wanted) {
      _setStatus(RealtimeStatus.connecting);

      final settings = _settings ?? await _loadSettings();
      if (settings == null) {
        await _backoff();
        continue;
      }
      if (!settings.enabled) {
        // Live updates are off on this platform: screens keep polling, and nothing is retried.
        _setStatus(RealtimeStatus.off);
        return;
      }

      try {
        final socket = await _connect(settings.socketUri);
        if (!_wanted) {
          await socket.close();
          break;
        }
        _socket = socket;
        _closed = Completer<void>();
        final frames = socket.messages.listen(_onFrame, onDone: _onClosed, onError: (Object _) => _onClosed());
        await _closed!.future;
        // Not awaited: after the socket's done event there is nothing left to cancel, and waiting can stall.
        unawaited(frames.cancel());
      } on Object {
        // No connection (no signal, the server down): try again later.
      }

      _socket = null;
      _socketId = null;
      _silence?.cancel();
      for (final channel in _channels.values) {
        channel.joined = false;
      }
      if (_wanted) {
        await _backoff();
      }
    }
    _setStatus(RealtimeStatus.off);
  }

  Future<RealtimeSettings?> _loadSettings() async {
    final result = await _gateway.settings();
    if (result case Ok(value: final settings)) {
      _settings = settings;
      return settings;
    }
    return null;
  }

  Future<void> _backoff() async {
    final seconds = math.min(maxBackoff.inSeconds, 1 << math.min(_failures, 10));
    _failures++;
    await Future<void>.delayed(Duration(seconds: seconds));
  }

  void _onClosed() {
    if (_closed case final closed? when !closed.isCompleted) {
      closed.complete();
    }
  }

  void _onFrame(String text) {
    _expectActivity();
    final Map<String, Object?> frame;
    try {
      frame = (jsonDecode(text) as Map).cast<String, Object?>();
    } on FormatException {
      return;
    }
    final event = frame['event'];
    final channel = frame['channel'] is String ? frame['channel']! as String : null;
    final data = _decode(frame['data']);

    switch (event) {
      case 'pusher:connection_established':
        _socketId = data['socket_id'] as String?;
        if (data['activity_timeout'] case final int seconds) {
          _activityTimeout = Duration(seconds: seconds);
        }
        _failures = 0;
        _setStatus(RealtimeStatus.connected);
        for (final channel in _channels.values.where((c) => c.listeners.isNotEmpty)) {
          unawaited(_join(channel));
        }
      case 'pusher:ping':
        _send({'event': 'pusher:pong', 'data': <String, Object?>{}});
      case 'pusher_internal:subscription_succeeded' when channel != null:
        _channels[_keyOf(channel)]?.joined = true;
      case final String name when channel != null && !name.startsWith('pusher'):
        final listeners = _channels[_keyOf(channel)]?.listeners ?? const <StreamController<RealtimeEvent>>{};
        final received = RealtimeEvent(channel, name, data);
        for (final listener in [...listeners]) {
          listener.add(received);
        }
    }
  }

  Future<void> _join(_Channel channel) async {
    final socketId = _socketId;
    final name = _nameOf(channel.key);
    if (socketId == null || name == null) {
      return;
    }
    final signed = await _gateway.authorize(socketId: socketId, channel: name);
    // The connection may have dropped, or everyone left, while the platform answered.
    if (socketId != _socketId || channel.listeners.isEmpty) {
      return;
    }
    if (signed case Ok(value: final auth)) {
      _send({
        'event': 'pusher:subscribe',
        'data': {'auth': auth, 'channel': name},
      });
    }
  }

  void _leave(_Channel channel) {
    _channels.remove(channel.key);
    final name = _nameOf(channel.key);
    if (_socketId != null && name != null) {
      _send({
        'event': 'pusher:unsubscribe',
        'data': {'channel': name},
      });
    }
    if (!_wanted) {
      unawaited(_socket?.close());
      _onClosed();
    }
  }

  /// Silence for the activity timeout: ask the server if it is still there; no answer in [pongTimeout] is a drop.
  void _expectActivity() {
    _silence?.cancel();
    _silence = Timer(_activityTimeout, () {
      _send({'event': 'pusher:ping', 'data': <String, Object?>{}});
      _silence = Timer(pongTimeout, () {
        unawaited(_socket?.close());
        _onClosed();
      });
    });
  }

  void _send(Map<String, Object?> frame) => _socket?.send(jsonEncode(frame));

  String? _nameOf(String key) => key == _mine ? _settings?.userChannel : key;

  String _keyOf(String name) => name == _settings?.userChannel ? _mine : name;

  void _setStatus(RealtimeStatus status) {
    if (status != _status && !_statusChanges.isClosed) {
      _status = status;
      _statusChanges.add(status);
    }
  }

  /// The protocol sends `data` as a JSON string; the payload is a map.
  static Map<String, Object?> _decode(Object? data) => switch (data) {
    final String text => switch (_tryJson(text)) {
      final Map<dynamic, dynamic> map => map.cast<String, Object?>(),
      _ => const {},
    },
    final Map<dynamic, dynamic> map => map.cast<String, Object?>(),
    _ => const {},
  };

  static Object? _tryJson(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }
}

final class _Channel {
  new(this.key);

  final String key;
  final listeners = <StreamController<RealtimeEvent>>{};
  bool joined = false;
}
