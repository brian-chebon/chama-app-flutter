import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:json_annotation/json_annotation.dart';

part 'groups_dtos.g.dart';

/// The `data` of `GET groups/{group}`.
@JsonSerializable(createToJson: false)
class GroupSummaryDto {
  const new({
    required this.group,
    required this.myMembership,
    required this.myBalances,
    required this.myContributions,
    this.totals,
    this.approvalsWaiting,
  });

  factory fromJson(Map<String, dynamic> json) => _$GroupSummaryDtoFromJson(json);

  final GroupDto group;
  final MembershipDto myMembership;
  final MemberBalancesDto myBalances;
  final List<ContributionStandingDto> myContributions;
  final GroupTotalsDto? totals;
  final ApprovalsWaitingDto? approvalsWaiting;

  GroupSummary toDomain() => GroupSummary(
    group: group.toDomain(),
    membership: myMembership.toDomain(),
    balances: myBalances.toDomain(),
    contributions: [for (final standing in myContributions) standing.toDomain()],
    totals: totals?.toDomain(),
    approvalsWaiting: approvalsWaiting?.toDomain(),
  );
}

/// `approvals_waiting`, for officials.
@JsonSerializable(createToJson: false)
class ApprovalsWaitingDto {
  const new({required this.total, required this.byAction});

  factory fromJson(Map<String, dynamic> json) => _$ApprovalsWaitingDtoFromJson(json);

  final int total;

  @JsonKey(fromJson: _counts)
  final Map<String, int> byAction;

  /// An object of counts; an empty one may arrive as `[]`, as PHP writes an empty array.
  static Map<String, int> _counts(Object? json) => switch (json) {
    final Map<String, dynamic> counts => counts.map((action, count) => MapEntry(action, count as int)),
    [] => const {},
    _ => throw FormatException('Not a map of counts', json),
  };

  ApprovalsWaiting toDomain() {
    final byKind = <ApprovalKind, int>{};
    for (final MapEntry(:key, :value) in byAction.entries) {
      final kind = ApprovalKind.fromJson(key);
      byKind[kind] = (byKind[kind] ?? 0) + value;
    }
    return ApprovalsWaiting(total: total, byKind: byKind);
  }
}

/// A contribution's `next_due`.
@JsonSerializable(createToJson: false)
class NextDueDto {
  const new({required this.on, required this.amount});

  factory fromJson(Map<String, dynamic> json) => _$NextDueDtoFromJson(json);

  final DateTime on;
  final Money amount;
}

@JsonSerializable(createToJson: false)
class GroupDto {
  const new({required this.id, required this.name, required this.type, required this.locale, required this.timezone});

  factory fromJson(Map<String, dynamic> json) => _$GroupDtoFromJson(json);

  final String id;
  final String name;
  final String type;
  final String locale;
  final String timezone;

  Group toDomain() => Group(
    id: id,
    name: name,
    // A type added on the platform later reads as a chama, the most general kind.
    type: GroupType.values.asNameMap()[type] ?? GroupType.chama,
    locale: locale,
    timezone: timezone,
  );
}

/// One entry of `GET groups`, and `my_membership` in `GET groups/{group}`.
@JsonSerializable(createToJson: false)
class MembershipDto {
  const new({
    required this.id,
    required this.memberNo,
    required this.role,
    required this.status,
    required this.joinedAt,
    required this.group,
  });

  factory fromJson(Map<String, dynamic> json) => _$MembershipDtoFromJson(json);

  final String id;
  final String memberNo;
  final String role;
  final String status;
  final DateTime joinedAt;
  final GroupDto group;

  Membership toDomain() => Membership(
    id: id,
    memberNo: memberNo,
    // An unknown role gets the least the app shows: an ordinary member's view. The server still decides what's allowed.
    role: MembershipRole.values.asNameMap()[role] ?? MembershipRole.member,
    status: MembershipStatus.values.asNameMap()[status] ?? MembershipStatus.suspended,
    joinedAt: joinedAt,
    group: group.toDomain(),
  );
}

@JsonSerializable(createToJson: false)
class MemberBalancesDto {
  const new({required this.savings, required this.loans, required this.fines, required this.merryGoRound});

  factory fromJson(Map<String, dynamic> json) => _$MemberBalancesDtoFromJson(json);

  final Money savings;
  final Money loans;
  final Money fines;
  final Money merryGoRound;

  MemberBalances toDomain() => MemberBalances(savings: savings, loans: loans, fines: fines, merryGoRound: merryGoRound);
}

@JsonSerializable(createToJson: false)
class ContributionStandingDto {
  const new({
    required this.schedule,
    required this.expected,
    required this.paid,
    required this.arrears,
    required this.advance,
    this.nextDue,
  });

  factory fromJson(Map<String, dynamic> json) => _$ContributionStandingDtoFromJson(json);

  final ScheduleRefDto schedule;
  final Money expected;
  final Money paid;
  final Money arrears;
  final Money advance;
  final NextDueDto? nextDue;

  ContributionStanding toDomain() => ContributionStanding(
    scheduleId: schedule.id,
    scheduleName: schedule.name,
    expected: expected,
    paid: paid,
    arrears: arrears,
    advance: advance,
    nextDueOn: nextDue?.on,
    nextDueAmount: nextDue?.amount,
  );
}

@JsonSerializable(createToJson: false)
class ScheduleRefDto {
  const new({required this.id, required this.name});

  factory fromJson(Map<String, dynamic> json) => _$ScheduleRefDtoFromJson(json);

  final String id;
  final String name;
}

@JsonSerializable(createToJson: false)
class GroupTotalsDto {
  const new({
    required this.activeMembers,
    required this.cashAtHand,
    required this.mpesa,
    required this.savings,
    required this.loansOutstanding,
    required this.welfareFund,
    required this.unallocatedReceipts,
  });

  factory fromJson(Map<String, dynamic> json) => _$GroupTotalsDtoFromJson(json);

  final int activeMembers;
  final Money cashAtHand;
  final Money mpesa;
  final Money savings;
  final Money loansOutstanding;
  final Money welfareFund;
  final Money unallocatedReceipts;

  GroupTotals toDomain() => GroupTotals(
    activeMembers: activeMembers,
    cashAtHand: cashAtHand,
    mpesa: mpesa,
    savings: savings,
    loansOutstanding: loansOutstanding,
    welfareFund: welfareFund,
    unallocatedReceipts: unallocatedReceipts,
  );
}
