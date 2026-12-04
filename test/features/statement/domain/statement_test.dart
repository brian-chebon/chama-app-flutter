import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_test/flutter_test.dart';

StatementLine _line(String entryId, DateTime date) => StatementLine(
  date: date,
  entryId: entryId,
  type: EntryType.contribution,
  description: 'Monthly savings',
  amount: const Money.ofMinor(100000),
  balance: const Money.ofMinor(100000),
);

StatementAccount _account(String name, List<StatementLine> lines) =>
    StatementAccount(code: name, name: name, opening: Money.zero, closing: Money.zero, lines: lines);

void main() {
  group('latestLines', () {
    final statement = Statement(
      memberId: 'm',
      memberNo: '0002',
      memberName: 'Neema Mfano',
      from: DateTime(2026, 9),
      to: DateTime(2026, 12),
      accounts: [
        _account('Savings', [_line('01a', DateTime(2026, 9, 5)), _line('01c', DateTime(2026, 11, 5))]),
        _account('Merry-go-round', [_line('01b', DateTime(2026, 9, 5)), _line('01d', DateTime(2026, 11, 5))]),
      ],
    );

    test('mixes the accounts, newest first, and later-recorded first on the same day', () {
      expect(statement.latestLines(10).map((l) => (l.account, l.line.entryId)), [
        ('Merry-go-round', '01d'),
        ('Savings', '01c'),
        ('Merry-go-round', '01b'),
        ('Savings', '01a'),
      ]);
    });

    test('keeps only as many as asked for', () {
      expect(statement.latestLines(2).map((l) => l.line.entryId), ['01d', '01c']);
      expect(statement.copyWith(accounts: []).latestLines(5), isEmpty);
    });
  });

  test("an account's money in and out add up its positive and negative lines", () {
    StatementLine line(int cents) => _line('01x', DateTime(2026, 9)).copyWith(amount: Money.ofMinor(cents));
    final account = _account('Loans', [line(500000), line(-120000), line(-30000)]);

    expect(account.moneyIn, const Money.ofMinor(500000));
    expect(account.moneyOut, const Money.ofMinor(150000));
    expect(_account('Empty', []).moneyOut, Money.zero);
  });
}
