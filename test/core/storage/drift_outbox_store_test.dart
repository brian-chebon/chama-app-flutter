import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_ledger/core/storage/drift_outbox_store.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

OutboxMutation _mutation(
  String id, {
  required DateTime recordedAt,
  MutationStatus status = MutationStatus.pending,
  Map<String, Object?> payload = const {'member_id': 'm1', 'amount_minor': 50000},
}) => OutboxMutation(
  id: id,
  idempotencyKey: 'key-$id',
  type: MutationTypes.contributionCashRecorded,
  payload: payload,
  recordedAt: recordedAt,
  status: status,
);

/// Answers every push with `applied` and every pull with an empty last page.
final class _ApplyingTransport implements SyncTransport {
  final List<List<Map<String, Object?>>> pushed = [];

  @override
  Future<PushResponse> push(List<OutboxMutation> batch) async {
    pushed.add([for (final mutation in batch) mutation.toWire()]);
    return PushResponse([for (final mutation in batch) Applied(mutation.id)]);
  }

  @override
  Future<PullResponse> pull(String? cursor) async => const PullResponse(nextCursor: '17');
}

final class _NoReadModels implements ReadModelSink {
  @override
  Future<void> apply(PullResponse page) async {}

  @override
  Future<void> reset() async {}
}

void main() {
  late AppDatabase db;
  late DriftOutboxStore store;
  final t0 = DateTime.utc(2026, 12, 3, 10, 15, 30, 120);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftOutboxStore(db, 'group-a');
  });

  tearDown(() => db.close());

  test('keeps every field of a mutation, the time to the millisecond in UTC', () async {
    final mutation = _mutation(
      '01JE6Q4M2Z0000000000000901',
      recordedAt: t0,
      payload: {
        'member_id': 'm1',
        'amount_minor': 50000,
        'note': null,
        'nested': {
          'list': [1, 'two'],
        },
      },
    ).copyWith(attempts: 2, nextAttemptAt: t0.add(const Duration(minutes: 1)), lastError: 'timeout');

    await store.insert(mutation);
    final found = await store.find(mutation.id);

    expect(found, isNotNull);
    expect(found!.idempotencyKey, mutation.idempotencyKey);
    expect(found.type, mutation.type);
    expect(found.payload, mutation.payload);
    expect(found.recordedAt, t0);
    expect(found.recordedAt.isUtc, isTrue);
    expect(found.status, MutationStatus.pending);
    expect(found.attempts, 2);
    expect(found.nextAttemptAt, t0.add(const Duration(minutes: 1)));
    expect(found.lastError, 'timeout');
    expect(found.rejectionCode, isNull);
  });

  test('update replaces the stored copy, and refuses one that was never queued', () async {
    final mutation = _mutation('01JE6Q4M2Z0000000000000901', recordedAt: t0);
    await store.insert(mutation);

    await store.update(
      mutation.copyWith(status: MutationStatus.rejected, rejectionCode: 'member_inactive', lastError: 'Inactive.'),
    );

    final found = await store.find(mutation.id);
    expect(found!.status, MutationStatus.rejected);
    expect(found.rejectionCode, 'member_inactive');
    expect(() => store.update(_mutation('01JE6Q4M2Z0000000000000999', recordedAt: t0)), throwsStateError);
  });

  test('delete removes it', () async {
    await store.insert(_mutation('01JE6Q4M2Z0000000000000901', recordedAt: t0));

    await store.delete('01JE6Q4M2Z0000000000000901');

    expect(await store.find('01JE6Q4M2Z0000000000000901'), isNull);
  });

  test('withStatus filters, oldest first; the same millisecond falls back to the ULID order', () async {
    await store.insert(_mutation('01JE6Q4M2Z0000000000000903', recordedAt: t0.add(const Duration(seconds: 1))));
    await store.insert(_mutation('01JE6Q4M2Z0000000000000902', recordedAt: t0));
    await store.insert(_mutation('01JE6Q4M2Z0000000000000901', recordedAt: t0));
    await store.insert(_mutation('01JE6Q4M2Z0000000000000904', recordedAt: t0, status: MutationStatus.synced));

    final pending = await store.withStatus({MutationStatus.pending});

    expect(pending.map((m) => m.id), [
      '01JE6Q4M2Z0000000000000901',
      '01JE6Q4M2Z0000000000000902',
      '01JE6Q4M2Z0000000000000903',
    ]);
    expect(await store.withStatus({}), isEmpty);
    expect(await store.withStatus({MutationStatus.synced, MutationStatus.pending}), hasLength(4));
  });

  test('each group sees only its own queue and cursor', () async {
    final other = DriftOutboxStore(db, 'group-b');
    await store.insert(_mutation('01JE6Q4M2Z0000000000000901', recordedAt: t0));
    await store.writeCursor('40');

    expect(await other.find('01JE6Q4M2Z0000000000000901'), isNull);
    expect(await other.withStatus({MutationStatus.pending}), isEmpty);
    expect(await other.readCursor(), isNull);
    expect(() => other.update(_mutation('01JE6Q4M2Z0000000000000901', recordedAt: t0)), throwsStateError);

    await other.delete('01JE6Q4M2Z0000000000000901');
    expect(await store.find('01JE6Q4M2Z0000000000000901'), isNotNull);
  });

  test('the cursor starts empty, can move on, and can be cleared for a reset', () async {
    expect(await store.readCursor(), isNull);

    await store.writeCursor('17');
    await store.writeCursor('42');
    expect(await store.readCursor(), '42');

    await store.writeCursor(null);
    expect(await store.readCursor(), isNull);
  });

  test('watch emits the queue as it changes', () async {
    final seen = <List<String>>[];
    final subscription = store.watch().listen((queue) => seen.add([for (final m in queue) m.id]));

    await pumpEventQueue();
    await store.insert(_mutation('01JE6Q4M2Z0000000000000901', recordedAt: t0));
    await pumpEventQueue();
    await store.delete('01JE6Q4M2Z0000000000000901');
    await pumpEventQueue();
    await subscription.cancel();

    expect(seen, [
      <String>[],
      ['01JE6Q4M2Z0000000000000901'],
      <String>[],
    ]);
  });

  test('chama_sync runs on it: a queued cash payment reaches the platform and is marked synced', () async {
    final transport = _ApplyingTransport();
    final engine = SyncEngine(store: store, transport: transport, sink: _NoReadModels());

    final queued = await engine.enqueue(
      type: MutationTypes.contributionCashRecorded,
      payload: {'member_id': 'm1', 'schedule_id': 's1', 'amount_minor': 50000, 'received_on': '2026-12-03'},
    );
    final report = await engine.sync();

    expect(report.applied, 1);
    expect(transport.pushed.single.single['idempotency_key'], queued.idempotencyKey);
    expect((await store.find(queued.id))!.status, MutationStatus.synced);
    expect(await store.readCursor(), '17');
  });
}
