import 'dart:math';

/// Generates ULIDs: 26-character, time-ordered, URL-safe IDs (https://github.com/ulid/spec).
///
/// The first 10 characters encode the millisecond timestamp and the last 16 are random, so IDs sort by creation time and
/// can be created offline without clashing. The platform uses the same format for its primary keys.
abstract final class Ulid {
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static final _pattern = RegExp(r'^[0-7][0-9A-HJKMNP-TV-Z]{25}$');

  /// A new ULID for [time] (default: now), using [random] (default: a secure generator).
  static String generate({DateTime? time, Random? random}) {
    final rng = random ?? Random.secure();
    var millis = (time ?? DateTime.now()).millisecondsSinceEpoch;
    if (millis < 0 || millis > 0xFFFFFFFFFFFF) {
      throw ArgumentError.value(time, 'time', 'must fit in 48 bits of milliseconds');
    }

    final chars = List<String>.filled(26, '0');
    for (var i = 9; i >= 0; i--) {
      chars[i] = _alphabet[millis % 32];
      millis ~/= 32;
    }
    for (var i = 10; i < 26; i++) {
      chars[i] = _alphabet[rng.nextInt(32)];
    }

    return chars.join();
  }

  /// Whether [value] is a well-formed ULID.
  static bool isValid(String value) => _pattern.hasMatch(value);

  /// The creation time encoded in a ULID, in UTC.
  static DateTime timeOf(String ulid) {
    if (!isValid(ulid)) {
      throw FormatException('Not a ULID', ulid);
    }

    var millis = 0;
    for (var i = 0; i < 10; i++) {
      millis = millis * 32 + _alphabet.indexOf(ulid[i]);
    }

    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  }
}
