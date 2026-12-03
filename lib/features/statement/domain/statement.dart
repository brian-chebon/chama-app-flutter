import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'statement.freezed.dart';

/// What a ledger line records, as the platform names it. [other] stands for a type this version doesn't know yet.
enum EntryType {
  contribution,
  fineCharged,
  finePaid,
  loanDisbursed,
  processingFee,
  loanRepayment,
  mgrContribution,
  mgrPayout,
  unmatchedReceipt,
  receiptAllocated,
  mpesaCharges,
  openingBalance,
  expense,
  reversal,
  other,
}

/// A member's statement for a date range (SPEC §3.4, platform `GET groups/{group}/members/{member}/statement`).
@freezed
abstract class Statement with _$Statement {
  const factory({
    required String memberId,
    required String memberNo,
    required String memberName,
    required DateTime from,
    required DateTime to,
    required List<StatementAccount> accounts,
  }) = _Statement;
}

/// One ledger account on a statement, such as "Member savings", with its balance before and after the range.
@freezed
abstract class StatementAccount with _$StatementAccount {
  const factory({
    required String code,
    required String name,
    required Money opening,
    required Money closing,
    required List<StatementLine> lines,
  }) = _StatementAccount;
}

@freezed
abstract class StatementLine with _$StatementLine {
  const factory({
    required DateTime date,
    required String entryId,
    required EntryType type,
    required String description,
    required Money amount,

    /// The account's balance after this line.
    required Money balance,
  }) = _StatementLine;
}

abstract interface class StatementRepository {
  /// [memberId]'s statement in [groupId], from [from] to [to] inclusive (the platform's defaults when null).
  Future<Result<Statement>> memberStatement({
    required String groupId,
    required String memberId,
    DateTime? from,
    DateTime? to,
  });
}
