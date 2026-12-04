import 'dart:async';

import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/treasurer/domain/treasurer.dart';

/// The demo's treasurer: a fictional member list, and a queue that "syncs" by accepting everything except amounts
/// over KES 100,000, which the platform-like rule rejects so the demo can show a rejection.
final class FakeTreasurerRepository extends FakeRepository implements TreasurerRepository {
  new({super.latency, DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const _limit = Money.ofMinor(10000000);

  final DateTime Function() _now;
  final _queues = <String, List<QueuedCash>>{};
  final _changes = StreamController<String>.broadcast();
  var _next = 0;

  static const _members = [
    CashMember(id: 'demo-m-01', memberNo: '0001', name: 'Neema Mfano'),
    CashMember(id: 'demo-m-02', memberNo: '0002', name: 'Baraka Mfano'),
    CashMember(id: 'demo-m-03', memberNo: '0003', name: 'Amani Mfano'),
    CashMember(id: 'demo-m-04', memberNo: '0004', name: 'Zawadi Mfano'),
    CashMember(id: 'demo-m-05', memberNo: '0005', name: 'Imani Mfano'),
    CashMember(id: 'demo-m-06', memberNo: '0006', name: 'Jabali Mfano'),
  ];

  static const _schedules = [
    CashSchedule(id: 'demo-s-1', name: 'Monthly savings', amount: Money.ofMinor(100000)),
    CashSchedule(id: 'demo-s-2', name: 'Merry-go-round', amount: Money.ofMinor(50000)),
  ];

  @override
  Future<Result<CashBook>> book(String groupId) =>
      respond(() => const Ok(CashBook(members: _members, schedules: _schedules)));

  @override
  Stream<List<QueuedCash>> watchQueue(String groupId) {
    // Subscribes to the changes in onListen, before anything else can run, so no change is missed.
    late final StreamController<List<QueuedCash>> controller;
    StreamSubscription<String>? changes;
    controller = StreamController(
      onListen: () {
        controller.add(_queue(groupId));
        changes = _changes.stream.where((g) => g == groupId).listen((_) => controller.add(_queue(groupId)));
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<Result<void>> record(
    String groupId, {
    required String memberId,
    required String scheduleId,
    required Money amount,
    required DateTime receivedOn,
  }) async {
    final member = _members.firstWhere((m) => m.id == memberId);
    final schedule = _schedules.firstWhere((s) => s.id == scheduleId);
    _queues
        .putIfAbsent(groupId, () => [])
        .add(
          QueuedCash(
            id: 'demo-q-${_next++}',
            memberLabel: '${member.memberNo} ${member.name}',
            scheduleName: schedule.name,
            amount: amount,
            receivedOn: receivedOn,
            recordedAt: _now(),
            status: QueuedCashStatus.pending,
          ),
        );
    _changes.add(groupId);
    return const Ok(null);
  }

  @override
  Future<Result<SyncOutcome>> syncNow(String groupId) => respond(() {
    var sent = 0;
    var rejected = 0;
    final queue = _queues[groupId] ?? [];
    for (final (i, item) in queue.indexed) {
      if (item.status != QueuedCashStatus.pending) {
        continue;
      }
      if (item.amount > _limit) {
        rejected++;
        queue[i] = item.copyWith(
          status: QueuedCashStatus.rejected,
          error: 'A cash payment over KES 100,000 must be recorded on the web.',
        );
      } else {
        sent++;
        queue[i] = item.copyWith(status: QueuedCashStatus.synced);
      }
    }
    _changes.add(groupId);
    return Ok(SyncOutcome(sent: sent, rejected: rejected, reachedServer: true));
  });

  @override
  Future<void> discard(String groupId, String id) async {
    _queues[groupId]?.removeWhere((q) => q.id == id);
    _changes.add(groupId);
  }

  List<QueuedCash> _queue(String groupId) => List.unmodifiable((_queues[groupId] ?? const <QueuedCash>[]).reversed);
}
