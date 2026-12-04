import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'merry_go_round.freezed.dart';

enum SlotStatus {
  pending,
  paidOut,
  skipped;

  static SlotStatus fromJson(String value) => switch (value) {
    'paid_out' => paidOut,
    'skipped' => skipped,
    _ => pending,
  };
}

/// One member's turn (platform SPEC §8).
@freezed
abstract class MgrSlot with _$MgrSlot {
  const factory({
    required String id,
    required int position,
    required String memberId,
    required String memberNo,
    required String memberName,
    required DateTime payoutOn,
    required Money amount,
    required SlotStatus status,
    required bool swapped,
    DateTime? paidOutOn,
  }) = _MgrSlot;
}

/// A running cycle: its order, payout days and who has been paid.
@freezed
abstract class MgrCycle with _$MgrCycle {
  const factory({
    required String id,
    required String name,
    required String scheduleName,
    required Money contribution,
    required List<MgrSlot> slots,
  }) = _MgrCycle;
}

/// The merry-go-round (app SPEC §3, item 6), read only: officials run it on the web.
abstract interface class MerryGoRoundRepository {
  Future<Result<List<MgrCycle>>> cycles(String groupId);
}
