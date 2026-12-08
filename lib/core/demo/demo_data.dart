import 'dart:math';

import 'package:chama_ledger/core/loans/loan_schedule.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';

/// The demo's fictional world (SPEC §2, CLAUDE.md rule 8), telling the same story as the platform's demo seeder.
///
/// - Neema Mfano ("mfano" is Kiswahili for "example") is the treasurer of Umoja Women Group and a member of Bidii
///   Welfare, so the group switcher has two groups and both the official's and the member's home screen show.
/// - Like the platform's demo people she has no phone number, and her email is at example.com.
/// - A year of history ends on `today`, so the demo always looks current. Every balance, arrears figure and statement
///   line is computed from the same contributions, so the screens always agree with each other.
/// - In each group she is repaying one loan and owes two fines. Their fakes build them from [myLoanPrincipal] and
///   [myFinesOwed], so home's loan and fines balances match the Loans and Fines screens.
final class DemoData {
  /// Builds the year of history up to [today]. The same day always gives the same data.
  factory seeded({required DateTime today}) {
    final day = DateTime(today.year, today.month, today.day);
    final start = DateTime(day.year, day.month - 11);
    final ids = _Ids();

    final umoja = _GroupBuilder(
      group: Group(
        id: ids.fixed(1),
        name: 'Umoja Women Group',
        type: GroupType.chama,
        locale: 'sw',
        timezone: _timezone,
      ),
      membershipId: ids.fixed(16),
      memberNo: '0002',
      role: MembershipRole.treasurer,
      joinedAt: start,
      activeMembers: 15,
    );
    final savings = umoja.schedule(ids.fixed(18), 'Monthly savings', _shillings(1000), dueDay: 5, account: _savings);
    final merryGoRound = umoja.schedule(
      ids.fixed(19),
      'Merry-go-round',
      _shillings(500),
      dueDay: 5,
      account: _merryGoRound,
      type: EntryType.mgrContribution,
    );

    final bidii = _GroupBuilder(
      group: Group(id: ids.fixed(2), name: 'Bidii Welfare', type: GroupType.welfare, locale: 'en', timezone: _timezone),
      membershipId: ids.fixed(26),
      memberNo: '0011',
      role: MembershipRole.member,
      joinedAt: start,
      activeMembers: 18,
    );
    final welfare = bidii.schedule(
      ids.fixed(28),
      'Welfare contribution',
      _shillings(300),
      dueDay: 10,
      account: _welfare,
    );

    // Reliable at Umoja, paying up to two days early, with one half-paid month four months ago (arrears to show).
    final savingsDue = savings.dueDates(start, day);
    for (final (i, due) in savingsDue.indexed) {
      final paidOn = due.subtract(Duration(days: i % 3));
      final method = i.isEven ? 'mpesa' : 'cash';
      final partial = i == savingsDue.length - 4;
      umoja
        ..pay(ids.next(), savings, paidOn, partial ? _shillings(500) : savings.amount, method)
        ..pay(ids.next(), merryGoRound, paidOn, merryGoRound.amount, 'mpesa');
    }

    // Irregular at Bidii: two missed months.
    final welfareDue = welfare.dueDates(start, day);
    for (final (i, due) in welfareDue.indexed) {
      if (i != welfareDue.length - 2 && i != welfareDue.length - 5) {
        bidii.pay(ids.next(), welfare, due, welfare.amount, 'mpesa');
      }
    }

    return DemoData._(
      today: day,
      start: start,
      user: const User(id: 1, name: 'Neema Mfano', locale: 'en', email: 'neema.mfano@example.com'),
      groups: [umoja, bidii],
    );
  }

  new _({required this.today, required this.start, required this.user, required this._groups});

  /// The one-time code the demo accepts. The demo's sign-in screen says so.
  static const otp = '123456';

  /// The demo person's loan in each group (FakeLoansRepository): KES 20,000 on the Development product, 1% a month on
  /// the reducing balance over 12 months, paid out two months before [today], with the first installment paid.
  static const myLoanPrincipal = Money.ofMinor(2000000);

  /// That loan's schedule, from the app's own loan maths.
  static final LoanSchedule myLoanSchedule = calculateLoanSchedule(
    principal: myLoanPrincipal,
    rateBp: 100,
    termMonths: 12,
    method: InterestMethod.reducing,
  );

