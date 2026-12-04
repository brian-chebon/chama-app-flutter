import 'package:chama_ledger/core/network/api_client.dart';
import 'package:chama_ledger/core/network/interceptors.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

final _session = Session(
  token: '7|secret-token',
  expiresAt: DateTime.utc(2027),
  user: const User(id: 1, name: 'Amani Mfano', locale: 'en'),
);

void main() {
  late FakeHttpAdapter http;
  late FakeNetworkStatus network;
  late InMemorySessionStore sessions;
  late List<Duration> sleeps;
  late int expired;

  Dio client({bool log = false}) => createApiClient(
    origin: Uri.parse('https://chama.example.com'),
    sessions: sessions,
    network: network,
    onUnauthenticated: () => expired++,
    log: log,
    adapter: http,
    retrySleep: (delay) async => sleeps.add(delay),
  );

  setUp(() {
    http = FakeHttpAdapter();
    network = FakeNetworkStatus();
    sessions = InMemorySessionStore();
    sleeps = [];
    expired = 0;
  });

  test('sends to /api/v1 on the flavor origin, asking for JSON, with the SPEC §5 timeouts', () async {
    http.reply(200, {'data': <Object?>[]});

    final dio = client();
    await dio.get<Object?>('groups');

    final request = http.requests.single;
    expect(request.uri.toString(), 'https://chama.example.com/api/v1/groups');
    expect(request.headers['Accept'], 'application/json');
    expect(dio.options.connectTimeout, const Duration(seconds: 15));
    expect(dio.options.receiveTimeout, const Duration(seconds: 30));
  });

  group('auth', () {
    test('adds the bearer token when someone is signed in', () async {
      await sessions.write(_session);
      http.reply(200, {'data': <Object?>[]});

      await client().get<Object?>('groups');

      expect(http.requests.single.headers['Authorization'], 'Bearer 7|secret-token');
    });

    test('sends no token when signed out', () async {
      http.reply(200, {'data': <Object?>[]});

      await client().get<Object?>('groups');

      expect(http.requests.single.headers.containsKey('Authorization'), isFalse);
    });

    test('a 401 to a signed-in request reports the expired session and leaves the store alone', () async {
      await sessions.write(_session);
      http.replyProblem(401, fixture('errors.unauthenticated'));

      await expectLater(client().get<Object?>('me'), throwsA(isA<DioException>()));

      expect(expired, 1);
      // The auth feature clears it, so the screens and the store agree (SessionExpiry).
      expect(await sessions.read(), _session);
    });

    test('a 401 with no token sent is not an expired session', () async {
      http.replyProblem(401, fixture('errors.unauthenticated'));

      await expectLater(client().get<Object?>('me'), throwsA(isA<DioException>()));

      expect(expired, 0);
    });
  });

  group('retries', () {
    test('a GET that lost its connection is sent again, after a backoff', () async {
      http
        ..fail(DioExceptionType.connectionError)
        ..reply(200, {'data': <Object?>[]});

      final response = await client().get<Object?>('groups');

      expect(response.statusCode, 200);
      expect(http.requests, hasLength(2));
      expect(sleeps, hasLength(1));
      expect(sleeps.single, lessThanOrEqualTo(const Duration(milliseconds: 500)));
    });

    test('a GET is tried at most three times', () async {
      http
        ..fail(DioExceptionType.receiveTimeout)
        ..fail(DioExceptionType.receiveTimeout)
        ..fail(DioExceptionType.receiveTimeout);

      await expectLater(
        client().get<Object?>('groups'),
        throwsA(isA<DioException>().having((e) => e.type, 'type', DioExceptionType.receiveTimeout)),
      );

      expect(http.requests, hasLength(3));
      expect(sleeps, hasLength(2));
    });

    test("a gateway that couldn't reach the platform (502, 503, 504) is retried", () async {
      http
        ..reply(503)
        ..reply(200, {'data': <Object?>[]});

      expect((await client().get<Object?>('groups')).statusCode, 200);
      expect(http.requests, hasLength(2));
    });

    test('an answer from the platform is not retried, a 500 included', () async {
      http.replyProblem(500, {'status': 500, 'code': 'server_error'});

      await expectLater(client().get<Object?>('groups'), throwsA(isA<DioException>()));

      expect(http.requests, hasLength(1));
    });

    test('a POST is never sent twice from here, even after a lost connection', () async {
      http.fail(DioExceptionType.connectionError);

      await expectLater(
        client().post<Object?>('auth/otp/request', data: {'phone': '0712345678'}),
        throwsA(isA<DioException>()),
      );

      expect(http.requests, hasLength(1));
      expect(sleeps, isEmpty);
    });
  });

  test('offline, nothing is sent and nothing is retried', () async {
    network.online = false;

    await expectLater(
      client().get<Object?>('groups'),
      throwsA(isA<DioException>().having((e) => e.type, 'type', DioExceptionType.connectionError)),
    );

    expect(http.requests, isEmpty);
    expect(sleeps, isEmpty);
  });

  test('the debug log shows method, path, status and time, never the token, query or body', () async {
    final lines = <String>[];
    await sessions.write(_session);
    http.reply(200, {'data': <Object?>[]});

    final dio = client()..interceptors.add(ApiLogInterceptor(log: lines.add));
    await dio.get<Object?>('groups', queryParameters: {'phone': '+254712345678'});

    expect(lines, hasLength(1));
    expect(lines.single, matches(RegExp(r'^200 GET /api/v1/groups \(\d+ ms\)$')));
  });
}
