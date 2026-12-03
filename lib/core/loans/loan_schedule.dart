import 'package:chama_ledger/core/money/money.dart';
import 'package:flutter/foundation.dart';

/// How a loan charges interest.
enum InterestMethod {
  /// Interest on the original principal for the whole term.
  flat,

  /// Equal payments (annuity), with interest on the remaining balance each month.
  reducing,
}

/// One installment of a schedule.
@immutable
final class ScheduleRow {
  /// Creates a row.
  const new({required this.number, required this.principal, required this.interest, required this.balanceAfter});

  /// 1 for the first installment.
  final int number;

  /// The principal repaid by this installment.
  final Money principal;

  /// The interest in this installment.
  final Money interest;

  /// What is still owed after it.
  final Money balanceAfter;

  /// Principal plus interest.
  Money get payment => principal + interest;

  @override
  bool operator ==(Object other) =>
      other is ScheduleRow &&
      other.number == number &&
      other.principal == principal &&
      other.interest == interest &&
      other.balanceAfter == balanceAfter;

  @override
  int get hashCode => Object.hash(number, principal, interest, balanceAfter);

  @override
  String toString() => 'ScheduleRow($number: $principal + $interest, balance $balanceAfter)';
}

/// A loan's repayment schedule.
final class LoanSchedule {
  /// Creates a schedule.
  const new({
    required this.method,
    required this.principal,
    required this.rateBp,
    required this.rows,
    required this.installment,
  });

  /// Flat or reducing.
  final InterestMethod method;

  /// The amount borrowed.
  final Money principal;

  /// Basis points per month (1000 = 10.00%).
  final int rateBp;

  /// One row per month.
  final List<ScheduleRow> rows;

  /// The level payment of a reducing loan; null for flat and interest-free loans.
  final Money? installment;

  /// All the interest over the term.
  Money get totalInterest => rows.fold(Money.zero, (sum, row) => sum + row.interest);

  /// Principal plus interest.
  Money get totalPayable => principal + totalInterest;
}

/// Builds loan schedules exactly as the platform does (platform SPEC §7), so the app shows the same rows to the cent.
///
/// Integer maths with HALF_UP rounding throughout; `test/fixtures/loan-test-vectors.json` holds the cases all
/// implementations must reproduce. With r = rateBp / 10000 per month:
/// - flat: total interest I = round(P × r × n); each installment takes floor(P/n) principal and floor(I/n) interest, and
///   the last takes what is left of each.
/// - reducing: payment A = round(P × r / (1 − (1 + r)^−n)), computed exactly as
///   P·b·(10000 + b)^n / (10000·((10000 + b)^n − 10000^n)) with b = rateBp. Each month, interest = round(balance × r)
///   and principal = A − interest; the last month's principal is whatever balance remains. A zero rate splits the
///   principal evenly.
LoanSchedule calculateLoanSchedule({
  required Money principal,
  required int rateBp,
  required int termMonths,
  required InterestMethod method,
}) {
  if (!principal.isPositive) {
    throw ArgumentError.value(principal, 'principal', 'must be more than zero');
  }
  if (rateBp < 0) {
    throw ArgumentError.value(rateBp, 'rateBp', 'cannot be negative');
  }
  if (termMonths < 1) {
    throw ArgumentError.value(termMonths, 'termMonths', 'must be at least one month');
  }

  if (method == InterestMethod.flat) {
    return _flat(principal, rateBp, termMonths);
  }

  return rateBp == 0 ? _interestFree(principal, termMonths) : _reducing(principal, rateBp, termMonths);
}

final _tenThousand = BigInt.from(10000);

LoanSchedule _flat(Money principal, int bp, int n) {
  final interest = Money.ofMinor(
    roundHalfUp(BigInt.from(principal.minor) * BigInt.from(bp) * BigInt.from(n), _tenThousand),
  );
  final principalParts = principal.splitEvenly(n);
  final interestParts = interest.splitEvenly(n);

  var balance = principal;
  final rows = <ScheduleRow>[];
  for (var i = 0; i < n; i++) {
    balance -= principalParts[i];
    rows.add(
      ScheduleRow(number: i + 1, principal: principalParts[i], interest: interestParts[i], balanceAfter: balance),
    );
  }

  return LoanSchedule(
    method: InterestMethod.flat,
    principal: principal,
    rateBp: bp,
    rows: List.unmodifiable(rows),
    installment: null,
  );
}

LoanSchedule _interestFree(Money principal, int n) {
  var balance = principal;
  final rows = <ScheduleRow>[];
  final parts = principal.splitEvenly(n);
  for (var i = 0; i < n; i++) {
    balance -= parts[i];
    rows.add(ScheduleRow(number: i + 1, principal: parts[i], interest: Money.zero, balanceAfter: balance));
  }

  return LoanSchedule(
    method: InterestMethod.reducing,
    principal: principal,
    rateBp: 0,
    rows: List.unmodifiable(rows),
    installment: null,
  );
}

LoanSchedule _reducing(Money principal, int bp, int n) {
  final growth = BigInt.from(10000 + bp).pow(n);
  final installment = Money.ofMinor(
    roundHalfUp(BigInt.from(principal.minor) * BigInt.from(bp) * growth, _tenThousand * (growth - _tenThousand.pow(n))),
  );

  var balance = principal;
  final rows = <ScheduleRow>[];
  for (var i = 1; i <= n; i++) {
    final interest = Money.ofMinor(roundHalfUp(BigInt.from(balance.minor) * BigInt.from(bp), _tenThousand));
    final part = i == n ? balance : installment - interest;
    balance -= part;
    rows.add(ScheduleRow(number: i, principal: part, interest: interest, balanceAfter: balance));
  }

  return LoanSchedule(
    method: InterestMethod.reducing,
    principal: principal,
    rateBp: bp,
    rows: List.unmodifiable(rows),
    installment: installment,
  );
}
