import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/settings/domain/account.dart';
import 'package:dio/dio.dart';

/// [AccountRepository] over `me/notification-preferences`, `me/locale`, `devices` and `DELETE me`.
final class ApiAccountRepository implements AccountRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<NotificationChoices>> notificationChoices() => guard(
    () async => choicesFromJson(dataOf<Map<String, dynamic>>(await _dio.get<Object?>('me/notification-preferences'))),
  );

  @override
  Future<Result<NotificationChoices>> saveNotificationChoices(NotificationChoices choices) => guard(() async {
    final response = await _dio.put<Object?>('me/notification-preferences', data: {'preferences': choices});
    return choicesFromJson(dataOf<Map<String, dynamic>>(response));
  });

  @override
  Future<Result<List<SignedInDevice>>> devices() => guard(() async {
    final response = await _dio.get<Object?>('devices');
    return [
      for (final d in dataOf<List<Object?>>(response))
        switch (d) {
          final Map<String, dynamic> json => SignedInDevice(
            id: json['id'] as int,
            name: json['name'] as String,
            platform: json['platform'] as String?,
            current: json['current'] == true,
            pushEnabled: json['push_enabled'] == true,
            lastUsedAt: switch (json['last_used_at']) {
              final String at => DateTime.parse(at),
              _ => null,
            },
          ),
          _ => throw const FormatException('Bad device'),
        },
    ];
  });

  @override
  Future<Result<void>> signOut(SignedInDevice device) => guard(() async {
    await _dio.delete<Object?>('devices/${device.id}');
  });

  @override
  Future<Result<void>> saveLanguage(String languageCode) => guard(() async {
    await _dio.put<Object?>('me/locale', data: {'locale': languageCode});
  });

  @override
  Future<Result<void>> closeAccount(String code) => guard(() async {
    await _dio.delete<Object?>('me', data: {'code': code});
  });

  static NotificationChoices choicesFromJson(Map<String, dynamic> json) => {
    for (final MapEntry(:key, :value) in json.entries)
      if (value is Map<String, dynamic>) key: {for (final c in value.entries) c.key: c.value == true},
  };
}

/// The demo's settings: the platform's defaults for a member with the app and a phone number, and two phones.
final class FakeAccountRepository extends FakeRepository implements AccountRepository {
  new({super.latency});

  NotificationChoices _choices = {
    'payment_confirmed': {'push': true, 'sms': true},
    'contribution_reminder': {'push': true, 'sms': true},
    'approval_needed': {'push': true},
    'fine_charged': {'push': true, 'sms': false},
    'meeting_scheduled': {'push': true, 'sms': true},
    'guarantee_called': {'push': true, 'sms': true},
    'monthly_note': {'push': true},
  };
  final _devices = [
    const SignedInDevice(id: 2, name: 'This phone', platform: 'android', current: true, pushEnabled: true),
    const SignedInDevice(id: 1, name: 'Tecno Spark', platform: 'android', current: false, pushEnabled: true),
  ];

  @override
  Future<Result<NotificationChoices>> notificationChoices() => respond(() => Ok(_choices));

  @override
  Future<Result<NotificationChoices>> saveNotificationChoices(NotificationChoices choices) => respond(() {
    _choices = {
      for (final MapEntry(:key, :value) in _choices.entries) key: {...value, ...?choices[key]},
    };
    return Ok(_choices);
  });

  @override
  Future<Result<List<SignedInDevice>>> devices() => respond(() => Ok(List.unmodifiable(_devices)));

  @override
  Future<Result<void>> signOut(SignedInDevice device) => respond(() {
    _devices.removeWhere((d) => d.id == device.id);
    return const Ok(null);
  });

  /// The demo has no platform to tell.
  @override
  Future<Result<void>> saveLanguage(String languageCode) => respond(() => const Ok(null));

  /// The demo's sign-in code confirms; nothing is really closed, so signing in again brings the demo back.
  @override
  Future<Result<void>> closeAccount(String code) => respond(
    () => code == DemoData.otp
        ? const Ok(null)
        : const Err(
            RejectedFailure(
              code: 'validation_failed',
              message: 'That code is wrong or has expired.',
              fieldErrors: {
                'code': ['That code is wrong or has expired.'],
              },
            ),
          ),
  );
}
