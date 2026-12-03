import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _failures = <Failure>[
  NetworkFailure(),
  UnauthenticatedFailure(),
  ForbiddenFailure(),
  NotFoundFailure(),
  RateLimitedFailure(retryAfter: Duration(seconds: 30)),
  ServerFailure(),
  UnexpectedFailure('a bug'),
];

void main() {
  test('offers "Try again" only where trying again can work', () {
    final retryable = {for (final failure in _failures) failure.runtimeType: failure.isRetryable};

    expect(retryable, {
      NetworkFailure: true,
      UnauthenticatedFailure: false,
      ForbiddenFailure: false,
      NotFoundFailure: false,
      RateLimitedFailure: true,
      ServerFailure: true,
      UnexpectedFailure: true,
    });
    expect(const RejectedFailure(code: 'domain_rule', message: 'No.').isRetryable, isFalse);
  });

  test('gives every failure its own message in English and Kiswahili', () {
    final english = lookupAppLocalizations(const Locale('en'));
    final kiswahili = lookupAppLocalizations(const Locale('sw'));

    final inEnglish = _failures.map((failure) => failure.localizedMessage(english)).toList();
    final inKiswahili = _failures.map((failure) => failure.localizedMessage(kiswahili)).toList();

    expect(inEnglish.toSet(), hasLength(_failures.length), reason: 'each failure says something different');
    for (var i = 0; i < _failures.length; i++) {
      expect(inKiswahili[i], isNot(inEnglish[i]), reason: '${_failures[i].runtimeType} is translated');
    }
  });

  test("shows the server's own words for a rejection, already in the user's language", () {
    const rejected = RejectedFailure(
      code: 'validation_failed',
      message: 'Kiasi lazima kiwe zaidi ya sifuri.',
      fieldErrors: {
        'amount': ['Kiasi lazima kiwe zaidi ya sifuri.'],
      },
    );

    expect(rejected.localizedMessage(lookupAppLocalizations(const Locale('en'))), 'Kiasi lazima kiwe zaidi ya sifuri.');
  });

  test('never shows the cause of an unexpected failure', () {
    const failure = UnexpectedFailure('SocketException: 10.0.2.2 refused');

    expect(failure.localizedMessage(lookupAppLocalizations(const Locale('en'))), isNot(contains('10.0.2.2')));
  });
}
