import 'package:chama_ledger/core/loans/loan_schedule.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'loans.freezed.dart';

/// Where a loan is in its life (platform SPEC §7).
enum LoanStatus {
  draft,
  submitted,
  approved,
  rejected,
  cancelled,
  active,
  repaid,
  defaulted,
  writtenOff;

  /// The platform's spelling: `written_off`.
  static LoanStatus fromJson(String value) =>
      value == 'written_off' ? LoanStatus.writtenOff : LoanStatus.values.byName(value);

  String toJson() => this == LoanStatus.writtenOff ? 'written_off' : name;

  bool get isCancellable => this == draft || this == submitted || this == approved;

  /// Paid out and not yet closed: the borrower can still repay (platform SPEC §10, a prompt for a loan).
  bool get isRepayable => this == active || this == defaulted;
}

enum GuaranteeStatus { pending, accepted, declined }

/// A kind of loan the group offers. Rates are per month in basis points: 100 = 1%.
@freezed
abstract class LoanProduct with _$LoanProduct {
  const factory({
    required String id,
    required String name,
    required InterestMethod interestMethod,
    required int rateBp,
    required int termMonths,
    required int savingsMultipleBp,
    required int penaltyBp,
    required int graceDays,
    required int guarantorsRequired,
    required int minMembershipMonths,
    Money? feeAmount,
    int? feeRateBp,
  }) = _LoanProduct;
}

/// A loan before applying: the schedule, the fee and the limit, with what stands in the way (platform SPEC §7).
@freezed
abstract class LoanQuote with _$LoanQuote {
  const factory({
    required Money principal,
    required Money fee,
    required Money net,
    required Money freeSavings,
    required Money owedOnOtherLoans,
    required Money limit,
    required bool eligible,
    required List<String> problems,
    required LoanSchedule schedule,
  }) = _LoanQuote;
}

/// Someone in the group, for picking guarantors.
@freezed
abstract class GroupMember with _$GroupMember {
  const factory({required String id, required String memberNo, required String name}) = _GroupMember;
}

@freezed
abstract class LoanGuarantor with _$LoanGuarantor {
  const factory({
    required String memberId,
    required String memberNo,
    required String name,
    required Money amount,
    required GuaranteeStatus status,
  }) = _LoanGuarantor;
}

@freezed
abstract class LoanInstallment with _$LoanInstallment {
  const factory({
    required int number,
    required DateTime dueOn,
    required Money principal,
    required Money interest,
    required Money penalty,
    required Money owed,
    DateTime? paidOn,
  }) = _LoanInstallment;
}

@freezed
abstract class LoanRepayment with _$LoanRepayment {
  const factory({
    required String id,
    required Money amount,
    required Money penalty,
    required Money interest,
    required Money principal,
    required DateTime receivedOn,
  }) = _LoanRepayment;
}

/// The two-official decision on a loan (platform ADR 0009).
@freezed
abstract class LoanApproval with _$LoanApproval {
  const factory({
    required String status,
    required String makerId,
    required String makerName,
    required String reason,
    String? checkerName,
    String? decisionNote,
  }) = _LoanApproval;
}

@freezed
abstract class Loan with _$Loan {
  const factory({
    required String id,
    required LoanStatus status,
    required String productName,
    required String memberId,
    required String memberNo,
    required String memberName,
    required Money principal,
    required Money fee,
    required Money net,
    required InterestMethod interestMethod,
    required int rateBp,
    required int termMonths,
    required int penaltyBp,
    required int graceDays,
    required List<LoanGuarantor> guarantors,
    String? purpose,
    Money? outstanding,
    @Default(<LoanInstallment>[]) List<LoanInstallment> installments,
    @Default(<LoanRepayment>[]) List<LoanRepayment> repayments,
    LoanApproval? approval,
    DateTime? disbursedOn,
  }) = _Loan;
}

extension LoanPledges on Loan {
  /// [memberId]'s unanswered pledge on this draft, if there is one.
  LoanGuarantor? pendingPledgeOf(String memberId) => status == LoanStatus.draft
      ? guarantors.where((g) => g.memberId == memberId && g.status == GuaranteeStatus.pending).firstOrNull
      : null;
}

/// A guarantor named on an application, with their pledge.
typedef Pledge = ({String memberId, Money amount});

/// Loans (app SPEC §3, item 5; platform SPEC §7). Deciding is online only.
abstract interface class LoansRepository {
  Future<Result<List<LoanProduct>>> products(String groupId);

  Future<Result<LoanQuote>> quote(String groupId, {required String productId, required Money principal});

  /// The loans this person may see: theirs, those they were asked to guarantee and, for officials, every loan.
  Future<Result<List<Loan>>> loans(String groupId);

  Future<Result<Loan>> loan(String groupId, String loanId);

  Future<Result<List<GroupMember>>> members(String groupId);

  Future<Result<Loan>> apply(
    String groupId, {
    required String productId,
    required Money principal,
    required List<Pledge> guarantors,
    String? purpose,
  });

  Future<Result<Loan>> guarantee(String groupId, String loanId, {required bool accept});

  Future<Result<Loan>> submit(String groupId, String loanId);

  Future<Result<Loan>> cancel(String groupId, String loanId);

  Future<Result<Loan>> recommend(String groupId, String loanId, {required String reason});

  Future<Result<Loan>> decide(String groupId, String loanId, {required bool approve, String? note});
}
