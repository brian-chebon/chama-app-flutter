import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/fines/data/fines_repositories.dart';
import 'package:chama_ledger/features/fines/domain/fines.dart';
import 'package:chama_ledger/features/loans/data/fake_loans_repository.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:flutter_test/flutter_test.dart';

// The demo is the first thing a visitor opens: home's balances must say what the Loans and Fines screens say.
void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));

  for (final membership in demo.memberships) {
    final group = membership.group;

    test("home's loan balance is what is still owed on the person's loan in ${group.name}", () async {
      final loans = ((await FakeLoansRepository(demo, latency: Duration.zero).loans(group.id)) as Ok<List<Loan>>).value;
      final mine = loans.where((l) => l.memberId == membership.id && l.status == LoanStatus.active);

      expect(mine, hasLength(1));
      expect(demo.summary(group.id)!.balances.loans, mine.single.outstanding);
    });

    test("home's fines are what is left on the person's fines in ${group.name}", () async {
      final fines = ((await FakeFinesRepository(demo, latency: Duration.zero).fines(group.id)) as Ok<List<Fine>>).value;
      final left = fines.where((f) => f.memberId == membership.id).fold(Money.zero, (sum, f) => sum + f.remaining);

      expect(demo.summary(group.id)!.balances.fines, left);
    });
  }
}
