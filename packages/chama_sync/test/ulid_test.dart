import 'dart:math';

import 'package:chama_sync/chama_sync.dart';
import 'package:test/test.dart';

void main() {
  test('is 26 Crockford base32 characters', () {
    final id = Ulid.generate();

    expect(id, hasLength(26));
    expect(Ulid.isValid(id), isTrue);
    expect(id, isNot(contains(RegExp('[ILOU]'))));
  });

  test('encodes the time so IDs sort by creation', () {
    final earlier = Ulid.generate(time: DateTime.utc(2026, 12, 1, 9), random: Random(1));
    final later = Ulid.generate(time: DateTime.utc(2026, 12, 1, 9, 0, 0, 1), random: Random(1));

    expect(earlier.compareTo(later), lessThan(0));
    expect(Ulid.timeOf(earlier), DateTime.utc(2026, 12, 1, 9));
  });

  test('matches the spec for a known time', () {
    // 1469918176385 ms is 01ARYZ6S41 in the ULID spec's example.
    final id = Ulid.generate(time: DateTime.fromMillisecondsSinceEpoch(1469918176385, isUtc: true));

    expect(id.substring(0, 10), '01ARYZ6S41');
  });

  test('rejects malformed values', () {
    expect(Ulid.isValid('01ARYZ6S41TSV4RRFFQ69G5FA'), isFalse);
    expect(Ulid.isValid('81ARYZ6S41TSV4RRFFQ69G5FAV'), isFalse);
    expect(Ulid.isValid('01ARYZ6S41TSV4RRFFQ69G5FAI'), isFalse);
    expect(() => Ulid.timeOf('nope'), throwsFormatException);
  });

  test('does not repeat across many IDs', () {
    final ids = {for (var i = 0; i < 10000; i++) Ulid.generate()};

    expect(ids, hasLength(10000));
  });
}
