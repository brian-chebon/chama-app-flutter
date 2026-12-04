import 'package:bloc_test/bloc_test.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/treasurer/data/fake_treasurer_repository.dart';
import 'package:chama_ledger/features/treasurer/domain/treasurer.dart';
import 'package:chama_ledger/features/treasurer/presentation/treasurer_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeTreasurerRepository repository;

  setUp(() => repository = FakeTreasurerRepository(latency: Duration.zero, now: () => DateTime(2026, 12, 4, 18)));

  blocTest<TreasurerCubit, TreasurerState>(
    'loads the book with the first schedule selected',
    build: () => TreasurerCubit(repository, 'g1'),
    act: (cubit) => cubit.load(),
    expect: () => [
      const TreasurerState.loading(),
      isA<TreasurerReady>()
          .having((s) => s.scheduleId, 'scheduleId', 'demo-s-1')
          .having((s) => s.queue, 'queue', isEmpty),
    ],
  );

  test('queues a payment, syncs it, and reports what went through', () async {
    final cubit = TreasurerCubit(repository, 'g1');
    addTearDown(cubit.close);
    await cubit.load();
    cubit.selectSchedule('demo-s-2');

    expect(
      await cubit.record(memberId: 'demo-m-02', amount: const Money.ofMinor(50000), receivedOn: DateTime(2026, 12, 4)),
      isTrue,
    );
    expect(
      await cubit.record(
        memberId: 'demo-m-03',
        amount: const Money.ofMinor(20000000),
        receivedOn: DateTime(2026, 12, 4),
      ),
      isTrue,
    );
    expect(await cubit.record(memberId: 'demo-m-03', amount: Money.zero, receivedOn: DateTime(2026, 12, 4)), isFalse);
    await pumpEventQueue();

    var ready = cubit.state as TreasurerReady;
    expect(ready.queue.map((q) => q.status), [QueuedCashStatus.pending, QueuedCashStatus.pending]);
    expect(ready.queue.last.scheduleName, 'Merry-go-round');

    await cubit.syncNow();
    await pumpEventQueue();

    ready = cubit.state as TreasurerReady;
    expect(ready.lastSync, const SyncOutcome(sent: 1, rejected: 1, reachedServer: true));
    expect(ready.syncing, isFalse);
    expect(ready.queue.first.status, QueuedCashStatus.rejected);
    expect(ready.queue.first.error, contains('KES 100,000'));

    await cubit.discard(ready.queue.first.id);
    await pumpEventQueue();
    expect((cubit.state as TreasurerReady).queue, hasLength(1));
  });
}
