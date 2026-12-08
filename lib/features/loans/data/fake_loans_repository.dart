import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/loans/loan_schedule.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';

/// The demo's loans, with schedules from the app's own loan maths (the shared vectors' implementation). In each group
/// the demo person has a loan being repaid, a guarantor request waiting, and, as an official, a loan to decide.
final class FakeLoansRepository extends FakeRepository implements LoansRepository {
  new(this._demo, {super.latency});

  final DemoData _demo;
  final _loans = <String, List<Loan>>{};
  var _next = 0;

  /// What the demo person may borrow against.
  static const freeSavings = Money.ofMinor(3000000);

  static const _products = [
    LoanProduct(
      id: 'demo-p-dev',
      name: 'Development',
      interestMethod: InterestMethod.reducing,
      rateBp: 100,
      termMonths: 12,
      savingsMultipleBp: 30000,
      penaltyBp: 1000,
      graceDays: 7,
      guarantorsRequired: 2,
      minMembershipMonths: 6,
      feeRateBp: 100,
    ),
    LoanProduct(
      id: 'demo-p-emergency',
      name: 'Emergency',
      interestMethod: InterestMethod.flat,
      rateBp: 200,
      termMonths: 3,
      savingsMultipleBp: 10000,
      penaltyBp: 500,
      graceDays: 3,
      guarantorsRequired: 0,
      minMembershipMonths: 3,
      feeAmount: Money.ofMinor(10000),
    ),
  ];

  static const _members = [
    GroupMember(id: 'demo-m-01', memberNo: '0001', name: 'Neema Mfano'),
    GroupMember(id: 'demo-m-02', memberNo: '0002', name: 'Baraka Mfano'),
    GroupMember(id: 'demo-m-03', memberNo: '0003', name: 'Amani Mfano'),
    GroupMember(id: 'demo-m-04', memberNo: '0004', name: 'Zawadi Mfano'),
  ];

  @override
  Future<Result<List<LoanProduct>>> products(String groupId) => respond(() => const Ok(_products));

  @override
  Future<Result<LoanQuote>> quote(String groupId, {required String productId, required Money principal}) => respond(() {
    final product = _products.firstWhere((p) => p.id == productId);
    final owed = _owedBy(groupId, _me(groupId).id);
    final limit = freeSavings.basisPoints(product.savingsMultipleBp);
    final fee = _fee(product, principal);
    return Ok(
      LoanQuote(
        principal: principal,
        fee: fee,
        net: principal - fee,
        freeSavings: freeSavings,
        owedOnOtherLoans: owed,
        limit: limit,
        eligible: !(principal + owed > limit),
        problems: [
          if (principal + owed > limit) 'The most you can borrow now is ${(limit - owed).format(locale: 'en')}.',
        ],
        schedule: _schedule(product, principal),
      ),
    );
  });

  @override
  Future<Result<List<Loan>>> loans(String groupId) => respond(() => Ok(List.unmodifiable(_book(groupId).reversed)));

  @override
  Future<Result<Loan>> loan(String groupId, String loanId) =>
      respond(() => found(_book(groupId).where((l) => l.id == loanId).firstOrNull));

  @override
  Future<Result<List<GroupMember>>> members(String groupId) => respond(() => Ok([_me(groupId), ..._members]));

  @override
  Future<Result<Loan>> apply(
    String groupId, {
    required String productId,
    required Money principal,
    required List<Pledge> guarantors,
    String? purpose,
  }) => respond(() {
    final product = _products.firstWhere((p) => p.id == productId);
    final me = _me(groupId);
    final loan = _draft(
      product,
      me,
      principal,
      purpose: purpose,
      guarantors: [
        for (final g in guarantors)
          LoanGuarantor(
            memberId: g.memberId,
            memberNo: _members.firstWhere((m) => m.id == g.memberId).memberNo,
            name: _members.firstWhere((m) => m.id == g.memberId).name,
            amount: g.amount,
            // The demo's other members answer at once.
            status: GuaranteeStatus.accepted,
          ),
      ],
    );
    _book(groupId).add(loan);
    return Ok(loan);
  });

  @override
  Future<Result<Loan>> guarantee(String groupId, String loanId, {required bool accept}) =>
      _change(groupId, loanId, (loan) {
        final me = _me(groupId).id;
        return Ok(
          loan.copyWith(
            guarantors: [
              for (final g in loan.guarantors)
                if (g.memberId == me)
                  g.copyWith(status: accept ? GuaranteeStatus.accepted : GuaranteeStatus.declined)
                else
                  g,
            ],
          ),
        );
      });

  @override
  Future<Result<Loan>> submit(String groupId, String loanId) => _change(groupId, loanId, (loan) {
    final product = _products.firstWhere((p) => p.name == loan.productName);
    final accepted = loan.guarantors.where((g) => g.status == GuaranteeStatus.accepted).length;
    if (accepted < product.guarantorsRequired) {
      return Err(
        RejectedFailure(
          code: 'domain_rule',
          message: "This loan can't go ahead: This loan needs ${product.guarantorsRequired} guarantors.",
        ),
      );
    }
    return Ok(loan.copyWith(status: LoanStatus.submitted));
  });

  @override
  Future<Result<Loan>> cancel(String groupId, String loanId) =>
      _change(groupId, loanId, (loan) => Ok(loan.copyWith(status: LoanStatus.cancelled)));

