import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';

/// Sign-in for the demo and tests: any number gets a "code", and [DemoData.otp] signs in as the demo user.
///
/// The messages are the platform's own (`auth.otp.request.json`, `errors.validation.json`).
final class FakeAuthRepository extends FakeRepository implements AuthRepository {
  new(this._data, {super.latency});

  final DemoData _data;

  @override
  Future<Result<OtpRequested>> requestOtp(String phone) => respond(
    () => const Ok(
      OtpRequested(
        message: 'If this number belongs to a member, a code is on its way.',
        expiresIn: Duration(minutes: 5),
      ),
    ),
  );

  @override
  Future<Result<Session>> verifyOtp({required String phone, required String code}) => respond(
    () => code == DemoData.otp
        ? Ok(Session(token: 'demo-token', expiresAt: _data.today.add(const Duration(days: 30)), user: _data.user))
        : const Err(
            RejectedFailure(
              code: 'validation_failed',
              message: _wrongCode,
              fieldErrors: {
                'code': [_wrongCode],
              },
            ),
          ),
  );

  @override
  Future<Result<void>> signOut() => respond(() => const Ok<void>(null));

  static const _wrongCode = 'That code is wrong or has expired. Ask for a new one.';
}
