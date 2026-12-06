import 'dart:async';
import 'dart:convert';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/realtime/pusher_realtime.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/realtime/realtime_api.dart';
import 'package:chama_ledger/core/realtime/socket.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Socket implements SocketConnection {
  final _incoming = StreamController<String>();
  final sent = <Map<String, Object?>>[];
  bool closed = false;

  @override
  Stream<String> get messages => _incoming.stream;

  @override
  void send(String text) => sent.add((jsonDecode(text) as Map).cast<String, Object?>());

  @override
  Future<void> close() async {
    closed = true;
    if (!_incoming.isClosed) {
      await _incoming.close();
    }
  }

  void receive(String event, Object? data, {String? channel}) => _incoming.add(
    jsonEncode({'event': event, 'channel': ?channel, 'data': data is String ? data : jsonEncode(data)}),
  );

  void established([String socketId = '123.456']) =>
      receive('pusher:connection_established', {'socket_id': socketId, 'activity_timeout': 30});

  Iterable<String> sentEvents() => sent.map((frame) => frame['event']! as String);
}

final class _Gateway implements RealtimeGateway {
  new({this.enabled = true});

  final bool enabled;
  final signed = <String>[];
  int settingsCalls = 0;

  @override
  Future<Result<RealtimeSettings>> settings() async {
    settingsCalls++;
    return Ok(
      enabled
          ? const RealtimeSettings(enabled: true, key: 'k', host: 'chama.example', userChannel: 'private-user.7')
          : const RealtimeSettings(enabled: false),
    );
  }

  @override
  Future<Result<String>> authorize({required String socketId, required String channel}) async {
    if (channel == 'private-group.not-mine') {
      return const Err(ForbiddenFailure());
    }
    signed.add('$socketId $channel');
    return Ok('k:signed-$channel');
  }
}

