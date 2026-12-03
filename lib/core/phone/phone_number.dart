import 'package:flutter/foundation.dart';

/// A phone number in E.164 (`+254712345678`), read the way the platform reads it (platform `PhoneNumber`), so the app
/// never sends a number the server would refuse, nor refuses one it would take.
///
/// Kenyan numbers may be typed as `0712 345 678`, `712345678`, `254712345678` or `+254712345678`; other countries need
/// their `+` or `00` prefix.
@immutable
final class PhoneNumber {
  const new _(this.e164);

  /// The number in [input], or null when it isn't one.
  static PhoneNumber? tryParse(String input) {
    var value = input.trim().replaceAll(RegExp(r'[\s().\-]'), '');
    if (value.startsWith('00')) {
      value = '+${value.substring(2)}';
    }

    final international = switch (value) {
      _ when value.startsWith('+') => value.substring(1),
      _ when RegExp(r'^0[17]\d{8}$').hasMatch(value) => '$_kenya${value.substring(1)}',
      _ when RegExp(r'^[17]\d{8}$').hasMatch(value) => '$_kenya$value',
      _ when RegExp(r'^254[17]\d{8}$').hasMatch(value) => value,
      _ => null,
    };
    if (international == null || !RegExp(r'^[1-9]\d{7,14}$').hasMatch(international)) {
      return null;
    }
    // Kenyan mobile numbers are 254 and 9 digits starting with 7 or 1 (Safaricom, Airtel, Telkom).
    if (international.startsWith(_kenya) && !RegExp(r'^254[17]\d{8}$').hasMatch(international)) {
      return null;
    }

    return PhoneNumber._('+$international');
  }

  static const _kenya = '254';

  /// The number as the platform stores it, such as `+254712345678`.
  final String e164;

  /// `+2547•••••678`: enough for people to recognise their own number (CLAUDE.md rule 7). The same as the platform's.
  String get masked =>
      '${e164.substring(0, 5)}${'•' * (e164.length - 8).clamp(0, e164.length)}${e164.substring(e164.length - 3)}';

  @override
  bool operator ==(Object other) => other is PhoneNumber && other.e164 == e164;

  @override
  int get hashCode => e164.hashCode;

  /// The masked form, so a number printed by accident (a log, an assertion) doesn't leak.
  @override
  String toString() => masked;
}
