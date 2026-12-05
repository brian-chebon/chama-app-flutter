import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/reports/domain/reports.dart';
import 'package:dio/dio.dart';

/// [ReportsRepository] over the platform's `reports/*`: balances today and income since 1 January (the defaults).
final class ApiReportsRepository implements ReportsRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<GroupReports>> reports(String groupId) => guard(() async {
    final base = 'groups/${Uri.encodeComponent(groupId)}/reports';
    // One after the other: four small reads, and the platform answers each from the same journal.
    final trial = await _read('$base/trial-balance');
    final income = await _read('$base/income-statement');
    final sheet = await _read('$base/balance-sheet');
    final loans = await _read('$base/loan-portfolio');

    return GroupReports(
      asOf: DateTime.parse(sheet['as_of'] as String),
      trialBalance: [
        for (final row in trial['rows'] as List<Object?>)
          switch (row) {
            final Map<String, dynamic> r => TrialBalanceLine(
              code: r['code'] as String,
              name: r['name'] as String,
              debit: Money.fromJson(r['debit']),
              credit: Money.fromJson(r['credit']),
            ),
            _ => throw const FormatException('Bad trial balance row'),
          },
      ],
      income: _lines(income['income']),
      expenses: _lines(income['expenses']),
      surplus: Money.fromJson(income['surplus']),
      assets: _lines(sheet['assets']),
      funding: [..._lines(sheet['liabilities']), ..._lines(sheet['equity'])],
      surplusToDate: Money.fromJson(sheet['surplus_to_date']),
      loans: loans['loans'] as int,
      loansOutstanding: Money.fromJson(loans['outstanding']),
      par30BasisPoints: loans['par30_bp'] as int,
    );
  });

  Future<Map<String, dynamic>> _read(String path) async => dataOf<Map<String, dynamic>>(await _dio.get<Object?>(path));

  static List<ReportLine> _lines(Object? rows) => [
    for (final row in rows! as List<Object?>)
      switch (row) {
        final Map<String, dynamic> r => ReportLine(
          code: r['code'] as String,
          name: r['name'] as String,
          amount: Money.fromJson(r['amount']),
        ),
        _ => throw const FormatException('Bad report row'),
      },
  ];
}

/// The demo's books: one set of figures that balance, for the treasurer's view.
final class FakeReportsRepository extends FakeRepository implements ReportsRepository {
  new(this._demo, {super.latency});

  final DemoData _demo;

  @override
  Future<Result<GroupReports>> reports(String groupId) => respond(() {
    ReportLine line(String code, String name, int shillings) =>
        ReportLine(code: code, name: name, amount: Money.ofMinor(shillings * 100));
    final assets = [
      line('1000', 'M-Pesa paybill/till', 48500),
      line('1010', 'Cash with treasurer', 6000),
      line('1100', 'Loans receivable', 30000),
      line('1200', 'Fines receivable', 300),
    ];
    final funding = [line('2000', 'Member savings', 82000)];
    final income = [
      line('4000', 'Interest income', 1500),
      line('4100', 'Fines income', 1200),
      line('4200', 'Fees income', 300),
    ];
    final expenses = [line('5000', 'M-Pesa and bank charges', 200)];
    TrialBalanceLine debit(ReportLine l) =>
        TrialBalanceLine(code: l.code, name: l.name, debit: l.amount, credit: Money.zero);
    TrialBalanceLine credit(ReportLine l) =>
        TrialBalanceLine(code: l.code, name: l.name, debit: Money.zero, credit: l.amount);

    return Ok(
      GroupReports(
        asOf: _demo.today,
        trialBalance: [...assets.map(debit), ...funding.map(credit), ...income.map(credit), ...expenses.map(debit)],
        income: income,
        expenses: expenses,
        surplus: const Money.ofMinor(280000),
        assets: assets,
        funding: funding,
        surplusToDate: const Money.ofMinor(280000),
        loans: 2,
        loansOutstanding: const Money.ofMinor(3000000),
        par30BasisPoints: 0,
      ),
    );
  });
}
