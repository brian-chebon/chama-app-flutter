import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

/// An amount of Kenyan shillings, held as integer cents (CLAUDE.md rule 1).
///
/// It never uses a `double`. Rates and multipliers round to cents HALF_UP, exactly as the platform does (platform
/// SPEC §5), so the app and the server always agree to the cent.
@immutable
final class Money implements Comparable<Money> {
  /// An amount of [minor] cents.
  const new ofMinor(this.minor);

  /// Parses "1234.5", "1,234.50" or "KES 1,234.50", with the currency in any case ("kes 500"), as the platform's forms
  /// accept. More than two decimal places is an error, not a rounding.
  factory parse(String input) {
    final clean = input.trim().toUpperCase().replaceAll(currency, '').replaceAll(',', '').replaceAll(' ', '');
    if (!_amount.hasMatch(clean)) {
      throw FormatException('Not a shilling amount', input);
    }

    final negative = clean.startsWith('-');
    final parts = (negative ? clean.substring(1) : clean).split('.');
    final cents = int.parse(parts[0]) * 100 + (parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0);

    return Money.ofMinor(negative ? -cents : cents);
  }

  /// Reads either integer cents or the platform's `{"minor": …, "currency": "KES", …}` object.
  factory fromJson(Object? json) => switch (json) {
    final int cents => Money.ofMinor(cents),
    {'minor': final int cents} => Money.ofMinor(cents),
    _ => throw FormatException('Not a money value', json),
  };

  /// Zero shillings.
  static const zero = Money.ofMinor(0);

  /// The currency code shown with every amount.
  static const currency = 'KES';

  static final _amount = RegExp(r'^-?\d+(\.\d{1,2})?$');

  /// The amount in cents.
  final int minor;

  /// The platform's JSON shape. The formatted string is always English, whatever the device locale.
  Map<String, Object> toJson() => {'minor': minor, 'currency': currency, 'formatted': format(locale: 'en')};

  /// Adds [other].
  Money operator +(Money other) => Money.ofMinor(minor + other.minor);

  /// Subtracts [other].
  Money operator -(Money other) => Money.ofMinor(minor - other.minor);

  /// The negated amount.
  Money operator -() => Money.ofMinor(-minor);

  /// Multiplies by a whole number.
  Money times(int factor) => Money.ofMinor(minor * factor);

  /// Applies a rate in basis points (1000 bp = 10.00%), rounding HALF_UP (halves away from zero).
  Money basisPoints(int bp) => Money.ofMinor(roundHalfUp(BigInt.from(minor) * BigInt.from(bp), BigInt.from(10000)));

  /// Splits into [parts] amounts: each gets the floor of an even share, and the last takes the remainder.
  ///
  /// This is the loan schedule rule (platform SPEC §7).
  List<Money> splitEvenly(int parts) {
    if (parts < 1) {
      throw ArgumentError.value(parts, 'parts', 'must be at least 1');
    }
    if (minor < 0) {
      throw StateError('Cannot split a negative amount.');
    }

    final share = minor ~/ parts;
    return [for (var i = 0; i < parts - 1; i++) Money.ofMinor(share), Money.ofMinor(minor - share * (parts - 1))];
  }

  /// Whether the amount is exactly zero.
  bool get isZero => minor == 0;

  /// Whether the amount is above zero.
  bool get isPositive => minor > 0;

  /// Whether the amount is below zero.
  bool get isNegative => minor < 0;

  /// The absolute amount.
  Money get abs => isNegative ? -this : this;

  /// Whether this is more than [other].
  bool operator >(Money other) => minor > other.minor;

  /// Whether this is less than [other].
  bool operator <(Money other) => minor < other.minor;

  /// Whether this is at least [other].
  bool operator >=(Money other) => minor >= other.minor;

  /// Whether this is at most [other].
  bool operator <=(Money other) => minor <= other.minor;

  @override
  int compareTo(Money other) => minor.compareTo(other.minor);

  /// "1234.50", with no currency or grouping, for form fields.
  String toDecimalString() {
    final sign = minor < 0 ? '-' : '';
    final cents = minor.abs();
    return '$sign${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';
  }

  /// "KES 1,234.50", or "-KES 1,234.50", with the digit grouping, decimal mark and minus sign of [locale] (default: the
  /// current locale) from intl (CLAUDE.md rule 1). English and Kiswahili both give "KES 1,234.50", as the platform does.
  ///
  /// It stays exact: intl formats the whole shillings as an integer and the cents are appended, so no `double` is
  /// involved at any size.
  String format({String? locale}) {
    final number = NumberFormat.decimalPattern(locale);
    final symbols = number.symbols;
    final cents = minor.abs();
    final fraction = (cents % 100).toString().padLeft(2, '0');

    return '${minor < 0 ? symbols.MINUS_SIGN : ''}$currency ${number.format(cents ~/ 100)}${symbols.DECIMAL_SEP}$fraction';
  }

  @override
  bool operator ==(Object other) => other is Money && other.minor == minor;

  @override
  int get hashCode => minor.hashCode;

  @override
  String toString() => format();
}

/// [numerator] / [denominator] rounded to the nearest integer, halves away from zero. [denominator] must be positive.
int roundHalfUp(BigInt numerator, BigInt denominator) {
  if (denominator <= BigInt.zero) {
    throw ArgumentError.value(denominator, 'denominator', 'must be positive');
  }

  final magnitude = (numerator.abs() * BigInt.two + denominator) ~/ (denominator * BigInt.two);
  final result = numerator.isNegative ? -magnitude : magnitude;
  if (!result.isValidInt) {
    throw StateError('Amount is outside the 64-bit range.');
  }

  return result.toInt();
}
