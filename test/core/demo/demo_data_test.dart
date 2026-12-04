import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_test/flutter_test.dart';

Money shillings(int value) => Money.ofMinor(value * 100);

void main() {
  final today = DateTime(2026, 12, 3);
  final demo = DemoData.seeded(today: today);
  final umoja = demo.memberships.firstWhere((m) => m.group.name == 'Umoja Women Group');
  final bidii = demo.memberships.firstWhere((m) => m.group.name == 'Bidii Welfare');

  test('the same day always gives the same data', () {
    final again = DemoData.seeded(today: today.add(const Duration(hours: 15)));

    expect(again.memberships, demo.memberships);
    expect(again.summary(umoja.group.id), demo.summary(umoja.group.id));
    expect(
      again.statement(groupId: umoja.group.id, memberId: umoja.id),
      demo.statement(groupId: umoja.group.id, memberId: umoja.id),
    );
  });

  test('is fictional: an example.com email and no phone number (CLAUDE.md rule 8)', () {
    expect(demo.user.phone, isNull);
    expect(demo.user.email, endsWith('@example.com'));
  });

  test('has a year of history ending today', () {
    expect(demo.today, today);
    expect(demo.start, DateTime(2026));
  });

  test('puts the demo user in two groups: an official in one, a member in the other', () {
    expect(demo.memberships, hasLength(2));
    expect(umoja.role, MembershipRole.treasurer);
    expect(bidii.role, MembershipRole.member);
    expect(demo.summary(umoja.group.id)!.totals, isNotNull);
    expect(demo.summary(bidii.group.id)!.totals, isNull);
  });

  group('Umoja (savings and merry-go-round, due on the 5th)', () {
    final summary = demo.summary(umoja.group.id)!;
    ContributionStanding standing(String name) => summary.contributions.firstWhere((c) => c.scheduleName == name);

    test('expects January to November, and is KES 500 short from the half-paid month', () {
      final savings = standing('Monthly savings');

      expect(savings.expected, shillings(11 * 1000));
      expect(savings.paid, shillings(10 * 1000 + 500));
      expect(savings.arrears, shillings(500));
      expect(savings.advance, Money.zero);
      expect(standing('Merry-go-round').arrears, Money.zero);
    });

    test("the group's cash and M-Pesa hold its savings and the unmatched receipt", () {
      final totals = summary.totals!;

      expect(totals.cashAtHand + totals.mpesa, totals.savings + totals.unallocatedReceipts);
      expect(totals.cashAtHand.isNegative || totals.mpesa.isNegative, isFalse);
      expect(totals.savings > summary.balances.savings, isTrue);
    });
  });

  test('Bidii is KES 600 short after two missed welfare months', () {
    final welfare = demo.summary(bidii.group.id)!.contributions.single;

    expect(welfare.expected, shillings(11 * 300));
    expect(welfare.arrears, shillings(600));
  });

  group('statements', () {
    final statement = demo.statement(groupId: umoja.group.id, memberId: umoja.id)!;
    StatementAccount account(Statement statement, String code) => statement.accounts.firstWhere((a) => a.code == code);

    test('close at the balances the home screen shows', () {
      final balances = demo.summary(umoja.group.id)!.balances;

      expect(account(statement, '2000').closing, balances.savings);
      expect(account(statement, '2100').closing, balances.merryGoRound);
    });

    test("each line's balance runs from the opening to the closing balance", () {
      for (final account in statement.accounts) {
        var balance = account.opening;
        for (final line in account.lines) {
          balance += line.amount;
          expect(line.balance, balance);
        }
        expect(balance, account.closing);
      }
    });

    test('a date range carries the earlier lines in its opening balance', () {
      final june = demo.statement(
        groupId: umoja.group.id,
        memberId: umoja.id,
        from: DateTime(2026, 6),
        to: DateTime(2026, 6, 30),
      )!;
      final savings = account(june, '2000');

      expect(savings.lines.map((l) => l.date), everyElement(predicate<DateTime>((d) => d.month == 6)));
      expect(savings.lines, hasLength(1));
      expect(savings.opening, shillings(5 * 1000));
      expect(savings.closing, shillings(6 * 1000));
    });

    test("default to the platform's period: 1 January of the end date's year, to today", () {
      final march = DemoData.seeded(today: DateTime(2027, 3, 10));
      final [umoja, _] = march.memberships;

      final yearSoFar = march.statement(groupId: umoja.group.id, memberId: umoja.id)!;
      expect((yearSoFar.from, yearSoFar.to), (DateTime(2027), DateTime(2027, 3, 10)));
      expect(account(yearSoFar, '2000').opening.isPositive, isTrue, reason: '2026 is carried in the opening balance');

      final lastYear = march.statement(groupId: umoja.group.id, memberId: umoja.id, to: DateTime(2026, 6, 30))!;
      expect((lastYear.from, lastYear.to), (DateTime(2026), DateTime(2026, 6, 30)));
    });

    test('use the platform entry types and descriptions', () {
      final lines = [for (final account in statement.accounts) ...account.lines];

      expect(lines.map((l) => l.type).toSet(), {EntryType.contribution, EntryType.mgrContribution});
      expect(lines.first.description, 'Monthly savings: member 0002 (mpesa)');
    });

    test("are only the demo user's own", () {
      expect(demo.statement(groupId: umoja.group.id, memberId: bidii.id), isNull);
      expect(demo.statement(groupId: 'not-a-group', memberId: umoja.id), isNull);
      expect(demo.summary('not-a-group'), isNull);
    });
  });

  test('stays consistent on every day of a year, leap day included', () {
    for (
      var day = DateTime(2027, 6);
      day.isBefore(DateTime(2028, 6));
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      final demo = DemoData.seeded(today: day);
      for (final membership in demo.memberships) {
        final summary = demo.summary(membership.group.id)!;
        final statement = demo.statement(groupId: membership.group.id, memberId: membership.id)!;
        final lines = [for (final account in statement.accounts) ...account.lines];

        expect(lines.every((line) => !line.date.isAfter(day)), isTrue, reason: '$day');
        for (final standing in summary.contributions) {
          expect(standing.paid + standing.arrears - standing.advance, standing.expected, reason: '$day');
        }
        if (summary.totals case final totals?) {
          expect(totals.cashAtHand + totals.mpesa, totals.savings + totals.unallocatedReceipts, reason: '$day');
        }
      }
    }
  });
}