void main() {
  late _Gateway gateway;
  late List<_Socket> sockets;
  late List<Uri> opened;
  late PusherRealtime realtime;

  setUp(() {
    gateway = _Gateway();
    sockets = [];
    opened = [];
  });

  PusherRealtime build({bool failFirst = false}) {
    var attempts = 0;
    return realtime = PusherRealtime(
      gateway,
      connect: (uri) async {
        opened.add(uri);
        if (failFirst && attempts++ == 0) {
          throw StateError('no signal');
        }
        final socket = _Socket();
        sockets.add(socket);
        return socket;
      },
    );
  }

  test('connects on the first listener, then signs and joins the channel', () {
    fakeAsync((async) {
      build();
      final heard = <RealtimeEvent>[];
      realtime.group('g1').listen(heard.add);
      async.flushMicrotasks();

      expect(
        opened.single.toString(),
        'wss://chama.example:443/app/k?protocol=7&client=chama-ledger&version=1.0&flutter=true',
      );
      sockets.single.established();
      async.flushMicrotasks();

      expect(gateway.signed, ['123.456 private-group.g1']);
      expect(sockets.single.sent.single, {
        'event': 'pusher:subscribe',
        'data': {'auth': 'k:signed-private-group.g1', 'channel': 'private-group.g1'},
      });

      sockets.single
        ..receive('MeetingUpdated', {'meeting_id': 'm1', 'status': 'scheduled'}, channel: 'private-group.g1')
        ..receive('MeetingUpdated', {'meeting_id': 'm9'}, channel: 'private-group.other');
      async.flushMicrotasks();

      expect(heard.single.name, 'MeetingUpdated');
      expect(heard.single.string('meeting_id'), 'm1');
    });
  });

  test("answers the server's ping, and pings after a silence", () {
    fakeAsync((async) {
      build();
      realtime.group('g1').listen((_) {});
      async.flushMicrotasks();
      sockets.single
        ..established()
        ..receive('pusher:ping', <String, Object?>{});
      async.flushMicrotasks();
      expect(sockets.single.sentEvents(), contains('pusher:pong'));

      async.elapse(const Duration(seconds: 30));
      expect(sockets.single.sentEvents().last, 'pusher:ping');

      // No answer: the connection is dropped and opened again.
      async.elapse(const Duration(seconds: 31));
      expect(sockets.first.closed, isTrue);
      async.elapse(const Duration(seconds: 2));
      expect(sockets, hasLength(2));
    });
  });

  test('joins again after a drop, with backoff', () {
    fakeAsync((async) {
      build(failFirst: true);
      realtime.group('g1').listen((_) {});
      async.flushMicrotasks();
      expect(opened, hasLength(1));
      expect(sockets, isEmpty);

      async.elapse(const Duration(seconds: 1));
      expect(sockets, hasLength(1));
      sockets.single.established('1.1');
      async.flushMicrotasks();

      unawaited(sockets.single.close());
      async
        ..flushMicrotasks()
        ..elapse(const Duration(seconds: 1));
      sockets.last.established('2.2');
      async.flushMicrotasks();

      expect(gateway.signed, ['1.1 private-group.g1', '2.2 private-group.g1']);
      expect(gateway.settingsCalls, 1);
    });
  });

  test('leaves the channel when its last listener goes, and closes when nothing listens', () {
    fakeAsync((async) {
      build();
      final first = realtime.group('g1').listen((_) {});
      final second = realtime.group('g1').listen((_) {});
      final other = realtime.group('g2').listen((_) {});
      async.flushMicrotasks();
      sockets.single.established();
      async.flushMicrotasks();
      expect(gateway.signed, hasLength(2));

      unawaited(first.cancel());
      async.flushMicrotasks();
      expect(sockets.single.sentEvents(), isNot(contains('pusher:unsubscribe')));

      unawaited(second.cancel());
      async.flushMicrotasks();
      expect(sockets.single.sent.last, {
        'event': 'pusher:unsubscribe',
        'data': {'channel': 'private-group.g1'},
      });
      expect(sockets.single.closed, isFalse);

      unawaited(other.cancel());
      async.flushMicrotasks();
      expect(sockets.single.closed, isTrue);
      async.elapse(const Duration(minutes: 1));
      expect(sockets, hasLength(1));
    });
  });

  test("routes the person's own channel to mine(), inbox messages included", () {
    fakeAsync((async) {
      build();
      final heard = <RealtimeEvent>[];
      realtime.mine().listen(heard.add);
      async.flushMicrotasks();
      sockets.single.established();
      async.flushMicrotasks();
      expect(gateway.signed, ['123.456 private-user.7']);

      sockets.single
        ..receive('PaymentConfirmed', {'payment_id': 'p1', 'status': 'paid'}, channel: 'private-user.7')
        ..receive(RealtimeEvent.inboxMessage, {'id': 'n1', 'title': 'Payment received'}, channel: 'private-user.7');
      async.flushMicrotasks();

      expect(heard.map((e) => e.name), ['PaymentConfirmed', RealtimeEvent.inboxMessage]);
      expect(heard.first.string('payment_id'), 'p1');
    });
  });

  test('stays off when the platform has live updates off, and never retries', () {
    fakeAsync((async) {
      gateway = _Gateway(enabled: false);
      build();
      final statuses = <RealtimeStatus>[];
      realtime.status.listen(statuses.add);
      realtime.group('g1').listen((_) {});
      async
        ..flushMicrotasks()
        ..elapse(const Duration(minutes: 5));

      expect(opened, isEmpty);
      expect(statuses.last, RealtimeStatus.off);
      expect(gateway.settingsCalls, 1);
    });
  });

  test('a refused join changes nothing else', () {
    fakeAsync((async) {
      build();
      realtime.group('not-mine').listen((_) {});
      realtime.group('g1').listen((_) {});
      async.flushMicrotasks();
      sockets.single.established();
      async.flushMicrotasks();

      expect(sockets.single.sent.map((f) => (f['data']! as Map)['channel']), ['private-group.g1']);
    });
  });

  test('reports connecting, then connected', () {
    fakeAsync((async) {
      build();
      final statuses = <RealtimeStatus>[];
      realtime.status.listen(statuses.add);
      realtime.group('g1').listen((_) {});
      async.flushMicrotasks();
      sockets.single.established();
      async.flushMicrotasks();

      expect(statuses, [RealtimeStatus.off, RealtimeStatus.connecting, RealtimeStatus.connected]);
    });
  });

  test('closes in the background and opens again on return, joining the same channels', () {
    fakeAsync((async) {
      build();
      realtime.group('g1').listen((_) {});
      async.flushMicrotasks();
      sockets.single.established('1.1');
      async.flushMicrotasks();

      realtime.pause();
      async
        ..flushMicrotasks()
        ..elapse(const Duration(minutes: 5));
      expect(sockets.single.closed, isTrue);
      expect(sockets, hasLength(1));

      realtime.resume();
      async.flushMicrotasks();
      sockets.last.established('2.2');
      async.flushMicrotasks();

      expect(sockets, hasLength(2));
      expect(gateway.signed, ['1.1 private-group.g1', '2.2 private-group.g1']);
    });
  });

  test('forgets the person on sign-out: the next connection asks for settings again', () {
    fakeAsync((async) {
      build();
      realtime.mine().listen((_) {});
      async.flushMicrotasks();
      sockets.single.established();
      async.flushMicrotasks();

      unawaited(realtime.forget());
      async
        ..flushMicrotasks()
        ..elapse(const Duration(seconds: 1));

      expect(gateway.settingsCalls, 2);
    });
  });
}
