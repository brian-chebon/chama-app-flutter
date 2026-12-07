import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'payments.freezed.dart';

/// What an M-Pesa prompt pays (platform SPEC §10): a contribution to a schedule, one of the person's fines, or a
/// repayment on their loan.
enum PaymentPurpose {
  contribution,
  fine,
  loan;

  static PaymentPurpose fromJson(String value) => switch (value) {
    'fine' => fine,
    'loan' => loan,
    _ => contribution,
  };

  /// The body field that names it in `POST payments/stk`.
  String get field => switch (this) {
    contribution => 'schedule_id',
    fine => 'fine_id',
    loan => 'loan_id',
  };
}

/// The schedule, fine or loan a payment is for.
@immutable
final class PaymentTarget {
  const new contribution(this.id) : purpose = PaymentPurpose.contribution;
  const new fine(this.id) : purpose = PaymentPurpose.fine;
  const new loan(this.id) : purpose = PaymentPurpose.loan;
  const new _(this.purpose, this.id);

  factory fromJson(Map<String, dynamic> json) =>
      PaymentTarget._(PaymentPurpose.fromJson(json['type'] as String), json['id'] as String);

  final PaymentPurpose purpose;
  final String id;

  @override
  bool operator ==(Object other) => other is PaymentTarget && other.purpose == purpose && other.id == id;

  @override
  int get hashCode => Object.hash(purpose, id);

  @override
  String toString() => 'PaymentTarget(${purpose.name}, $id)';
}

/// Where an M-Pesa prompt stands. Pending until Safaricom answers; paid is final (platform SPEC §10).
enum PaymentStatus {
  pending,
  paid,
  failed;

  static PaymentStatus fromJson(String value) => switch (value) {
    'paid' => paid,
    'failed' => failed,
    _ => pending,
  };
}

/// One "pay with M-Pesa": the prompt sent to a phone and how it ended (app SPEC §3, item 3).
@freezed
abstract class Payment with _$Payment {
  const factory({
    required String id,
    required PaymentStatus status,
    required Money amount,
    required PaymentTarget target,

    /// What it pays, in the platform's words: the schedule's name, "Fine: reason" or "Loan repayment".
    required String targetName,
    required String phone,
    required DateTime requestedAt,

    /// What Safaricom reported, when it differs from what was asked for.
    Money? paidAmount,

    /// M-Pesa's receipt. A payment settled by a status query has none until the platform's reconciliation finds it.
    String? receipt,

    /// Safaricom's words for how it ended, such as "Request cancelled by user".
    String? resultDescription,
  }) = _Payment;
}

/// Paying by M-Pesa Express (platform `POST payments/stk`, `GET payments/{id}`).
abstract interface class PaymentsRepository {
  /// Sends the prompt for [target] to [phone] (the person's own number when null).
  ///
  /// [idempotencyKey] is made once per payment the person starts: a retry with the same key, after a dropped
  /// connection, gets the first payment back instead of ringing the phone again.
  Future<Result<Payment>> requestStk(
    String groupId, {
    required PaymentTarget target,
    required Money amount,
    required String idempotencyKey,
    String? phone,
  });

  Future<Result<Payment>> payment(String groupId, String paymentId);
}
