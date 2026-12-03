import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:chama_ledger/core/loans/loan_schedule.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

/// The shared vectors from the platform repo's `docs/loan-test-vectors.json`, copied byte for byte from
/// chama-platform-laravel commit 64af15a on main. Every row must match to the cent; when the platform changes the file,
/// copy it again and note the new commit here.
List<Map<String, Object?>> _vectors() {
  final json = jsonDecode(File('test/fixtures/loan-test-vectors.json').readAsStringSync()) as Map<String, Object?>;
  return (json['cases']! as List<Object?>).cast<Map<String, Object?>>();
}

void main() {
  group('shared loan test vectors', () {
    for (final vector in _vectors()) {
      test(vector['id']! as String, () {
        final expected = vector['expected']! as Map<String, Object?>;
        final schedule = calculateLoanSchedule(
          principal: Money.ofMinor(vector['principal_minor']! as int),
          rateBp: vector['rate_bp']! as int,
          termMonths: vector['term_months']! as int,
          method: InterestMethod.values.byName(vector['method']! as String),
        );

        final rows = [
          for (final row in schedule.rows)
            {
              'n': row.number,
              'principal_minor': row.principal.minor,
              'interest_minor': row.interest.minor,
              'payment_minor': row.payment.minor,
              'balance_minor': row.balanceAfter.minor,
            },
        ];

        expect(rows, expected['rows']);
        expect(schedule.installment?.minor, expected['installment_minor']);
        expect(schedule.totalInterest.minor, expected['total_interest_minor']);
        expect(schedule.totalPayable.minor, expected['total_payable_minor']);
      });
    }
  });

  test('always repays exactly the principal and ends at zero', () {
    final random = Random(11);

    for (final method in InterestMethod.values) {
      for (var i = 0; i < 200; i++) {
        final principal = Money.ofMinor(random.nextInt(100000000) + 1);
        final schedule = calculateLoanSchedule(
          principal: principal,
          rateBp: random.nextInt(2001),
          termMonths: random.nextInt(60) + 1,
          method: method,
        );

        expect(schedule.rows.fold(Money.zero, (sum, r) => sum + r.principal), principal);
        expect(schedule.rows.last.balanceAfter.isZero, isTrue);
        expect(schedule.rows.every((r) => !r.principal.isNegative && !r.interest.isNegative), isTrue);
      }
    }
  });

  test('refuses impossible loans', () {
    expect(
      () => calculateLoanSchedule(principal: Money.zero, rateBp: 100, termMonths: 3, method: InterestMethod.flat),
      throwsArgumentError,
    );
    expect(
      () => calculateLoanSchedule(
        principal: const Money.ofMinor(1),
        rateBp: -1,
        termMonths: 3,
        method: InterestMethod.flat,
      ),
      throwsArgumentError,
    );
    expect(
      () => calculateLoanSchedule(
        principal: const Money.ofMinor(1),
        rateBp: 1,
        termMonths: 0,
        method: InterestMethod.flat,
      ),
      throwsArgumentError,
    );
  });
}