  /// What is still owed on it: every installment after the first.
  static Money get myLoanOwed => myLoanSchedule.rows.skip(1).fold(Money.zero, (sum, row) => sum + row.payment);

  /// What the demo person still owes in fines (FakeFinesRepository): KES 100 for late savings this month and KES 150
  /// left on last month's missed meeting.
  static const myFinesOwed = Money.ofMinor(25000);

  static const _timezone = 'Africa/Nairobi';
  static const _Account _savings = (code: '2000', name: 'Member savings');
  static const _Account _merryGoRound = (code: '2100', name: 'Merry-go-round pot');
  static const _Account _welfare = (code: '2200', name: 'Welfare fund');

  /// The last day of the history, with no time of day.
  final DateTime today;

  /// The first day of the history.
  final DateTime start;

  final User user;

  final List<_GroupBuilder> _groups;

  List<Membership> get memberships => [for (final group in _groups) group.membership];

  /// The home screen's numbers for [groupId], or null for a group the demo user isn't in.
  GroupSummary? summary(String groupId) => _group(groupId)?.summary(today);

  /// The demo user's statement in [groupId], or null for another group or member. As on the platform, [to] defaults
  /// to today and [from] to 1 January of [to]'s year.
  Statement? statement({required String groupId, required String memberId, DateTime? from, DateTime? to}) {
    final group = _group(groupId);
    if (group == null || group.membership.id != memberId) {
      return null;
    }

    final end = _date(to ?? today);
    return group.statement(user.name, from: _date(from ?? DateTime(end.year)), to: end);
  }

  _GroupBuilder? _group(String id) => _groups.where((group) => group.group.id == id).firstOrNull;

  static DateTime _date(DateTime value) => DateTime(value.year, value.month, value.day);

  static Money _shillings(int value) => Money.ofMinor(value * 100);
}

typedef _Account = ({String code, String name});

/// IDs shaped like the platform's ULIDs: fixed ones for groups and members, a counter for ledger entries.
final class _Ids {
  var _next = 100;

  String fixed(int n) => '01je6q4m2z${n.toString().padLeft(16, '0')}';

  String next() => fixed(_next++);
}

final class _Schedule {
  new(this.id, this.name, this.amount, this.dueDay, this.account, this.type);

  final String id;
  final String name;
  final Money amount;
  final int dueDay;
  final _Account account;
  final EntryType type;

  /// The first due date on or after [today].
  DateTime nextDue(DateTime today) {
    final thisMonth = DateTime(today.year, today.month, dueDay);
    return thisMonth.isBefore(DateTime(today.year, today.month, today.day))
        ? DateTime(today.year, today.month + 1, dueDay)
        : thisMonth;
  }

  /// Each month's due date from [start]'s month up to [today].
  List<DateTime> dueDates(DateTime start, DateTime today) => [
    for (var month = start; !month.isAfter(today); month = DateTime(month.year, month.month + 1))
      if (DateTime(month.year, month.month, dueDay) case final due when !due.isAfter(today)) due,
  ];
}

typedef _Payment = ({String id, _Schedule schedule, DateTime date, Money amount, String method});

final class _GroupBuilder {
  new({
    required this.group,
    required String membershipId,
    required String memberNo,
    required MembershipRole role,
    required DateTime joinedAt,
    required this.activeMembers,
  }) : membership = Membership(
         id: membershipId,
         memberNo: memberNo,
         role: role,
         status: MembershipStatus.active,
         joinedAt: joinedAt,
         group: group,
       );

  final Group group;
  final Membership membership;
  final int activeMembers;
  final _schedules = <_Schedule>[];
  final _payments = <_Payment>[];

  _Schedule schedule(
    String id,
    String name,
    Money amount, {
    required int dueDay,
    required _Account account,
    EntryType type = EntryType.contribution,
  }) {
    final schedule = _Schedule(id, name, amount, dueDay, account, type);
    _schedules.add(schedule);
    return schedule;
  }

  void pay(String id, _Schedule schedule, DateTime date, Money amount, String method) =>
      _payments.add((id: id, schedule: schedule, date: date, amount: amount, method: method));

