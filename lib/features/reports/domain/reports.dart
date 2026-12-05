import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';

/// One account on a statement, signed so its normal balance is positive.
final class ReportLine {
  const new({required this.code, required this.name, required this.amount});

  final String code;
  final String name;
  final Money amount;
}

/// One account on the trial balance: a net debit or a net credit.
final class TrialBalanceLine {
  const new({required this.code, required this.name, required this.debit, required this.credit});

  final String code;
  final String name;
  final Money debit;
  final Money credit;
}

/// The group's books for officials (the platform's SPEC §19): balances at the end of [asOf], and income from
/// 1 January to [asOf]. Cash basis: interest and fines count when they are posted.
final class GroupReports {
  const new({
    required this.asOf,
    required this.trialBalance,
    required this.income,
    required this.expenses,
    required this.surplus,
    required this.assets,
    required this.funding,
    required this.surplusToDate,
    required this.loans,
    required this.loansOutstanding,
    required this.par30BasisPoints,
  });

  final DateTime asOf;
  final List<TrialBalanceLine> trialBalance;
  final List<ReportLine> income;
  final List<ReportLine> expenses;
  final Money surplus;

  /// The balance sheet: assets, then liabilities and equity.
  final List<ReportLine> assets;
  final List<ReportLine> funding;
  final Money surplusToDate;

  /// Active and defaulted loans, the principal still owed on them, and PAR30: the share of it on loans with an
  /// installment more than 30 days overdue.
  final int loans;
  final Money loansOutstanding;
  final int par30BasisPoints;

  Money get totalDebit => trialBalance.fold(Money.zero, (sum, line) => sum + line.debit);
  Money get totalCredit => trialBalance.fold(Money.zero, (sum, line) => sum + line.credit);
  bool get balanced => totalDebit == totalCredit;
  Money get totalAssets => assets.fold(Money.zero, (sum, line) => sum + line.amount);
  Money get totalFunding => funding.fold(surplusToDate, (sum, line) => sum + line.amount);
}

/// Reads [GroupReports]; officials only (the platform answers others with 403).
abstract interface class ReportsRepository {
  Future<Result<GroupReports>> reports(String groupId);
}
