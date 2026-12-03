import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/statement/data/statement_dtos.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/api_fixtures.dart';

void main() {
  test('reads the member, the range and each account', () {
    final statement = StatementDto.fromJson(apiObject('members.statement')).toDomain();

    expect(statement.memberNo, '0002');
    expect(statement.memberName, 'Baraka Mfano');
    expect(statement.from, DateTime(2026));
    expect(statement.to, DateTime(2026, 4, 10));
    final savings = statement.accounts.single;
    expect(savings.code, '2000');
    expect(savings.closing, const Money.ofMinor(250000));
    expect(savings.lines.first.type, EntryType.contribution);
    expect(savings.lines.first.date, DateTime(2026, 1, 5));
  });

  test("each line's balance runs from the opening to the closing balance", () {
    for (final account in StatementDto.fromJson(apiObject('members.statement')).toDomain().accounts) {
      var balance = account.opening;
      for (final line in account.lines) {
        balance += line.amount;
        expect(line.balance, balance);
      }
      expect(balance, account.closing);
    }
  });

  test('maps every platform entry type, and an unknown one to other', () {
    const platform = {
      'contribution': EntryType.contribution,
      'fine_charged': EntryType.fineCharged,
      'fine_paid': EntryType.finePaid,
      'loan_disbursed': EntryType.loanDisbursed,
      'processing_fee': EntryType.processingFee,
      'loan_repayment': EntryType.loanRepayment,
      'mgr_contribution': EntryType.mgrContribution,
      'mgr_payout': EntryType.mgrPayout,
      'unmatched_receipt': EntryType.unmatchedReceipt,
      'receipt_allocated': EntryType.receiptAllocated,
      'mpesa_charges': EntryType.mpesaCharges,
      'opening_balance': EntryType.openingBalance,
      'expense': EntryType.expense,
      'reversal': EntryType.reversal,
    };

    for (final MapEntry(:key, :value) in platform.entries) {
      expect(entryTypeFromJson(key), value, reason: key);
    }
    expect(entryTypeFromJson('dividend_paid'), EntryType.other);
    expect(platform.values.toSet(), EntryType.values.toSet()..remove(EntryType.other));
  });
}
