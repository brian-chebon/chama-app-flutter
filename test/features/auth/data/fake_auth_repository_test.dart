import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  late FakeAuthRepository repository;

  setUp(() => repository = FakeAuthRepository(demo, latency: Duration.zero));

  test('sends a code to any number, with the platform answer', () async {
    final result = await repository.requestOtp('0700 000 000');

    expect(result, isA<Ok<OtpRequested>>().having((ok) => ok.value.expiresIn, 'expiresIn', const Duration(minutes: 5)));
  });

  test("signs in as the demo user with the demo's code", () async {
    final result = await repository.verifyOtp(phone: '0700 000 000', code: DemoData.otp);

    final session = (result as Ok<Session>).value;
    expect(session.user, demo.user);
    expect(session.expiresAt.isAfter(demo.today), isTrue);
  });

  test('refuses another code on the code field, as the platform does', () async {
    final result = await repository.verifyOtp(phone: '0700 000 000', code: '000000');

    final failure = (result as Err<Session>).failure as RejectedFailure;
    expect(failure.code, 'validation_failed');
    expect(failure.fieldErrors.keys, ['code']);
  });

  test('fails with the failure it is given, even with the right code', () async {
    repository.failure = const NetworkFailure();

    final result = await repository.verifyOtp(phone: '0700 000 000', code: DemoData.otp);

    expect(result, isA<Err<Session>>().having((e) => e.failure, 'failure', isA<NetworkFailure>()));
  });

  test('signs out', () async {
    expect(await repository.signOut(), isA<Ok<void>>());
  });
}
