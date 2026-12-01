import 'package:chama_sync/chama_sync.dart';
import 'package:test/test.dart';

void main() {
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
