import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/local_clock.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:dio/dio.dart';

/// [PaymentsRepository] over the platform's payments API.
final class ApiPaymentsRepository implements PaymentsRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<Payment>> requestStk(
    String groupId, {
    required PaymentTarget target,
    required Money amount,
    required String idempotencyKey,
    String? phone,
  }) => guard(() async {
    final response = await _dio.post<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/payments/stk',
      data: {target.purpose.field: target.id, 'amount_minor': amount.minor, 'phone': ?phone},
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return paymentFromJson(dataOf<Map<String, dynamic>>(response));
  });

  @override
  Future<Result<Payment>> payment(String groupId, String paymentId) => guard(() async {
    final response = await _dio.get<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/payments/${Uri.encodeComponent(paymentId)}',
    );
    return paymentFromJson(dataOf<Map<String, dynamic>>(response));
  });

  /// A payment as the platform documents it.
  static Payment paymentFromJson(Map<String, dynamic> json) {
    final target = json['for'] as Map<String, dynamic>;
    return Payment(
      id: json['id'] as String,
      status: PaymentStatus.fromJson(json['status'] as String),
      amount: Money.fromJson(json['amount']),
      paidAmount: json['paid_amount'] == null ? null : Money.fromJson(json['paid_amount']),
      target: PaymentTarget.fromJson(target),
      targetName: target['name'] as String,
      phone: json['phone'] as String,
      requestedAt: DateTime.parse(json['requested_at'] as String),
      receipt: json['mpesa_receipt'] as String?,
      resultDescription: (json['result'] as Map<String, dynamic>?)?['description'] as String?,
    );
  }
}

/// The demo's M-Pesa: the "phone" answers after [answerAfter]. [names] gives a fine or loan its words, as the platform
/// would; a contribution takes its schedule's name from the demo data. Amounts over KES 70,000 fail, as a demo M-Pesa
/// balance would, so the demo can show both endings. A repeated key gets the first payment back, as on the platform.
final class FakePaymentsRepository extends FakeRepository implements PaymentsRepository {
  new(
    this._demo, {
    this._clock = const LocalClock(),
    this.answerAfter = const Duration(seconds: 4),
    this.names = const {},
    super.latency,
  });

  final DemoData _demo;

  /// Real time even in the demo, whose history ends on a fixed day: the "phone" has to answer a few seconds later.
  final LocalClock _clock;

  /// How long the demo "person" takes to type their PIN.
  final Duration answerAfter;

  /// What a fine or loan is called, by its id.
  final Map<String, String> names;

  /// The most the demo's M-Pesa account can pay.
  static const balance = Money.ofMinor(7000000);

  final _byKey = <String, Payment>{};

  @override
  Future<Result<Payment>> requestStk(
    String groupId, {
    required PaymentTarget target,
    required Money amount,
    required String idempotencyKey,
    String? phone,
  }) => respond(() {
    final payment = _byKey.putIfAbsent(
      idempotencyKey,
      () => Payment(
        id: 'demo-pay-${_byKey.length + 1}',
        status: PaymentStatus.pending,
        amount: amount,
        target: target,
        targetName: switch (target.purpose) {
          PaymentPurpose.contribution =>
            _demo.summary(groupId)?.contributions.where((c) => c.scheduleId == target.id).firstOrNull?.scheduleName ??
                target.id,
          PaymentPurpose.fine => names[target.id] ?? 'Fine',
          PaymentPurpose.loan => names[target.id] ?? 'Loan repayment',
        },
        phone: '+2547XXXXXXXX',
        requestedAt: _clock.now(),
      ),
    );
    return Ok(_settled(payment));
  });

  @override
  Future<Result<Payment>> payment(String groupId, String paymentId) =>
      respond(() => found(_byKey.values.where((p) => p.id == paymentId).map(_settled).firstOrNull));

  Payment _settled(Payment payment) {
    if (payment.status != PaymentStatus.pending || _clock.now().difference(payment.requestedAt) < answerAfter) {
      return payment;
    }
    return payment.amount > balance
        ? payment.copyWith(
            status: PaymentStatus.failed,
            resultDescription: 'The balance is insufficient for the transaction.',
          )
        : payment.copyWith(
            status: PaymentStatus.paid,
            paidAmount: payment.amount,
            // Fictional, in M-Pesa's shape: ten capitals and digits.
            receipt: 'TLDEMO${payment.id.split('-').last.padLeft(4, '0')}',
            resultDescription: 'The service request is processed successfully.',
          );
  }
}
