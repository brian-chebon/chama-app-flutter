import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/network/session_expiry.dart';
import 'package:chama_ledger/features/auth/data/app_lock_fakes.dart';
import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/auth/presentation/lock_screen.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_page.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/demo_app.dart';

/// The API client reports a refused token (a 401) through `SessionExpiry`; the app signs the person out (SPEC §5).
void main() {
  tearDown(getIt.reset);

  Future<void> openApp(WidgetTester tester) async {
    await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
    await tester.pumpAndSettle();
  }

  Future<void> refuseToken(WidgetTester tester, {int requests = 1}) async {
    for (var i = 0; i < requests; i++) {
      getIt<SessionExpiry>().notify();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('a refused token signs the person out, and sign-in says why', (tester) async {
    await setUpDemo();
    await openApp(tester);
    expect(find.byType(HomePage), findsOneWidget);

    await refuseToken(tester);

    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.text('Your session has ended. Please sign in again.'), findsOneWidget);
    expect(await getIt<SessionStore>().read(), isNull);
  });

  testWidgets('several requests refused together sign out once', (tester) async {
    await setUpDemo();
    await openApp(tester);

    await refuseToken(tester, requests: 3);

    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.text('Your session has ended. Please sign in again.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('before anyone is signed in, it changes nothing', (tester) async {
    await setUpDemo(signedIn: false);
    await openApp(tester);

    await refuseToken(tester);

    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.text('Your session has ended. Please sign in again.'), findsNothing);
  });

  testWidgets('keeps the app lock on, since nobody chose to sign out', (tester) async {
    await setUpDemo(phone: FakeDeviceAuthenticator(), appLock: true);
    await openApp(tester);
    expect(find.byType(HomePage), findsOneWidget);

    await refuseToken(tester);

    expect(find.byType(SignInPage), findsOneWidget);
    expect(await getIt<AppLockSettings>().isEnabled(), isTrue);
  });

  testWidgets('lifts the lock screen, so the person can sign in again', (tester) async {
    await setUpDemo(phone: FakeDeviceAuthenticator(passes: false), appLock: true);
    await openApp(tester);
    expect(find.byType(LockScreen), findsOneWidget);

    await refuseToken(tester);

    expect(find.byType(LockScreen), findsNothing);
    expect(find.byType(SignInPage), findsOneWidget);
    expect(await getIt<AppLockSettings>().isEnabled(), isTrue);
  });
}
