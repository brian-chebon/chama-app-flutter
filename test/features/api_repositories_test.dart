import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/network/api_client.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/data/api_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/groups/data/api_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/data/api_statement_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http.dart';

/// The real repositories against the platform's documented examples (test/fixtures/api/).
void main() {
  late FakeHttpAdapter http;
  late Dio dio;

  setUp(() {
    http = FakeHttpAdapter();
    dio = createApiClient(
      origin: Uri.parse('https://chama.example.com'),
      sessions: InMemorySessionStore(),
      network: FakeNetworkStatus(),
      onUnauthenticated: () {},
      log: false,
      adapter: http,
      retrySleep: (_) async {},
    );
  });

  T value<T>(Result<T> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => fail('Expected a value, got $failure'),
  };

  group('ApiAuthRepository', () {
    late ApiAuthRepository auth;

    setUp(() => auth = ApiAuthRepository(dio, deviceName: 'Chama Ledger (android)', platform: 'android'));

    test('requestOtp posts the phone as typed', () async {
      http.replyFixture(200, 'auth.otp.request');

      final requested = value(await auth.requestOtp('0712 345 678'));

      expect(http.requests.single.uri.path, '/api/v1/auth/otp/request');
      expect(http.requests.single.data, {'phone': '0712 345 678'});
      expect(requested.expiresIn, greaterThan(Duration.zero));
    });

    test('verifyOtp names the device and reads the session', () async {
      http.replyFixture(200, 'auth.otp.verify');

      final session = value(await auth.verifyOtp(phone: '0712345678', code: '123456'));

      expect(http.requests.single.data, {
        'phone': '0712345678',
        'code': '123456',
        'device_name': 'Chama Ledger (android)',
        'platform': 'android',
      });
      expect(session.token, isNotEmpty);
      expect(session.user.name, isNotEmpty);
    });

    test('a wrong code is a RejectedFailure on the code field', () async {
      http.replyProblem(422, fixture('errors.validation'));

      final result = await auth.verifyOtp(phone: '0712345678', code: '000000');

      expect(
        result,
        isA<Err<Session>>().having(
          (err) => err.failure,
          'failure',
          isA<RejectedFailure>().having((f) => f.fieldErrors.keys, 'fields', ['code']),
        ),
      );
    });

    test('signOut posts auth/logout', () async {
      http.reply(204);

      expect(await auth.signOut(), isA<Ok<void>>());
      expect(http.requests.single.uri.path, '/api/v1/auth/logout');
    });
  });

  group('ApiGroupsRepository', () {
    test('memberships reads GET groups', () async {
      http.replyFixture(200, 'groups.index');

      final memberships = value(await ApiGroupsRepository(dio).memberships());

      expect(http.requests.single.uri.path, '/api/v1/groups');
      expect(memberships, isNotEmpty);
    });

    test('summary reads GET groups/{group}', () async {
      http.replyFixture(200, 'groups.show');

      final summary = value(await ApiGroupsRepository(dio).summary('01je6q4m2z8xkx7yv3b9n5t0ra'));

      expect(http.requests.single.uri.path, '/api/v1/groups/01je6q4m2z8xkx7yv3b9n5t0ra');
      expect(summary.group.id, isNotEmpty);
    });

    test("another group's ID is not found", () async {
      http.replyProblem(404, fixture('errors.not-found'));

      expect(
        await ApiGroupsRepository(dio).summary('someone-elses'),
        isA<Err<GroupSummary>>().having((err) => err.failure, 'failure', isA<NotFoundFailure>()),
      );
    });

    test('offline is a network failure, with nothing sent', () async {
      final offline = createApiClient(
        origin: Uri.parse('https://chama.example.com'),
        sessions: InMemorySessionStore(),
        network: FakeNetworkStatus()..online = false,
        onUnauthenticated: () {},
        log: false,
        adapter: http,
      );

      expect(
        await ApiGroupsRepository(offline).memberships(),
        isA<Err<List<Membership>>>().having((err) => err.failure, 'failure', isA<NetworkFailure>()),
      );
      expect(http.requests, isEmpty);
    });
  });

  group('ApiStatementRepository', () {
    test('asks for calendar days and reads the statement', () async {
      http.replyFixture(200, 'members.statement');

      final statement = value(
        await ApiStatementRepository(dio)
            .memberStatement(groupId: 'g1', memberId: 'm1', from: DateTime(2026), to: DateTime(2026, 6, 30, 23, 59)),
      );

      final request = http.requests.single;
      expect(request.uri.path, '/api/v1/groups/g1/members/m1/statement');
      expect(request.uri.queryParameters, {'from': '2026-01-01', 'to': '2026-06-30'});
      expect(statement.accounts, isNotEmpty);
    });

    test("leaves the dates out for the platform's defaults", () async {
      http.replyFixture(200, 'members.statement');

      await ApiStatementRepository(dio).memberStatement(groupId: 'g1', memberId: 'm1');

      expect(http.requests.single.uri.queryParameters, isEmpty);
    });
  });
}
