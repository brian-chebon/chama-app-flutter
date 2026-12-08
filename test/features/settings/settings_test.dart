import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/presentation/app_lock_cubit.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/settings/data/account_repositories.dart';
import 'package:chama_ledger/features/settings/domain/account.dart';
import 'package:chama_ledger/features/settings/presentation/display_cubit.dart';
import 'package:chama_ledger/features/settings/presentation/settings_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';
import '../../support/fake_http.dart';

void main() {
  group('the platform contract', () {
    late FakeHttpAdapter http;
    late ApiAccountRepository account;

    setUp(() {
      http = FakeHttpAdapter();
      account = ApiAccountRepository(
        Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
      );
    });

    test("reads the person's notification choices", () async {
      http.replyFixture(200, 'notification-preferences');

      final choices = ((await account.notificationChoices()) as Ok<NotificationChoices>).value;

      expect(http.requests.single.path, 'me/notification-preferences');
      expect(choices['approval_needed'], {'push': true, 'mail': true});
      expect(choices['fine_charged'], {'push': true});
      expect(choices['guarantee_called'], {'push': true, 'sms': true});
    });

    test('saves one choice and takes back what the platform holds', () async {
      http.replyFixture(200, 'notification-preferences');

      await account.saveNotificationChoices({
        'payment_confirmed': {'sms': false},
      });

      expect(http.requests.single.method, 'PUT');
      expect(http.requests.single.data, {
        'preferences': {
          'payment_confirmed': {'sms': false},
        },
      });
    });

    test('lists the phones signed in, and signs one out', () async {
      http
        ..replyFixture(200, 'devices.index')
        ..reply(204);

      final devices = ((await account.devices()) as Ok<List<SignedInDevice>>).value;
      expect(devices.single.name, 'Pixel 8');
      expect(devices.single.current, isTrue);
      expect(devices.single.pushEnabled, isTrue);

      expect(await account.signOut(devices.single), isA<Ok<void>>());
      expect(http.requests.last.method, 'DELETE');
      expect(http.requests.last.path, 'devices/1');
    });
  });

  test('the demo keeps what is chosen', () async {
    final account = FakeAccountRepository(latency: Duration.zero);

    await account.saveNotificationChoices({
      'fine_charged': {'sms': true},
    });

    final choices = ((await account.notificationChoices()) as Ok<NotificationChoices>).value;
    expect(choices['fine_charged'], {'push': true, 'sms': true});
    expect(choices['payment_confirmed'], {'push': true, 'sms': true});
  });

  group('the page', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    Future<void> openSettings(WidgetTester tester, {String language = 'en'}) async {
      final lock = AppLockCubit(authenticator: getIt(), settings: getIt());
      final auth = AuthBloc(repository: getIt(), store: getIt());
      final display = DisplayCubit(getIt());
      addTearDown(display.close);
      addTearDown(lock.close);
      addTearDown(auth.close);
      await tester.runAsync(() => lock.start(returning: false));
      await tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: lock),
            BlocProvider.value(value: auth),
            BlocProvider.value(value: display),
          ],
          child: const SettingsPage(),
        ),
        language: language,
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    testWidgets('turns a channel on for one kind of message, and keeps it', (tester) async {
      // Tall enough that every switch is laid out and on screen.
      tester.view
        ..physicalSize = const Size(800, 3000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openSettings(tester);

      // Fines come by app notification only; switch on SMS, the tile right under the "Fines" label.
      final finesTop = tester.getTopLeft(find.text('Fines')).dy;
      final finesSms = find
          .widgetWithText(SwitchListTile, 'SMS')
          .evaluate()
          .map((e) => e.widget)
          .firstWhere((tile) => tester.getTopLeft(find.byWidget(tile)).dy > finesTop);
      await tester.tap(find.byWidget(finesSms));
      await tester.pump(const Duration(seconds: 1));

      // The demo's answers wait on a real timer, so read it outside the test's fake clock.
      final read = await tester.runAsync(() => getIt<AccountRepository>().notificationChoices());
      final saved = (read! as Ok<NotificationChoices>).value;
      expect(saved['fine_charged'], {'push': true, 'sms': true});
      // Every kind has a name, never the platform's key.
      expect(find.text('Loans I guarantee'), findsOneWidget);
      expect(find.text('My monthly note'), findsOneWidget);
      expect(find.textContaining('_'), findsNothing);
    });

    testWidgets('signs another phone out, never this one', (tester) async {
      await openSettings(tester);
      await tester.scrollUntilVisible(find.text('Tecno Spark'), 200);

      expect(find.text('This phone'), findsWidgets);
      expect(find.text('Tecno Spark'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Sign out'), findsOneWidget);

      await tester.ensureVisible(find.widgetWithText(TextButton, 'Sign out'));
      await tester.pump();
      await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Tecno Spark'), findsNothing);
    });

    testWidgets('reads in Kiswahili without overflowing', (tester) async {
      await openSettings(tester, language: 'sw');

      expect(find.text('Arifa'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
