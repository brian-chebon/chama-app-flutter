import 'package:chama_ledger/core/realtime/realtime_api.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

// Contract tests: the platform's documented live-update answers (test/fixtures/api/realtime*.json).
void main() {
  late FakeHttpAdapter http;
  late ApiRealtimeGateway gateway;

  setUp(() {
    http = FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http;
    gateway = ApiRealtimeGateway(dio);
  });

  T ok<T>(Result<T> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => throw StateError('$failure'),
  };

  test('reads where to connect, and builds the Pusher protocol address', () async {
    http.replyFixture(200, 'realtime');

    final settings = ok(await gateway.settings());

    expect(http.requests.single.path, 'realtime');
    expect(settings.enabled, isTrue);
    expect(settings.userChannel, 'private-user.7');
    expect(
      settings.socketUri.toString(),
      'wss://chama.example:443/app/chama-reverb-key?protocol=7&client=chama-ledger&version=1.0&flutter=true',
    );
  });

  test('reads live updates turned off', () async {
    http.replyFixture(200, 'realtime.off');

    expect(ok(await gateway.settings()).enabled, isFalse);
  });

  test('asks the platform to sign a channel join for this connection', () async {
    http.replyFixture(200, 'broadcasting.auth');

    final auth = ok(await gateway.authorize(socketId: '123.456', channel: 'private-group.g1'));

    final request = http.requests.single;
    expect(request.method, 'POST');
    expect(request.path, 'broadcasting/auth');
    expect(request.data, {'socket_id': '123.456', 'channel_name': 'private-group.g1'});
    expect(auth, startsWith('chama-reverb-key:'));
  });

  test('a refused join is a failure, not an answer', () async {
    http.reply(403, {'message': 'This action is unauthorized.'});

    expect(await gateway.authorize(socketId: '1.2', channel: 'private-group.not-mine'), isA<Err<String>>());
  });
}
