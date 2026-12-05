import 'dart:collection';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:chama_ledger/features/payments/presentation/pay_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers from a script, and records every call.
final class ScriptedPayments implements PaymentsRepository {
  final sends = Queue<Result<Payment>>();
  final checks = Queue<Result<Payment>>();
  final keys = <String>[];
  int checked = 0;

  @override
  Future<Result<Payment>> requestStk(
    String groupId, {
    required String scheduleId,
    required Money amount,
    required String idempotencyKey,
    String? phone,
  }) async {
    keys.add(idempotencyKey);
    return sends.removeFirst();
  }

  @override
  Future<Result<Payment>> payment(String groupId, String paymentId) async {
    checked++;
    return checks.isEmpty ? Ok(pending) : checks.removeFirst();
  }
}

final pending = Payment(
  id: 'p1',
  status: PaymentStatus.pending,
  amount: const Money.ofMinor(100000),
  scheduleId: 's1',
  scheduleName: 'Monthly savings',
  phone: '+2547XXXXXXXX',
  requestedAt: DateTime.utc(2026, 12, 5, 6),
);

void main() {
  late ScriptedPayments payments;
  late DateTime now;
  late int keys;

  setUp(() {
    payments = ScriptedPayments();
    now = DateTime.utc(2026, 12, 5, 6);
    keys = 0;
  });

  /// A cubit whose waits pass at once and move its clock on by the wait.
  PayCubit cubit() {
    final cubit = PayCubit(
      payments,
      'g1',
      wait: (d) async => now = now.add(d),
      now: () => now,
      newKey: () => 'key-${++keys}',
    );
    addTearDown(cubit.close);
    return cubit;
  }

  const amount = Money.ofMinor(100000);

  test('sends the prompt, waits while M-Pesa is pending, and shows the receipt when paid', () async {
    payments.sends.add(Ok(pending));
    payments.checks.addAll([Ok(pending), Ok(pending.copyWith(status: PaymentStatus.paid, receipt: 'TDA1B2C3D4'))]);
    final pay = cubit();
    final states = <PayState>[];
    final sub = pay.stream.listen(states.add);
    addTearDown(sub.cancel);

    await pay.pay(scheduleId: 's1', amount: amount);
    // The cubit's stream delivers on a later microtask.
    await Future<void>.delayed(Duration.zero);

    expect(states.map((s) => s.runtimeType), [PayForm, PayWaiting, PayPaid]);
    expect((pay.state as PayPaid).payment.receipt, 'TDA1B2C3D4');
    expect(payments.checked, 2);
    expect(payments.keys, ['key-1']);
  });

  test('shows how M-Pesa refused', () async {
    payments.sends.add(Ok(pending));
    payments.checks.add(
      Ok(pending.copyWith(status: PaymentStatus.failed, resultDescription: 'Request cancelled by user')),
    );
    final pay = cubit();

    await pay.pay(scheduleId: 's1', amount: amount);

    expect((pay.state as PayFailed).payment.resultDescription, 'Request cancelled by user');
  });

  test('stops asking after two minutes and offers to check the status by hand', () async {
    payments.sends.add(Ok(pending));
    final pay = cubit();

    await pay.pay(scheduleId: 's1', amount: amount);

    expect(pay.state, isA<PayWaiting>().having((s) => s.slow, 'slow', isTrue));
    // One check every 3 s for 2 minutes.
    expect(payments.checked, 40);

    payments.checks.add(Ok(pending.copyWith(status: PaymentStatus.paid)));
    await pay.checkStatus();
    expect(pay.state, isA<PayPaid>());
  });

  test('keeps the key when the send got lost, so trying again cannot ring the phone twice', () async {
    payments.sends.addAll([const Err(NetworkFailure()), Ok(pending)]);
    payments.checks.add(Ok(pending.copyWith(status: PaymentStatus.paid)));
    final pay = cubit();

    await pay.pay(scheduleId: 's1', amount: amount);
    expect(pay.state, isA<PayForm>().having((s) => s.error, 'error', isA<NetworkFailure>()));

    await pay.pay(scheduleId: 's1', amount: amount);
    expect(payments.keys, ['key-1', 'key-1']);
    expect(pay.state, isA<PayPaid>());
  });

  test('makes a new key for a different amount, and after a refusal', () async {
    payments.sends.addAll([
      const Err(NetworkFailure()),
      const Err(RejectedFailure(code: 'domain_rule', message: 'Payments must be whole shillings.')),
      Ok(pending),
    ]);
    payments.checks.add(Ok(pending.copyWith(status: PaymentStatus.paid)));
    final pay = cubit();

    await pay.pay(scheduleId: 's1', amount: amount);
    await pay.pay(scheduleId: 's1', amount: const Money.ofMinor(50000));
    await pay.pay(scheduleId: 's1', amount: const Money.ofMinor(50000));

    expect(payments.keys, ['key-1', 'key-2', 'key-3']);
  });

  test('stops asking when the person stops waiting', () async {
    payments.sends.add(Ok(pending));
    late PayCubit pay;
    var waits = 0;
    pay = PayCubit(
      payments,
      'g1',
      wait: (d) async {
        if (++waits == 2) {
          pay.stopWaiting();
        }
      },
      now: () => now,
    );
    addTearDown(pay.close);

    await pay.pay(scheduleId: 's1', amount: amount);

    expect(pay.state, const PayState.form());
    expect(payments.checked, 1);
  });

  test('a new payment after one ended uses a new key', () async {
    payments.sends.addAll([Ok(pending.copyWith(status: PaymentStatus.paid)), Ok(pending.copyWith(id: 'p2'))]);
    payments.checks.add(Ok(pending.copyWith(id: 'p2', status: PaymentStatus.paid)));
    final pay = cubit();

    await pay.pay(scheduleId: 's1', amount: amount);
    pay.startOver();
    await pay.pay(scheduleId: 's1', amount: amount);

    expect(payments.keys, ['key-1', 'key-2']);
  });
}
