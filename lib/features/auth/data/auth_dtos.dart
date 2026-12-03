import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:json_annotation/json_annotation.dart';

part 'auth_dtos.g.dart';

/// The `data` of `POST auth/otp/request`.
@JsonSerializable(createToJson: false)
class OtpRequestedDto {
  const new({required this.message, required this.expiresIn});

  factory fromJson(Map<String, dynamic> json) => _$OtpRequestedDtoFromJson(json);

  final String message;

  /// Seconds.
  final int expiresIn;

  OtpRequested toDomain() => OtpRequested(
    message: message,
    expiresIn: Duration(seconds: expiresIn),
  );
}

/// The `data` of `POST auth/otp/verify`. The session store keeps it in the same shape.
@JsonSerializable()
class SessionDto {
  const new({required this.token, required this.expiresAt, required this.user});

  factory fromJson(Map<String, dynamic> json) => _$SessionDtoFromJson(json);

  factory fromDomain(Session session) =>
      SessionDto(token: session.token, expiresAt: session.expiresAt, user: UserDto.fromDomain(session.user));

  final String token;
  final DateTime expiresAt;
  final UserDto user;

  Map<String, dynamic> toJson() => _$SessionDtoToJson(this);

  Session toDomain() => Session(token: token, expiresAt: expiresAt, user: user.toDomain());
}

@JsonSerializable()
class UserDto {
  const new({required this.id, required this.name, required this.locale, this.phone, this.email});

  factory fromJson(Map<String, dynamic> json) => _$UserDtoFromJson(json);

  factory fromDomain(User user) =>
      UserDto(id: user.id, name: user.name, locale: user.locale, phone: user.phone, email: user.email);

  final int id;
  final String name;
  final String locale;
  final String? phone;
  final String? email;

  Map<String, dynamic> toJson() => _$UserDtoToJson(this);

  User toDomain() => User(id: id, name: name, locale: locale, phone: phone, email: email);
}
