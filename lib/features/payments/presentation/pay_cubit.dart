import 'dart:async';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'pay_cubit.freezed.dart';

@freezed
sealed class PayState with _$PayState {
  /// Choosing what to pay. [error] is the last refusal, shown once; [sending] while the prompt is being asked for.
  const factory form({@Default(false) bool sending, Failure? error}) = PayForm;

  /// The prompt is on the person's phone. [slow] once [PayCubit.giveUpAfter] has passed with no answer: the screen
  /// then offers "check status" instead of waiting on its own. [checking] while that check runs.
  const factory waiting({required Payment payment, @Default(false) bool slow, @Default(false) bool checking}) =
      PayWaiting;

  const factory paid(Payment payment) = PayPaid;

  /// M-Pesa said no: cancelled, a wrong PIN, not enough money, or the phone couldn't be reached.
  const factory failed(Payment payment) = PayFailed;
}

/// Paying by M-Pesa Express (app SPEC §3, item 3): a contribution, a fine or a loan repayment.
///
/// - One idempotency key per payment the person starts. A send that fails on the way (no signal, a timeout) keeps
///   the key, so pressing "send" again gets the first prompt back from the platform instead of ringing the phone
///   twice. A different target or amount is a different payment, with a new key.
/// - While the prompt is open the cubit asks the platform every [pollEvery]. A live `PaymentConfirmed` or
///   `PaymentFailed` for this payment (from [Realtime.mine]) makes it ask at once; it still trusts only the answer
///   to `GET payments/{id}`, and polling stays as the fallback when the event never comes.
/// - After [giveUpAfter] it stops asking and the screen offers "check status": the person may have walked away from
///   the phone, and the money may still arrive later.
class PayCubit extends Cubit<PayState> {
  new(
    this._repository,
    this.groupId, {
    this.pollEvery = const Duration(seconds: 3),
    this.giveUpAfter = const Duration(minutes: 2),
    Future<void> Function(Duration)? wait,
    DateTime Function()? now,
    String Function()? newKey,
    Stream<RealtimeEvent> live = const Stream.empty(),
  }) : _wait = wait ?? Future<void>.delayed,
       _now = now ?? DateTime.now,
       _newKey = newKey ?? Ulid.generate,
       super(const PayState.form()) {
    _live = live.listen(_onLive);
  }

  final PaymentsRepository _repository;
  final String groupId;
  final Duration pollEvery;
  final Duration giveUpAfter;
  final Future<void> Function(Duration) _wait;
  final DateTime Function() _now;
  final String Function() _newKey;

  /// The key for the payment being sent, and what it was for.
  ({String key, PaymentTarget target, Money amount, String? phone})? _pending;

  /// Bumped whenever the screen stops watching a payment, so a poll already on its way is ignored.
  int _watch = 0;

  late final StreamSubscription<RealtimeEvent> _live;

  /// Completed by a live event for the payment being polled, to end the poll's wait early.
  Completer<void>? _nudge;

  Future<void> pay({required PaymentTarget target, required Money amount, String? phone}) async {
    if (state case PayForm(sending: true)) {
      return;
    }

    final pending = switch (_pending) {
      final p? when p.target == target && p.amount == amount && p.phone == phone => p,
      _ => (key: _newKey(), target: target, amount: amount, phone: phone),
    };
    _pending = pending;
    emit(const PayState.form(sending: true));

    final result = await _repository.requestStk(
      groupId,
      target: target,
      amount: amount,
      idempotencyKey: pending.key,
      phone: phone,
    );
    if (isClosed) {
      return;
    }

    switch (result) {
      case Ok(value: final payment):
        _pending = null;
        _show(payment);
        if (payment.status == PaymentStatus.pending) {
          await _poll(payment);
        }
      // Nothing reached Safaricom, or nobody knows: keep the key, so trying again can't send a second prompt.
      case Err(:final failure) when failure is NetworkFailure || failure is ServerFailure:
        emit(PayState.form(error: failure));
      // Refused (a rule, or Safaricom said no): the next try is a new payment.
      case Err(:final failure):
        _pending = null;
        emit(PayState.form(error: failure));
    }
  }

  /// Asks the platform once more, after the cubit has stopped asking on its own.
  Future<void> checkStatus() async {
    if (state case final PayWaiting waiting when !waiting.checking) {
      emit(waiting.copyWith(checking: true));
      final result = await _repository.payment(groupId, waiting.payment.id);
      if (isClosed || state is! PayWaiting) {
        return;
      }
      switch (result) {
        case Ok(value: final payment) when payment.status != PaymentStatus.pending:
          _show(payment);
        case Ok() || Err():
          emit(waiting.copyWith(slow: true, checking: false));
      }
    }
  }

  /// Stops waiting for this payment and goes back to the form. The prompt can't be taken back from the phone: if the
  /// person already typed their PIN, the money still counts.
  void stopWaiting() {
    _watch++;
    emit(const PayState.form());
  }

  /// A new payment after one ended.
  void startOver() {
    _watch++;
    _pending = null;
    emit(const PayState.form());
  }

  @override
  Future<void> close() async {
    await _live.cancel();
    await super.close();
  }

  void _onLive(RealtimeEvent event) {
    if (event.name != 'PaymentConfirmed' && event.name != 'PaymentFailed') {
      return;
    }
    if (state case PayWaiting(:final payment, :final slow) when payment.id == event.string('payment_id')) {
      if (slow) {
        unawaited(checkStatus());
      } else if (_nudge case final nudge? when !nudge.isCompleted) {
        nudge.complete();
      }
    }
  }

  void _show(Payment payment) => emit(switch (payment.status) {
    PaymentStatus.pending => PayState.waiting(payment: payment),
    PaymentStatus.paid => PayState.paid(payment),
    PaymentStatus.failed => PayState.failed(payment),
  });

  Future<void> _poll(Payment payment) async {
    final watch = ++_watch;
    final started = _now();
    bool watching() => !isClosed && watch == _watch && state is PayWaiting;

    while (watching()) {
      final nudge = _nudge = Completer<void>();
      await Future.any([_wait(pollEvery), nudge.future]);
      _nudge = null;
      if (!watching()) {
        return;
      }

      // A failed check (no signal for a moment) just waits for the next one.
      if (await _repository.payment(groupId, payment.id) case Ok(value: final latest)
          when latest.status != PaymentStatus.pending) {
        if (watching()) {
          _show(latest);
        }
        return;
      }

      if (_now().difference(started) >= giveUpAfter) {
        if (watching()) {
          emit(PayState.waiting(payment: payment, slow: true));
        }
        return;
      }
    }
  }
}
