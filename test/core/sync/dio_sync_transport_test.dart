import 'package:chama_ledger/core/network/api_client.dart';
import 'package:chama_ledger/core/sync/dio_sync_transport.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

void main() {
  late FakeHttpAdapter http;
  late DioSyncTransport transport;

  setUp(() {
    http = FakeHttpAdapter();
    final dio = createApiClient(
      origin: Uri.parse('https://chama.example.com'),
      sessions: InMemorySessionStore(),
      network: FakeNetworkStatus(),
      onUnauthenticated: () {},
      log: false,
      adapter: http,
      retrySleep: (_) async {},
    );
    transport = DioSyncTransport(dio, '01je6q4m2z8xkx7yv3b9n5t0ra');
  });

  group('push', () {
    final mutation = OutboxMutation(
      id: '01JE6Q4M2Z0000000000000901',
      idempotencyKey: 'key-1',
      type: MutationTypes.contributionCashRecorded,
      payload: const {'member_id': 'm1', 'amount_minor': 50000},
      recordedAt: DateTime.utc(2026, 12, 3, 10, 15),
    );

    test('posts the batch under "mutations" to the group and reads the platform example answer', () async {
      http.replyFixture(200, 'sync.push');

      final response = await transport.push([mutation]);

      final request = http.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/v1/groups/01je6q4m2z8xkx7yv3b9n5t0ra/sync/push');
      expect(request.data, {
        'mutations': [mutation.toWire()],
      });
      expect(response.results.first, isA<Applied>());
      // The platform's example rejects an attendance mark with no meeting.
      expect(response.results.last, isA<Rejected>().having((r) => r.code, 'code', 'invalid_payload'));
    });

    test('a refused batch carries the status and the problem code', () async {
      http.replyProblem(422, {'status': 422, 'code': 'validation_failed', 'title': 'The request has invalid fields.'});

      await expectLater(
        transport.push([mutation]),
        throwsA(
          isA<SyncTransportException>()
              .having((e) => e.statusCode, 'statusCode', 422)
              .having((e) => e.code, 'code', 'validation_failed')
              .having((e) => e.message, 'message', 'The request has invalid fields.'),
        ),
      );
    });

    test('a 401 is an auth error, so the engine stops instead of retrying', () async {
      http.replyProblem(401, fixture('errors.unauthenticated'));

      await expectLater(
        transport.push([mutation]),
        throwsA(isA<SyncTransportException>().having((e) => e.isAuthError, 'isAuthError', isTrue)),
      );
    });
  });

  group('pull', () {
    test('leaves the cursor out on the first pull, and reads the platform example page', () async {
      http.replyFixture(200, 'sync.pull');

      final page = await transport.pull(null);

      final request = http.requests.single;
      expect(request.uri.path, '/api/v1/groups/01je6q4m2z8xkx7yv3b9n5t0ra/sync/pull');
      expect(request.uri.queryParameters, isEmpty);
      expect(page.changes, isNotEmpty);
      expect(page.changes.first.model, 'contribution');
    });

    test('sends the saved cursor', () async {
      http.reply(200, {'changes': <Object?>[], 'tombstones': <Object?>[], 'next_cursor': '58', 'has_more': false});

      final page = await transport.pull('42');

      expect(http.requests.single.uri.queryParameters, {'cursor': '42'});
      expect(page.nextCursor, '58');
      expect(page.hasMore, isFalse);
    });

    test('410 sync_reset_required tells the engine to start again', () async {
      http.replyProblem(410, {'status': 410, 'code': 'sync_reset_required', 'title': 'Pull again from the start.'});

      await expectLater(
        transport.pull('3'),
        throwsA(isA<SyncTransportException>().having((e) => e.isResetRequired, 'isResetRequired', isTrue)),
      );
    });

    test('no connection is a network error with no status', () async {
      final offline = FakeNetworkStatus()..online = false;
      final dio = createApiClient(
        origin: Uri.parse('https://chama.example.com'),
        sessions: InMemorySessionStore(),
        network: offline,
        onUnauthenticated: () {},
        log: false,
        adapter: http,
      );

      await expectLater(
        DioSyncTransport(dio, 'g1').pull(null),
        throwsA(isA<SyncTransportException>().having((e) => e.statusCode, 'statusCode', isNull)),
      );
      expect(http.requests, isEmpty);
    });

    test('a 200 the app cannot read fails the attempt instead of crashing', () async {
      http.reply(200, ['not', 'an', 'object']);

      await expectLater(transport.pull(null), throwsA(isA<SyncTransportException>()));
    });
  });
}
