import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/payments/data/payments_repositories.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

// Contract tests: the platform's documented payment responses (test/fixtures/api/, copied from
// chama-platform-laravel) parsed by the app, and the request the app sends.
void main() {
  late FakeHttpAdapter http;
  late ApiPaymentsRepository payments;
  const group = '01je6q4m2z0000000000000001';

  setUp(() {
    http = FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http;
    payments = ApiPaymentsRepository(dio);
  });

  T ok<T>(Result<T> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => throw StateError('$failure'),
  };

  test('asks for the prompt with the idempotency key, and reads the pending payment', () async {
    http.replyFixture(202, 'payments.stk');

    final payment = ok(
      await payments.requestStk(
        group,
        target: const PaymentTarget.contribution('01je6q4m2z0000000000000018'),
        amount: const Money.ofMinor(100000),
        idempotencyKey: '01JE6Q4M2Z0000000000000950',
      ),
    );

    final request = http.requests.single;
    expect(request.method, 'POST');
    expect(request.path, 'groups/$group/payments/stk');
    expect(request.headers['Idempotency-Key'], '01JE6Q4M2Z0000000000000950');
    // No phone: the platform prompts the person's own number.
    expect(request.data, {'schedule_id': '01je6q4m2z0000000000000018', 'amount_minor': 100000});
    expect(payment.status, PaymentStatus.pending);
    expect(payment.amount, const Money.ofMinor(100000));
    expect(payment.target, const PaymentTarget.contribution('01je6q4m2z0000000000000018'));
    expect(payment.targetName, 'Monthly savings');
    expect(payment.receipt, isNull);
  });

  test('sends another phone when one is given', () async {
    http.replyFixture(202, 'payments.stk');

    await payments.requestStk(
      group,
      target: const PaymentTarget.contribution('s'),
      amount: const Money.ofMinor(50000),
      idempotencyKey: 'key-12345678',
      phone: '0712 345 678',
    );

    expect((http.requests.single.data as Map<String, Object?>)['phone'], '0712 345 678');
  });

  test('names a fine or a loan instead of a schedule', () async {
    http
      ..replyFixture(202, 'payments.stk')
      ..replyFixture(202, 'payments.stk');

    await payments.requestStk(
      group,
      target: const PaymentTarget.fine('01je6q4m2z00000000000000f1'),
      amount: const Money.ofMinor(20000),
      idempotencyKey: 'key-12345678',
    );
    await payments.requestStk(
      group,
      target: const PaymentTarget.loan('01je6q4m2z00000000000000l1'),
      amount: const Money.ofMinor(50000),
      idempotencyKey: 'key-87654321',
    );

    expect(http.requests.map((r) => r.data), [
      {'fine_id': '01je6q4m2z00000000000000f1', 'amount_minor': 20000},
      {'loan_id': '01je6q4m2z00000000000000l1', 'amount_minor': 50000},
    ]);
  });

  test('reads what a payment is for', () {
    final payment = ApiPaymentsRepository.paymentFromJson({
      'id': 'p1',
      'status': 'pending',
      'amount': {'minor': 20000, 'currency': 'KES', 'formatted': 'KES 200.00'},
      'paid_amount': null,
      'for': {'type': 'fine', 'id': 'f1', 'name': 'Fine: Late to the meeting'},
      'schedule': null,
      'phone': '+2547XXXXXXXX',
      'mpesa_receipt': null,
      'result': null,
      'requested_at': '2026-04-10T06:00:00+00:00',
    });

    expect(payment.target, const PaymentTarget.fine('f1'));
    expect(payment.targetName, 'Fine: Late to the meeting');
  });

  test("reads a paid payment with its receipt and Safaricom's words", () async {
    http.replyFixture(200, 'payments.show');

    final payment = ok(await payments.payment(group, '01je6q4m2z0000000000000047'));

    expect(http.requests.single.path, 'groups/$group/payments/01je6q4m2z0000000000000047');
    expect(payment.status, PaymentStatus.paid);
    expect(payment.paidAmount, const Money.ofMinor(100000));
    expect(payment.receipt, 'TDA1B2C3D4');
    expect(payment.resultDescription, 'The service request is processed successfully.');
    expect(payment.requestedAt, DateTime.utc(2026, 4, 10, 6));
  });

  test('turns a reused key into a rejection the cubit can tell apart', () async {
    http.replyProblem(422, {
      'title': 'This key was used for a different request.',
      'status': 422,
      'detail': 'This Idempotency-Key was already used for a different payment. Send a new key.',
      'code': 'idempotency_conflict',
    });

    final result = await payments.requestStk(
      group,
      target: const PaymentTarget.contribution('s'),
      amount: const Money.ofMinor(100),
      idempotencyKey: 'key-12345678',
    );

    expect(result, isA<Err<Payment>>().having((e) => e.failure, 'failure', isA<RejectedFailure>()));
    expect(((result as Err<Payment>).failure as RejectedFailure).code, 'idempotency_conflict');
  });
}
