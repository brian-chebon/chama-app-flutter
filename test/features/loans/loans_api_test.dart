import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/loans/loan_schedule.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/loans/data/api_loans_repository.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

// Contract tests: the platform's documented loan responses (test/fixtures/api/, copied from chama-platform-laravel)
// parsed by the app's DTOs, and the requests the app sends.
void main() {
  late FakeHttpAdapter http;
  late ApiLoansRepository loans;
  const group = '01je6q4m2z0000000000000001';

  setUp(() {
    http = FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http;
    loans = ApiLoansRepository(dio);
  });

  T ok<T>(Result<T> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => throw StateError('$failure'),
  };

  test('reads the products, and quotes with the same schedule the app computes', () async {
    http.replyFixture(200, 'loan-products.index');
    final products = ok(await loans.products(group));
    final development = products.single;

    expect(development.name, 'Development');
    expect(development.interestMethod, InterestMethod.reducing);
    expect(development.feeRateBp, 100);
    expect(development.feeAmount, isNull);

    http.replyFixture(200, 'loan-products.quote');
    final quote = ok(await loans.quote(group, productId: development.id, principal: const Money.ofMinor(500000)));

    expect(http.requests.last.path, 'groups/$group/loan-products/${development.id}/quote');
    expect(http.requests.last.data, {'principal_minor': 500000});
    expect(quote.eligible, isTrue);
    expect(quote.net, const Money.ofMinor(495000));
    // The platform and the app implement the same shared vectors (platform SPEC §7), so their schedules agree.
    final mine = calculateLoanSchedule(
      principal: quote.principal,
      rateBp: development.rateBp,
      termMonths: development.termMonths,
      method: development.interestMethod,
    );
    expect(quote.schedule.rows, mine.rows);
  });

  test('reads a loan with its schedule, repayments, guarantors and decision', () async {
    http.replyFixture(200, 'loans.show');
    final loan = ok(await loans.loan(group, '01je6q4m2z0000000000000062'));

    expect(loan.status, LoanStatus.active);
    expect(loan.memberName, 'Baraka Mfano');
    expect(loan.guarantors.single.status, GuaranteeStatus.accepted);
    expect(loan.installments, hasLength(3));
    expect(loan.installments.first.paidOn, DateTime(2026, 4, 10));
    expect(loan.repayments.single.amount, const Money.ofMinor(173400));
    expect(loan.approval?.checkerName, 'Jabali Mfano');
    expect(loan.outstanding, const Money.ofMinor(336633));
  });

  test('reads the list, and a new draft', () async {
    http.replyFixture(200, 'loans.index');
    final list = ok(await loans.loans(group));
    expect(list.map((l) => l.status), containsAll([LoanStatus.cancelled, LoanStatus.active]));
    expect(list.first.installments, isEmpty);

    http.replyFixture(201, 'loans.store');
    final draft = ok(
      await loans.apply(
        group,
        productId: 'p1',
        principal: const Money.ofMinor(500000),
        guarantors: [(memberId: 'm1', amount: const Money.ofMinor(200000))],
        purpose: 'Stock for the duka',
      ),
    );
    expect(draft.status, LoanStatus.draft);
    expect(http.requests.last.data, {
      'product_id': 'p1',
      'principal_minor': 500000,
      'purpose': 'Stock for the duka',
      'guarantors': [
        {'member_id': 'm1', 'amount_minor': 200000},
      ],
    });
  });

  test('reads the members for the guarantor picker', () async {
    http.replyFixture(200, 'members.index');
    final members = ok(await loans.members(group));

    expect(members.first.name, 'Neema Mfano');
    expect(http.requests.last.queryParameters, {'status': 'active', 'per_page': 100});
  });

  test('sends each step to its endpoint, and maps a refused rule', () async {
    for (final (step, path, body) in [
      (() => loans.guarantee(group, 'l1', accept: true), 'guarantee', {'approve': true}),
      (() => loans.submit(group, 'l1'), 'submit', null),
      (() => loans.cancel(group, 'l1'), 'cancel', null),
      (() => loans.recommend(group, 'l1', reason: 'Saves'), 'recommend', {'reason': 'Saves'}),
      (() => loans.decide(group, 'l1', approve: false), 'decision', {'approve': false}),
    ]) {
      http.replyFixture(200, 'loans.store');
      ok(await step());
      expect(http.requests.last.path, 'groups/$group/loans/l1/$path');
      expect(http.requests.last.data, body);
    }

    http.replyProblem(422, {
      'type': 'about:blank',
      'title': 'The request breaks a rule of the group or the ledger.',
      'status': 422,
      'detail': "This loan can't go ahead: This loan needs 1 guarantor.",
      'code': 'domain_rule',
    });
    final refused = await loans.submit(group, 'l1');

    expect(
      refused,
      isA<Err<Loan>>().having(
        (e) => e.failure,
        'failure',
        isA<RejectedFailure>().having((f) => f.message, 'message', contains('needs 1 guarantor')),
      ),
    );
  });
}
