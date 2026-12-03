import 'package:chama_ledger/features/auth/data/auth_dtos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_annotation/json_annotation.dart';

import '../../../helpers/api_fixtures.dart';

void main() {
  test('reads the OTP request answer', () {
    final requested = OtpRequestedDto.fromJson(apiObject('auth.otp.request')).toDomain();

    expect(requested.message, 'If this number belongs to a member, a code is on its way.');
    expect(requested.expiresIn, const Duration(minutes: 5));
  });

  test('reads the session and its user', () {
    final session = SessionDto.fromJson(apiObject('auth.otp.verify')).toDomain();

    expect(session.token, startsWith('7|'));
    expect(session.expiresAt, DateTime.utc(2026, 5, 10, 6));
    expect(session.user.name, 'Neema Mfano');
    expect(session.user.locale, 'en');
  });

  test('reads a user without a phone or email', () {
    final json = apiObject('auth.otp.verify');
    (json['user'] as Map<String, dynamic>)
      ..['phone'] = null
      ..['email'] = null;

    final user = SessionDto.fromJson(json).toDomain().user;

    expect(user.phone, isNull);
    expect(user.email, isNull);
  });

  test('writes a session in the shape it reads', () {
    final session = SessionDto.fromJson(apiObject('auth.otp.verify')).toDomain();

    expect(SessionDto.fromJson(SessionDto.fromDomain(session).toJson()).toDomain(), session);
  });

  test('names the field when the response has the wrong shape', () {
    final json = apiObject('auth.otp.request')..remove('expires_in');

    expect(
      () => OtpRequestedDto.fromJson(json),
      throwsA(isA<CheckedFromJsonException>().having((e) => e.key, 'key', 'expires_in')),
    );
  });
}
