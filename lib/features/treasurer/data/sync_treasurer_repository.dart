import 'dart:async';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_ledger/core/sync/sync_engines.dart';
import 'package:chama_ledger/features/treasurer/domain/treasurer.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:drift/drift.dart';

/// [TreasurerRepository] for dev and prod: the outbox and the cache in drift, sent and refreshed by each group's
/// [SyncEngine].
final class SyncTreasurerRepository implements TreasurerRepository {
  new(this._db, this._engines);

  final AppDatabase _db;
  final SyncEngines _engines;

  @override
  Future<Result<CashBook>> book(String groupId) async {
    var book = await _cached(groupId);
    if (book.members.isEmpty) {
      final report = await _engines.forGroup(groupId).sync();
      if (!report.ok) {
        return Err(_failure(report));
      }
      book = await _cached(groupId);
    }
    return Ok(book);
  }

  @override
  Stream<List<QueuedCash>> watchQueue(String groupId) =>
      _engines.forGroup(groupId).watchQueue().asyncMap((queue) => _named(groupId, queue));

  @override
  Future<Result<void>> record(
    String groupId, {
    required String memberId,
    required String scheduleId,
    required Money amount,
    required DateTime receivedOn,
  }) async {
    final engine = _engines.forGroup(groupId);
    await engine.enqueue(
      type: MutationTypes.contributionCashRecorded,
      payload: {
        'member_id': memberId,
        'schedule_id': scheduleId,
        'amount_minor': amount.minor,
        'received_on': _date(receivedOn),
      },
    );
    // With a signal it goes now; without, it waits in the queue for the next sync.
    unawaited(engine.sync());
    return const Ok(null);
  }

  @override
  Future<Result<SyncOutcome>> syncNow(String groupId) async {
    final report = await _engines.forGroup(groupId).syncNow();
    if (report.needsSignIn) {
      return const Err(UnauthenticatedFailure());
    }
    return Ok(
      SyncOutcome(sent: report.applied + report.duplicate, rejected: report.rejected, reachedServer: report.ok),
    );
  }

  @override
  Future<void> discard(String groupId, String id) => _engines.forGroup(groupId).discard(id);

  Future<CashBook> _cached(String groupId) async {
    final members =
        await (_db.select(_db.cachedMembers)
              ..where((t) => t.groupId.equals(groupId) & t.status.isIn(const ['active', 'suspended']))
              ..orderBy([(t) => OrderingTerm.asc(t.memberNo)]))
            .get();
    final schedules =
        await (_db.select(_db.cachedSchedules)
              ..where((t) => t.groupId.equals(groupId) & t.active.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    return CashBook(
      members: [for (final m in members) CashMember(id: m.id, memberNo: m.memberNo, name: m.name)],
      schedules: [
        for (final s in schedules) CashSchedule(id: s.id, name: s.name, amount: Money.ofMinor(s.amountMinor)),
      ],
    );
  }

  Future<List<QueuedCash>> _named(String groupId, List<OutboxMutation> queue) async {
    final members = {
      for (final m in await (_db.select(_db.cachedMembers)..where((t) => t.groupId.equals(groupId))).get())
        m.id: '${m.memberNo} ${m.name}',
    };
    final schedules = {
      for (final s in await (_db.select(_db.cachedSchedules)..where((t) => t.groupId.equals(groupId))).get())
        s.id: s.name,
    };
    return [
      for (final m in queue.reversed)
        if (m.type == MutationTypes.contributionCashRecorded)
          QueuedCash(
            id: m.id,
            memberLabel: members[m.payload['member_id']] ?? '${m.payload['member_id']}',
            scheduleName: schedules[m.payload['schedule_id']] ?? '',
            amount: Money.ofMinor(m.payload['amount_minor']! as int),
            receivedOn: DateTime.parse(m.payload['received_on']! as String),
            recordedAt: m.recordedAt,
            status: QueuedCashStatus.values.byName(m.status.name),
            error: m.lastError,
          ),
    ];
  }

  static Failure _failure(SyncReport report) =>
      report.needsSignIn ? const UnauthenticatedFailure() : const NetworkFailure();

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
