import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'treasurer.freezed.dart';

/// A member the treasurer can record cash for.
@freezed
abstract class CashMember with _$CashMember {
  const factory({required String id, required String memberNo, required String name}) = _CashMember;
}

/// A contribution schedule cash can be recorded against, with its amount a period.
@freezed
abstract class CashSchedule with _$CashSchedule {
  const factory({required String id, required String name, required Money amount}) = _CashSchedule;
}

/// What the treasurer works from: the group's members and active schedules, as last synced.
@freezed
abstract class CashBook with _$CashBook {
  const factory({required List<CashMember> members, required List<CashSchedule> schedules}) = _CashBook;
}

enum QueuedCashStatus { pending, sending, synced, rejected }

/// One cash payment in the phone's queue (app SPEC §3, item 8), with the names to show for it.
@freezed
abstract class QueuedCash with _$QueuedCash {
  const factory({
    required String id,
    required String memberLabel,
    required String scheduleName,
    required Money amount,
    required DateTime receivedOn,
    required DateTime recordedAt,
    required QueuedCashStatus status,

    /// The platform's reason, for a rejected payment.
    String? error,
  }) = _QueuedCash;
}

/// What a manual sync did.
@freezed
abstract class SyncOutcome with _$SyncOutcome {
  const factory({required int sent, required int rejected, required bool reachedServer}) = _SyncOutcome;
}

/// Offline cash recording for the treasurer (app SPEC §3, item 8; platform SPEC §14). Payments are queued on the
/// phone first and sent when there is a connection, so recording never waits for the network.
abstract interface class TreasurerRepository {
  /// The members and schedules of [groupId] from the phone's cache, after a first sync if the cache is empty.
  Future<Result<CashBook>> book(String groupId);

  /// The queue, newest first, as it changes.
  Stream<List<QueuedCash>> watchQueue(String groupId);

  /// Queues a cash payment and tries to send it straight away.
  Future<Result<void>> record(
    String groupId, {
    required String memberId,
    required String scheduleId,
    required Money amount,
    required DateTime receivedOn,
  });

  /// Sends what is waiting and pulls the latest members and schedules.
  Future<Result<SyncOutcome>> syncNow(String groupId);

  /// Drops a rejected payment from the queue.
  Future<void> discard(String groupId, String id);
}
