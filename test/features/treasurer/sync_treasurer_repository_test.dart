import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_ledger/core/storage/drift_outbox_store.dart';
import 'package:chama_ledger/core/storage/drift_read_model_sink.dart';
import 'package:chama_ledger/core/sync/sync_engines.dart';
import 'package:chama_ledger/features/treasurer/data/sync_treasurer_repository.dart';
import 'package:chama_ledger/features/treasurer/domain/treasurer.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sync_transport.dart';

void main() {
  late AppDatabase db;
  late FakeSyncTransport platform;
  late SyncTreasurerRepository repository;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    platform = FakeSyncTransport()
      ..pullPage = const PullResponse(
        changes: [
          ReadModelChange(
            model: 'member',
            id: 'm2',
            data: {'id': 'm2', 'member_no': '0002', 'name': 'Baraka Mfano', 'role': 'member', 'status': 'active'},
          ),
          ReadModelChange(
            model: 'member',
            id: 'm9',
            data: {'id': 'm9', 'member_no': '0009', 'name': 'Gone Member', 'role': 'member', 'status': 'exited'},
          ),
          ReadModelChange(
            model: 'contribution_schedule',
            id: 's1',
            data: {
              'id': 's1',
              'name': 'Monthly savings',
              'amount': {'minor': 100000},
              'active': true,
            },
          ),
        ],
        nextCursor: '3',
      );
    repository = SyncTreasurerRepository(
      db,
      SyncEngines(
        (groupId) => SyncEngine(
          store: DriftOutboxStore(db, groupId),
          transport: platform,
          sink: DriftReadModelSink(db, groupId),
        ),
      ),
    );
  });

  tearDown(() => db.close());

  Future<CashBook> book() async => switch (await repository.book('g1')) {
    Ok(:final value) => value,
    Err(:final failure) => throw StateError('$failure'),
  };

  test('fills an empty cache with a first sync, leaving out members who have left', () async {
    final cash = await book();

    expect(cash.members.map((m) => m.name), ['Baraka Mfano']);
    expect(cash.schedules.single.amount, const Money.ofMinor(100000));
  });

  test('records with no signal, then sends it all when the treasurer syncs', () async {
    await book();
    platform.online = false;

    await repository.record(
      'g1',
      memberId: 'm2',
      scheduleId: 's1',
      amount: const Money.ofMinor(150000),
      receivedOn: DateTime(2026, 12, 4),
    );
    await pumpEventQueue();

    var queue = await repository.watchQueue('g1').first;
    expect(queue.single.status, QueuedCashStatus.pending);
    expect(queue.single.memberLabel, '0002 Baraka Mfano');
    expect(queue.single.scheduleName, 'Monthly savings');

    final offline = await repository.syncNow('g1');
    expect(offline, isA<Ok<SyncOutcome>>().having((o) => o.value.reachedServer, 'reachedServer', isFalse));

    platform.online = true;
    final online = await repository.syncNow('g1');
    expect(online, isA<Ok<SyncOutcome>>().having((o) => o.value.sent, 'sent', 1));

    queue = await repository.watchQueue('g1').first;
    expect(queue.single.status, QueuedCashStatus.synced);
    expect(platform.pushed.single.payload, {
      'member_id': 'm2',
      'schedule_id': 's1',
      'amount_minor': 150000,
      'received_on': '2026-12-04',
    });
  });

  test("shows a rejection with the platform's reason, until the treasurer removes it", () async {
    await book();
    platform.reject = (_) => true;

    await repository.record(
      'g1',
      memberId: 'm2',
      scheduleId: 's1',
      amount: const Money.ofMinor(50000),
      receivedOn: DateTime(2026, 12, 4),
    );
    await repository.syncNow('g1');

    final rejected = (await repository.watchQueue('g1').first).single;
    expect(rejected.status, QueuedCashStatus.rejected);
    expect(rejected.error, 'That member has left the group.');

    await repository.discard('g1', rejected.id);
    expect(await repository.watchQueue('g1').first, isEmpty);
  });
}
