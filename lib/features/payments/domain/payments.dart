import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'payments.freezed.dart';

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
    required String scheduleId,
    required String scheduleName,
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

/// Paying a contribution by M-Pesa Express (platform `POST payments/stk`, `GET payments/{id}`).
abstract interface class PaymentsRepository {
  /// Sends the prompt to [phone] (the person's own number when null).
  ///
  /// [idempotencyKey] is made once per payment the person starts: a retry with the same key, after a dropped
  /// connection, gets the first payment back instead of ringing the phone again.
  Future<Result<Payment>> requestStk(
    String groupId, {
    required String scheduleId,
    required Money amount,
    required String idempotencyKey,
    String? phone,
  });

  Future<Result<Payment>> payment(String groupId, String paymentId);
}
