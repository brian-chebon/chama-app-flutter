import 'dart:async';
import 'dart:collection';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:chama_ledger/features/payments/presentation/pay_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers from a script, and records every call.
final class ScriptedPayments implements PaymentsRepository {
  final sends = Queue<Result<Payment>>();
  final checks = Queue<Result<Payment>>();
  final keys = <String>[];
  final targets = <PaymentTarget>[];
  int checked = 0;

  @override
  Future<Result<Payment>> requestStk(
    String groupId, {
    required PaymentTarget target,
    required Money amount,
    required String idempotencyKey,
    String? phone,
  }) async {
    keys.add(idempotencyKey);
    targets.add(target);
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
  target: const PaymentTarget.contribution('s1'),
  targetName: 'Monthly savings',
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

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);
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

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);

    expect((pay.state as PayFailed).payment.resultDescription, 'Request cancelled by user');
  });

  test('stops asking after two minutes and offers to check the status by hand', () async {
    payments.sends.add(Ok(pending));
    final pay = cubit();

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);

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

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);
    expect(pay.state, isA<PayForm>().having((s) => s.error, 'error', isA<NetworkFailure>()));

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);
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

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);
    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: const Money.ofMinor(50000));
    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: const Money.ofMinor(50000));

    expect(payments.keys, ['key-1', 'key-2', 'key-3']);
  });

  test('makes a new key for a fine after a lost send for a contribution, and keeps it for the same fine', () async {
    payments.sends.addAll([const Err(NetworkFailure()), const Err(NetworkFailure()), Ok(pending)]);
    payments.checks.add(Ok(pending.copyWith(status: PaymentStatus.paid)));
    final pay = cubit();

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);
    await pay.pay(target: const PaymentTarget.fine('f1'), amount: amount);
    await pay.pay(target: const PaymentTarget.fine('f1'), amount: amount);

    expect(payments.keys, ['key-1', 'key-2', 'key-2']);
    expect(payments.targets.last, const PaymentTarget.fine('f1'));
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

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);

    expect(pay.state, const PayState.form());
    expect(payments.checked, 1);
  });

  test('a new payment after one ended uses a new key', () async {
    payments.sends.addAll([Ok(pending.copyWith(status: PaymentStatus.paid)), Ok(pending.copyWith(id: 'p2'))]);
    payments.checks.add(Ok(pending.copyWith(id: 'p2', status: PaymentStatus.paid)));
    final pay = cubit();

    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);
    pay.startOver();
    await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);

    expect(payments.keys, ['key-1', 'key-2']);
  });

  group('live updates', () {
    late StreamController<RealtimeEvent> live;

    setUp(() => live = StreamController<RealtimeEvent>());

    /// A cubit whose poll never wakes by itself: only a live event can end the wait.
    PayCubit liveCubit({Duration giveUpAfter = const Duration(minutes: 2), bool waitForever = true}) {
      final cubit = PayCubit(
        payments,
        'g1',
        wait: (d) async {
          if (waitForever) {
            await Completer<void>().future;
          }
          now = now.add(d);
        },
        now: () => now,
        giveUpAfter: giveUpAfter,
        newKey: () => 'key-${++keys}',
        live: live.stream,
      );
      addTearDown(cubit.close);
      return cubit;
    }

    RealtimeEvent event(String name, String paymentId) =>
        RealtimeEvent('private-user.7', name, {'payment_id': paymentId, 'status': 'paid'});

    test('PaymentConfirmed for this payment ends the wait at once, and the answer still comes from the API', () async {
      payments.sends.add(Ok(pending));
      payments.checks.add(Ok(pending.copyWith(status: PaymentStatus.paid, receipt: 'TDA1B2C3D4')));
      final pay = liveCubit();
      unawaited(pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount));
      await pumpEventQueue();
      expect(pay.state, isA<PayWaiting>());
      expect(payments.checked, 0);

      live.add(event('PaymentConfirmed', 'p1'));
      await pumpEventQueue();

      expect(payments.checked, 1);
      expect(pay.state, isA<PayPaid>());
      expect((pay.state as PayPaid).payment.receipt, 'TDA1B2C3D4');
    });

    test('an event for another payment changes nothing', () async {
      payments.sends.add(Ok(pending));
      final pay = liveCubit();
      unawaited(pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount));
      await pumpEventQueue();

      live
        ..add(event('PaymentConfirmed', 'p-other'))
        ..add(const RealtimeEvent('private-user.7', 'MeetingUpdated', {'payment_id': 'p1'}));
      await pumpEventQueue();

      expect(payments.checked, 0);
      expect(pay.state, isA<PayWaiting>());
    });

    test('after the cubit stopped asking, a live event checks once more', () async {
      payments.sends.add(Ok(pending));
      final pay = liveCubit(giveUpAfter: const Duration(seconds: 6), waitForever: false);
      await pay.pay(target: const PaymentTarget.contribution('s1'), amount: amount);
      expect((pay.state as PayWaiting).slow, isTrue);
      final checkedBefore = payments.checked;

      payments.checks.add(
        Ok(pending.copyWith(status: PaymentStatus.failed, resultDescription: 'Request cancelled by user')),
      );
      live.add(event('PaymentFailed', 'p1'));
      await pumpEventQueue();

      expect(payments.checked, checkedBefore + 1);
      expect(pay.state, isA<PayFailed>());
    });
  });
}
