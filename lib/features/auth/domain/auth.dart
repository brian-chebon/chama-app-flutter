import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'auth.freezed.dart';

/// A person who can sign in. [phone] is null for people without one, such as everyone in the demo (the platform's
/// demo data has no phone numbers either).
@freezed
abstract class User with _$User {
  const factory({required int id, required String name, required String locale, String? phone, String? email}) = _User;
}

/// The answer to an OTP request. The platform gives the same answer whether or not the number belongs to anyone, so it
/// can't be used to find out who is a member.
@freezed
abstract class OtpRequested with _$OtpRequested {
  const factory({required String message, required Duration expiresIn}) = _OtpRequested;
}

/// A signed-in session: the bearer token and who it belongs to. The token goes to secure storage (CLAUDE.md rule 3).
@freezed
abstract class Session with _$Session {
  const factory({required String token, required DateTime expiresAt, required User user}) = _Session;
}

/// Sign-in by phone and one-time code (SPEC §3.1, platform `auth/otp/*`).
abstract interface class AuthRepository {
  /// Asks for a code by SMS. [phone] may be in any Kenyan form: `0712 345 678`, `712345678`, `254…` or `+254…`.
  Future<Result<OtpRequested>> requestOtp(String phone);

  /// Exchanges the code for a session. A wrong, expired or used code is a `RejectedFailure` on the `code` field.
  Future<Result<Session>> verifyOtp({required String phone, required String code});
}
