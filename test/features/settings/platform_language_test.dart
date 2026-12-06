import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/settings/data/account_repositories.dart';
import 'package:chama_ledger/features/settings/domain/account.dart';
import 'package:chama_ledger/features/settings/domain/display.dart';
import 'package:chama_ledger/features/settings/presentation/platform_language.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

// The platform's saved language follows the app's (platform SPEC §16), so texts and the platform's refusals reach the
// person in the language they read the app in.
void main() {
  const english = User(id: 1, name: 'Neema Mfano', locale: 'en');

  test('saves the language with PUT me/locale', () async {
    final http = FakeHttpAdapter()..replyFixture(200, 'me.locale');
    final account = ApiAccountRepository(
      Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
    );

    expect(await account.saveLanguage('sw'), isA<Ok<void>>());

    expect(http.requests.single.method, 'PUT');
    expect(http.requests.single.path, 'me/locale');
    expect(http.requests.single.data, {'locale': 'sw'});
  });

  group('PlatformLanguage', () {
    late _RecordingAccount account;
    var phone = 'en';

    setUp(() {
      account = _RecordingAccount();
      phone = 'en';
    });

    PlatformLanguage sync() => PlatformLanguage(account, phoneLanguage: () => phone);

    test('sends the language picked in the app when the platform has another, once', () async {
      final language = sync();

      await language.follow(english, const DisplayPreferences(languageCode: 'sw'));
      await language.follow(english, const DisplayPreferences(languageCode: 'sw'));

      expect(account.saved, ['sw']);
    });

    test('sends nothing when they already agree', () async {
      await sync().follow(english, const DisplayPreferences(languageCode: 'en'));
      await sync().follow(english, const DisplayPreferences());

      expect(account.saved, isEmpty);
    });

    test(
      'follows the phone when nothing was picked: Kiswahili if it is set to it, English for anything else',
      () async {
        phone = 'sw';
        await sync().follow(english, const DisplayPreferences());
        phone = 'fr';
        await sync().follow(const User(id: 1, name: 'Neema Mfano', locale: 'sw'), const DisplayPreferences());

        expect(account.saved, ['sw', 'en']);
      },
    );

    test('tries again after a failure, and for the next person after sign-out', () async {
      final language = sync();
      account.failNext = true;

      await language.follow(english, const DisplayPreferences(languageCode: 'sw'));
      await language.follow(english, const DisplayPreferences(languageCode: 'sw'));
      expect(account.saved, ['sw', 'sw']);

      language.forget();
      await language.follow(english, const DisplayPreferences(languageCode: 'sw'));
      expect(account.saved, ['sw', 'sw', 'sw']);
    });
  });
}

/// Records [saveLanguage] calls; everything else goes to the demo's repository.
final class _RecordingAccount implements AccountRepository {
  final _demo = FakeAccountRepository(latency: Duration.zero);
  final saved = <String>[];
  bool failNext = false;

  @override
  Future<Result<void>> saveLanguage(String languageCode) async {
    saved.add(languageCode);
    if (failNext) {
      failNext = false;
      return const Err(NetworkFailure());
    }
    return const Ok(null);
  }

  @override
  Future<Result<NotificationChoices>> notificationChoices() => _demo.notificationChoices();

  @override
  Future<Result<NotificationChoices>> saveNotificationChoices(NotificationChoices choices) =>
      _demo.saveNotificationChoices(choices);

  @override
  Future<Result<List<SignedInDevice>>> devices() => _demo.devices();

  @override
  Future<Result<void>> signOut(SignedInDevice device) => _demo.signOut(device);

  @override
  Future<Result<void>> closeAccount(String code) => _demo.closeAccount(code);
}
