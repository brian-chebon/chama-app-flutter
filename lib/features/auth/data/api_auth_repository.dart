import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/data/auth_dtos.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:dio/dio.dart';

/// [AuthRepository] against the platform's `auth/*` endpoints (platform SPEC §13).
///
/// It only talks to the API. Keeping the session after [verifyOtp], and forgetting it after [signOut], is the auth
/// feature's job through its `SessionStore`.
final class ApiAuthRepository implements AuthRepository {
  /// [deviceName] is what the person sees in their device list on the web; [platform] is `android`, `ios` or `web`.
  new(this._dio, {required this.deviceName, this.platform});

  final Dio _dio;
  final String deviceName;
  final String? platform;

  @override
  Future<Result<OtpRequested>> requestOtp(String phone) => guard(() async {
    final response = await _dio.post<Object?>('auth/otp/request', data: {'phone': phone});
    return OtpRequestedDto.fromJson(dataOf<Map<String, dynamic>>(response)).toDomain();
  });

  @override
  Future<Result<Session>> verifyOtp({required String phone, required String code}) => guard(() async {
    final response = await _dio.post<Object?>(
      'auth/otp/verify',
      data: {'phone': phone, 'code': code, 'device_name': deviceName, 'platform': ?platform},
    );
    return SessionDto.fromJson(dataOf<Map<String, dynamic>>(response)).toDomain();
  });

  @override
  Future<Result<void>> signOut() => guard(() async {
    await _dio.post<Object?>('auth/logout');
  });
}