  Money _paid(_Schedule schedule) => _sum(_payments.where((p) => p.schedule == schedule).map((p) => p.amount));

  Money _paidInto(String accountCode) =>
      _sum(_payments.where((p) => p.schedule.account.code == accountCode).map((p) => p.amount));

  GroupSummary summary(DateTime today) {
    final contributions = [
      for (final schedule in _schedules)
        if (schedule.amount.times(schedule.dueDates(membership.joinedAt, today).length) case final expected)
          ContributionStanding(
            scheduleId: schedule.id,
            scheduleName: schedule.name,
            expected: expected,
            paid: _paid(schedule),
            arrears: _atLeastZero(expected - _paid(schedule)),
            advance: _atLeastZero(_paid(schedule) - expected),
            nextDueOn: schedule.nextDue(today),
            nextDueAmount: schedule.amount,
          ),
    ];

    return GroupSummary(
      group: group,
      membership: membership,
      balances: MemberBalances(
        savings: _paidInto(DemoData._savings.code),
        loans: DemoData.myLoanOwed,
        fines: DemoData.myFinesOwed,
        merryGoRound: _paidInto(DemoData._merryGoRound.code),
      ),
      contributions: contributions,
      totals: membership.role.isOfficial ? _totals(contributions) : null,
      // A loan and the unmatched M-Pesa receipt wait for a second official.
      approvalsWaiting: membership.role.isOfficial
          ? const ApprovalsWaiting(total: 2, byKind: {ApprovalKind.loanApproval: 1, ApprovalKind.receiptAllocation: 1})
          : null,
    );
  }

  /// The whole group's numbers: the other members paid like the demo user, less three missed savings payments, and
  /// one M-Pesa receipt nobody has matched yet. Cash and M-Pesa together hold the savings and that receipt; the
  /// merry-go-round pot is paid out every month.
  GroupTotals _totals(List<ContributionStanding> contributions) {
    final savings = _schedules.firstWhere((s) => s.account.code == DemoData._savings.code);
    final expectedEach = contributions.firstWhere((c) => c.scheduleId == savings.id).expected;
    final groupSavings =
        _paidInto(DemoData._savings.code) + expectedEach.times(activeMembers - 1) - savings.amount.times(3);
    final unallocated = DemoData._shillings(250);
    final held = groupSavings + unallocated;
    final mpesa = Money.ofMinor(held.minor * 65 ~/ 100 ~/ 100 * 100);

    return GroupTotals(
      activeMembers: activeMembers,
      cashAtHand: held - mpesa,
      mpesa: mpesa,
      savings: groupSavings,
      // Only the demo person's loan is paid out; the others wait for a decision.
      loansOutstanding: DemoData.myLoanOwed,
      welfareFund: Money.zero,
      unallocatedReceipts: unallocated,
    );
  }

  Statement statement(String memberName, {required DateTime from, required DateTime to}) {
    final accounts = <StatementAccount>[];
    for (final account in {for (final schedule in _schedules) schedule.account}) {
      final entries = _payments.where((p) => p.schedule.account == account && !p.date.isAfter(to)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      if (entries.isEmpty) {
        continue;
      }

      final opening = _sum(entries.where((p) => p.date.isBefore(from)).map((p) => p.amount));
      var balance = opening;
      final lines = [
        for (final p in entries.where((p) => !p.date.isBefore(from)))
          StatementLine(
            date: p.date,
            entryId: p.id,
            type: p.schedule.type,
            description: '${p.schedule.name}: member ${membership.memberNo} (${p.method})',
            amount: p.amount,
            balance: balance += p.amount,
          ),
      ];
      accounts.add(
        StatementAccount(code: account.code, name: account.name, opening: opening, closing: balance, lines: lines),
      );
    }

    return Statement(
      memberId: membership.id,
      memberNo: membership.memberNo,
      memberName: memberName,
      from: from,
      to: to,
      accounts: accounts,
    );
  }

  static Money _sum(Iterable<Money> amounts) => amounts.fold(Money.zero, (sum, amount) => sum + amount);

  static Money _atLeastZero(Money amount) => Money.ofMinor(max(0, amount.minor));
}
