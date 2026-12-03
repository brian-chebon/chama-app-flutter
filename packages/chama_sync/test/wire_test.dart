import 'dart:convert';
import 'dart:io';

import 'package:chama_sync/chama_sync.dart';
import 'package:test/test.dart';

/// The platform's documented examples, copied from chama-platform-laravel `docs/api/responses/` at commit c5ceb3b on
/// main. When the platform changes them, copy them again and note the new commit here.
Map<String, Object?> _example(String name) =>
    jsonDecode(File('test/fixtures/api/$name').readAsStringSync()) as Map<String, Object?>;

void main() {
  group('platform examples', () {
    test('reads the push example', () {
      final results = PushResponse.fromJson(_example('sync.push.json')).results;

      expect(results[0], isA<Applied>().having((r) => r.id, 'id', '01JE6Q4M2Z0000000000000901'));
      expect(
        results[1],
        isA<Rejected>()
            .having((r) => r.id, 'id', '01JE6Q4M2Z0000000000000902')
            .having((r) => r.code, 'code', 'unsupported_type')
            .having((r) => r.isAppBug, 'isAppBug', isFalse),
      );
    });

    test('reads the pull example', () {
      final page = PullResponse.fromJson(_example('sync.pull.json'));
      final change = page.changes.single;

      expect(change.model, 'contribution');
      expect(change.id, '01je6q4m2z0000000000000041');
      expect((change.data['amount']! as Map<String, Object?>)['minor'], 50000);
      expect(page.tombstones, isEmpty);
      expect(page.nextCursor, '14');
      expect(page.hasMore, isFalse);
    });
  });

  test('flags the rejection codes that mean an app bug', () {
    Rejected withCode(String code) => Rejected('A', code: code, message: '');

    expect(withCode('idempotency_conflict').isAppBug, isTrue);
    expect(withCode('unknown_type').isAppBug, isTrue);
    expect(withCode('domain_rule').isAppBug, isFalse);
    expect(withCode('forbidden').isAppBug, isFalse);
  });

  test('sends mutations in the platform format', () {
    final m = OutboxMutation(
      id: '01JE8Z7Q2M3V4W5X6Y7Z8A9B0C',
      idempotencyKey: '01JE8Z7Q2M3V4W5X6Y7Z8A9B0C',
      type: MutationTypes.contributionCashRecorded,
      payload: const {'member_id': 'M1', 'amount_minor': 50000},
      recordedAt: DateTime.utc(2026, 12, 1, 9, 30),
    );

    expect(m.toWire(), {
      'id': '01JE8Z7Q2M3V4W5X6Y7Z8A9B0C',
      'idempotency_key': '01JE8Z7Q2M3V4W5X6Y7Z8A9B0C',
      'type': 'contribution.cash_recorded',
      'payload': {'member_id': 'M1', 'amount_minor': 50000},
      'recorded_at': '2026-12-01T09:30:00.000Z',
    });
  });

  test('reads push results', () {
    final response = PushResponse.fromJson({
      'results': [
        {'id': 'A', 'status': 'applied'},
        {'id': 'B', 'status': 'duplicate'},
        {'id': 'C', 'status': 'rejected', 'code': 'member_inactive', 'message': 'Not active'},
      ],
    });

    expect(response.results[0], isA<Applied>());
    expect(response.results[1], isA<Duplicate>());
    expect(
      response.results[2],
      isA<Rejected>()
          .having((r) => r.code, 'code', 'member_inactive')
          .having((r) => r.message, 'message', 'Not active'),
    );
  });

  test('refuses unknown push statuses', () {
    expect(
      () => PushResponse.fromJson({
        'results': [
          {'id': 'A', 'status': 'maybe'},
        ],
      }),
      throwsFormatException,
    );
  });

  test('reads pull pages', () {
    final page = PullResponse.fromJson({
      'changes': [
        {
          'model': 'contribution',
          'id': 'C1',
          'data': {'amount_minor': 100},
        },
      ],
      'tombstones': [
        {'model': 'contribution', 'id': 'C0', 'deleted_at': '2026-11-30T10:00:00Z'},
      ],
      'next_cursor': 'abc',
      'has_more': true,
    });

    expect(page.changes.single.data, {'amount_minor': 100});
    expect(page.tombstones.single.deletedAt, DateTime.utc(2026, 11, 30, 10));
    expect(page.nextCursor, 'abc');
    expect(page.hasMore, isTrue);
  });

  test('treats missing pull lists as empty', () {
    final page = PullResponse.fromJson({'next_cursor': null});

    expect(page.changes, isEmpty);
    expect(page.tombstones, isEmpty);
    expect(page.hasMore, isFalse);
  });
}
