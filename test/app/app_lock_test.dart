import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/features/auth/data/app_lock_fakes.dart';
import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:chama_ledger/features/auth/presentation/lock_screen.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/demo_app.dart';

void main() {
  late FakeDeviceAuthenticator phone;

  setUp(() => phone = FakeDeviceAuthenticator());
  tearDown(getIt.reset);

  Future<void> openApp(WidgetTester tester) async {
    await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
    await tester.pumpAndSettle();
  }

  testWidgets('a returning person unlocks, then sees home', (tester) async {
    await setUpDemo(phone: phone, appLock: true);
    await openApp(tester);

    expect(phone.prompts, 1);
    expect(find.byType(LockScreen), findsNothing);
    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('stays locked, with home hidden from screen readers, until the check passes', (tester) async {
    phone.passes = false;
    await setUpDemo(phone: phone, appLock: true);
    final semantics = tester.ensureSemantics();
    await openApp(tester);

    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Treasurer in Umoja Women Group'), findsNothing);

    phone.passes = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(find.byType(LockScreen), findsNothing);
    expect(find.bySemanticsLabel('Treasurer in Umoja Women Group'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a short trip to the background keeps it open', (tester) async {
    await setUpDemo(phone: phone, appLock: true);
    await openApp(tester);

    // The cubit tests cover the 5 minutes with a fake clock; this checks the app passes lifecycle changes on.
    [
      ...[AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused],
      ...[AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed],
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pumpAndSettle();

    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('is turned on in settings after the check', (tester) async {
    await setUpDemo(phone: phone);
    await openApp(tester);

    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lock with fingerprint or PIN'));
    await tester.pumpAndSettle();

    expect(phone.prompts, 1);
    expect(await getIt<AppLockSettings>().isEnabled(), isTrue);
  });

  testWidgets('is not offered on a phone without a fingerprint or screen lock', (tester) async {
    await setUpDemo();
    await openApp(tester);

    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Lock with fingerprint or PIN'), findsNothing);
    await tester.scrollUntilVisible(find.widgetWithText(OutlinedButton, 'Sign out'), 200);
    expect(find.widgetWithText(OutlinedButton, 'Sign out'), findsOneWidget);
  });

  testWidgets('signing out from the lock screen turns the lock off', (tester) async {
    phone.passes = false;
    await setUpDemo(phone: phone, appLock: true);
    await openApp(tester);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(find.byType(LockScreen), findsNothing);
    expect(await getIt<AppLockSettings>().isEnabled(), isFalse);
  });
}
