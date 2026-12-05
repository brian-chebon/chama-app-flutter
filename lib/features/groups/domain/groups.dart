import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'groups.freezed.dart';

enum GroupType { chama, welfare, sacco }

enum MembershipRole {
  member,
  treasurer,
  secretary,
  chairperson;

  /// Officials see group totals and the approvals inbox (SPEC §3.2).
  bool get isOfficial => this != member;
}

enum MembershipStatus { invited, active, suspended, exited }

@freezed
abstract class Group with _$Group {
  const factory({
    required String id,
    required String name,
    required GroupType type,
    required String locale,
    required String timezone,
  }) = _Group;
}

/// The signed-in person's place in one group.
@freezed
abstract class Membership with _$Membership {
  const factory({
    required String id,
    required String memberNo,
    required MembershipRole role,
    required MembershipStatus status,
    required DateTime joinedAt,
    required Group group,
  }) = _Membership;
}

/// What the home screen shows for one group (platform `GET groups/{group}`).
@freezed
abstract class GroupSummary with _$GroupSummary {
  const factory({
    required Group group,
    required Membership membership,
    required MemberBalances balances,
    required List<ContributionStanding> contributions,

    /// Only for officials.
    GroupTotals? totals,

    /// Only for officials: requests another official made, waiting for a second.
    ApprovalsWaiting? approvalsWaiting,
  }) = _GroupSummary;
}

/// What kinds of request wait for an official as second official (platform SPEC §1).
enum ApprovalKind {
  loanApproval,
  receiptAllocation,
  issueResolution,
  mgrPayout,
  fineWaiver,
  other;

  static ApprovalKind fromJson(String value) => switch (value) {
    'loan_approval' => loanApproval,
    'receipt_allocation' => receiptAllocation,
    'issue_resolution' => issueResolution,
    'mgr_payout' => mgrPayout,
    'fine_waiver' => fineWaiver,
    _ => other,
  };
}

/// The approvals badge on an official's home (app SPEC §3.2): how many requests wait, by kind.
@freezed
abstract class ApprovalsWaiting with _$ApprovalsWaiting {
  const factory({required int total, required Map<ApprovalKind, int> byKind}) = _ApprovalsWaiting;
}

@freezed
abstract class MemberBalances with _$MemberBalances {
  const factory({required Money savings, required Money loans, required Money fines, required Money merryGoRound}) =
      _MemberBalances;
}

/// Where the member stands on one contribution schedule, up to today.
@freezed
abstract class ContributionStanding with _$ContributionStanding {
  const factory({
    required String scheduleId,
    required String scheduleName,
    required Money expected,
    required Money paid,
    required Money arrears,
    required Money advance,

    /// The next due date on or after today and this member's amount; null for per-meeting or ended schedules.
    DateTime? nextDueOn,
    Money? nextDueAmount,
  }) = _ContributionStanding;
}

/// The whole group's numbers, for officials.
@freezed
abstract class GroupTotals with _$GroupTotals {
  const factory({
    required int activeMembers,
    required Money cashAtHand,
    required Money mpesa,
    required Money savings,
    required Money loansOutstanding,
    required Money welfareFund,
    required Money unallocatedReceipts,
  }) = _GroupTotals;
}

abstract interface class GroupsRepository {
  /// The groups the signed-in person belongs to, for the group switcher (platform `GET groups`).
  Future<Result<List<Membership>>> memberships();

  /// The home screen's numbers for one group (platform `GET groups/{group}`).
  Future<Result<GroupSummary>> summary(String groupId);
}
