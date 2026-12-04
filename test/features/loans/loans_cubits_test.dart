import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/loans/data/fake_loans_repository.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:chama_ledger/features/loans/presentation/loans_cubits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoData demo;
  late FakeLoansRepository repository;
  late String group;
  late String me;

  setUp(() {
    demo = DemoData.seeded(today: DateTime(2026, 12, 4));
    repository = FakeLoansRepository(demo, latency: Duration.zero);
    final membership = demo.memberships.first;
    group = membership.group.id;
    me = membership.id;
  });

  test('lists the products and the loans this person may see', () async {
    final cubit = LoansCubit(repository, group);
    addTearDown(cubit.close);
    await cubit.load();

    final ready = cubit.state as LoansReady;
    expect(ready.products.map((p) => p.name), ['Development', 'Emergency']);
    expect(ready.loans.where((l) => l.memberId == me).single.status, LoanStatus.active);
    expect(ready.loans.where((l) => l.pendingPledgeOf(me) != null), hasLength(1));
  });

  test('a guarantor accepts, and the borrower can then submit', () async {
    final asked = value(await repository.loans(group)).firstWhere((l) => l.pendingPledgeOf(me) != null);
    final cubit = LoanCubit(repository, group, asked.id);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.guarantee(accept: true);
    final loan = (cubit.state as LoanReady).loan;
    expect(loan.guarantors.single.status, GuaranteeStatus.accepted);
    expect(loan.pendingPledgeOf(me), isNull);
  });

  test('shows a refused step as an error and keeps the loan', () async {
    final applied = await repository.apply(
      group,
      productId: 'demo-p-dev',
      principal: const Money.ofMinor(100000),
      guarantors: const [],
    );
    final cubit = LoanCubit(repository, group, value(applied).id);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.submit();

    final state = cubit.state as LoanReady;
    expect(state.loan.status, LoanStatus.draft);
    expect(state.error, isA<RejectedFailure>().having((f) => f.message, 'message', contains('needs 2 guarantors')));
  });

  test('an official approves a recommended loan', () async {
    final waiting = value(await repository.loans(group)).firstWhere((l) => l.status == LoanStatus.submitted);
    final cubit = LoanCubit(repository, group, waiting.id);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.decide(approve: true, note: 'Agreed');

    final loan = (cubit.state as LoanReady).loan;
    expect(loan.status, LoanStatus.approved);
    expect(loan.approval?.checkerName, demo.user.name);
  });

  test('checks an amount against the limit, then saves the application', () async {
    final cubit = ApplyLoanCubit(repository, group);
    addTearDown(cubit.close);
    await cubit.load();
    cubit.selectProduct('demo-p-emergency');

    await cubit.check(const Money.ofMinor(5000000));
    var ready = cubit.state as ApplyLoanReady;
    expect(ready.quote?.eligible, isFalse);
    expect(ready.quote?.limit, const Money.ofMinor(3000000));

    await cubit.check(const Money.ofMinor(1000000));
    ready = cubit.state as ApplyLoanReady;
    expect(ready.quote?.eligible, isTrue);
    expect(ready.quote?.schedule.rows, hasLength(3));

    await cubit.apply(principal: const Money.ofMinor(1000000), guarantors: const [], purpose: 'Medical bill');
    expect((cubit.state as ApplyLoanReady).applied?.status, LoanStatus.draft);
  });
}

T value<T>(Result<T> result) => switch (result) {
  Ok(:final value) => value,
  Err(:final failure) => throw StateError('$failure'),
};
