import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _arbDir = 'lib/core/l10n/arb';

Map<String, Object?> _read(File file) => jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

Set<String> _messageKeys(Map<String, Object?> arb) => arb.keys.where((key) => !key.startsWith('@')).toSet();

/// The placeholder names English declares for [key], such as `amount` for "Pay {amount}".
Iterable<String> _placeholders(Map<String, Object?> english, String key) {
  final metadata = english['@$key'] as Map<String, Object?>?;
  final placeholders = metadata?['placeholders'] as Map<String, Object?>?;
  return placeholders?.keys ?? const [];
}

/// gen-l10n quietly falls back to English for a missing translation. These tests make a gap fail instead, the way the
/// platform's test fails for a page string with no Kiswahili entry.
void main() {
  final english = _read(File('$_arbDir/app_en.arb'));
  final translations = Directory(_arbDir)
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.arb') && !file.path.endsWith('app_en.arb'))
      .toList();

  test('has a Kiswahili file', () {
    expect(translations.map((file) => file.uri.pathSegments.last), contains('app_sw.arb'));
  });

  for (final file in translations) {
    final name = file.uri.pathSegments.last;
    final locale = RegExp(r'^app_(.+)\.arb$').firstMatch(name)!.group(1);
    final arb = _read(file);

    group(name, () {
      test('declares its locale', () {
        expect(arb['@@locale'], locale);
      });

      test('translates every English string, and nothing else', () {
        expect(_messageKeys(arb), _messageKeys(english));
      });

      test('has no empty strings', () {
        for (final key in _messageKeys(arb)) {
          expect((arb[key]! as String).trim(), isNotEmpty, reason: key);
        }
      });

      test("keeps English's placeholders", () {
        for (final key in _messageKeys(english).intersection(_messageKeys(arb))) {
          for (final placeholder in _placeholders(english, key)) {
            expect(arb[key], matches(RegExp('\\{$placeholder[,}]')), reason: '$key needs {$placeholder}');
          }
        }
      });
    });
  }
}