  @override
  Future<Result<Loan>> recommend(String groupId, String loanId, {required String reason}) => _change(
    groupId,
    loanId,
    (loan) => Ok(
      loan.copyWith(
        approval: LoanApproval(status: 'pending', makerId: _me(groupId).id, makerName: 'You', reason: reason),
      ),
    ),
  );

  @override
  Future<Result<Loan>> decide(String groupId, String loanId, {required bool approve, String? note}) =>
      _change(groupId, loanId, (loan) {
        final me = _me(groupId);
        return Ok(
          loan.copyWith(
            status: approve ? LoanStatus.approved : LoanStatus.rejected,
            approval: loan.approval?.copyWith(
              status: approve ? 'approved' : 'rejected',
              checkerName: me.name,
              decisionNote: note,
            ),
          ),
        );
      });

  Future<Result<Loan>> _change(String groupId, String loanId, Result<Loan> Function(Loan loan) change) => respond(() {
    final book = _book(groupId);
    final i = book.indexWhere((l) => l.id == loanId);
    if (i < 0) {
      return const Err(NotFoundFailure());
    }
    final result = change(book[i]);
    if (result case Ok(:final value)) {
      book[i] = value;
    }
    return result;
  });

  GroupMember _me(String groupId) {
    final membership = _demo.memberships.firstWhere((m) => m.group.id == groupId);
    return GroupMember(id: membership.id, memberNo: membership.memberNo, name: _demo.user.name);
  }

  List<Loan> _book(String groupId) => _loans.putIfAbsent(groupId, () {
    final me = _me(groupId);
    final today = _demo.today;
    final development = _products.first;
    final emergency = _products.last;

    // Mine, paid out two months ago, the first installment paid.
    final disbursed = DateTime(today.year, today.month - 2, today.day);
    const principal = DemoData.myLoanPrincipal;
    final schedule = _schedule(development, principal);
    final mine = _draft(development, me, principal, purpose: 'Stock for the shop').copyWith(
      status: LoanStatus.active,
      disbursedOn: disbursed,
      installments: [
        for (final row in schedule.rows)
          LoanInstallment(
            number: row.number,
            dueOn: DateTime(disbursed.year, disbursed.month + row.number, disbursed.day),
            principal: row.principal,
            interest: row.interest,
            penalty: Money.zero,
            owed: row.number == 1 ? Money.zero : row.payment,
            paidOn: row.number == 1 ? DateTime(disbursed.year, disbursed.month + 1, disbursed.day) : null,
          ),
      ],
      outstanding: schedule.rows.skip(1).fold<Money>(Money.zero, (sum, r) => sum + r.payment),
      repayments: [
        LoanRepayment(
          id: 'demo-r-1',
          amount: schedule.rows.first.payment,
          penalty: Money.zero,
          interest: schedule.rows.first.interest,
          principal: schedule.rows.first.principal,
          receivedOn: DateTime(disbursed.year, disbursed.month + 1, disbursed.day),
        ),
      ],
    );

    // Baraka asks me to guarantee an emergency loan.
    final asked = _draft(
      emergency,
      _members[1],
      const Money.ofMinor(500000),
      purpose: 'School fees',
      guarantors: [
        LoanGuarantor(
          memberId: me.id,
          memberNo: me.memberNo,
          name: me.name,
          amount: const Money.ofMinor(200000),
          status: GuaranteeStatus.pending,
        ),
      ],
    );

    // Amani's loan, recommended by Neema, waiting for a second official.
    final waiting = _draft(development, _members[2], const Money.ofMinor(1500000), purpose: 'A dairy cow').copyWith(
      status: LoanStatus.submitted,
      approval: const LoanApproval(
        status: 'pending',
        makerId: 'demo-m-01',
        makerName: 'Neema Mfano',
        reason: 'Saves every month; the purpose is checked.',
      ),
    );

    return [mine, asked, waiting];
  });

  Loan _draft(
    LoanProduct product,
    GroupMember member,
    Money principal, {
    String? purpose,
    List<LoanGuarantor> guarantors = const [],
  }) {
    final fee = _fee(product, principal);
    return Loan(
      id: 'demo-l-${_next++}',
      status: LoanStatus.draft,
      productName: product.name,
      memberId: member.id,
      memberNo: member.memberNo,
      memberName: member.name,
      principal: principal,
      fee: fee,
      net: principal - fee,
      interestMethod: product.interestMethod,
      rateBp: product.rateBp,
      termMonths: product.termMonths,
      penaltyBp: product.penaltyBp,
      graceDays: product.graceDays,
      guarantors: guarantors,
      purpose: purpose,
    );
  }

  Money _owedBy(String groupId, String memberId) =>
      _book(groupId)
          .where((l) => l.memberId == memberId && (l.status == LoanStatus.active || l.status == LoanStatus.submitted))
          .fold(Money.zero, (sum, l) => sum + (l.outstanding ?? l.principal));

  static Money _fee(LoanProduct product, Money principal) =>
      product.feeAmount ?? (product.feeRateBp == null ? Money.zero : principal.basisPoints(product.feeRateBp!));

  static LoanSchedule _schedule(LoanProduct product, Money principal) => calculateLoanSchedule(
    principal: principal,
    rateBp: product.rateBp,
    termMonths: product.termMonths,
    method: product.interestMethod,
  );
}
