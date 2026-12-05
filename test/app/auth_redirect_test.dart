import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/not_found_page.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_page.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/demo_app.dart';

void main() {
  group('authRedirect', () {
    final signedIn = AuthState.signedIn(
      Session(
        token: 't',
        expiresAt: DateTime(2027),
        user: DemoData.seeded(today: DateTime(2026, 12, 3)).user,
      ),
    );
    String? redirect(AuthState auth, String location) => authRedirect(auth, Uri.parse(location));

    test('waits on the starting screen until the session is read, keeping the link', () {
      expect(redirect(const AuthState.unknown(), '/'), Routes.starting);
      expect(redirect(const AuthState.unknown(), '/groups/1'), '/starting?from=%2Fgroups%2F1');
      expect(redirect(const AuthState.unknown(), '/starting'), isNull);
    });

    test('sends a signed-out person to sign-in, keeping the link', () {
      expect(redirect(const AuthState.signedOut(), '/'), Routes.signIn);
      expect(redirect(const AuthState.signedOut(), '/groups/1'), '/sign-in?from=%2Fgroups%2F1');
      expect(redirect(const AuthState.signedOut(), '/starting?from=%2Fgroups%2F1'), '/sign-in?from=%2Fgroups%2F1');
      expect(redirect(const AuthState.signedOut(), '/sign-in'), isNull);
    });

    test('takes a signed-in person to the kept link, or home', () {
      expect(redirect(signedIn, '/sign-in?from=%2Fgroups%2F1'), '/groups/1');
      expect(redirect(signedIn, '/starting'), Routes.home);
      expect(redirect(signedIn, '/groups/1'), isNull);
    });

    test('ignores a kept link that leads outside the app', () {
      expect(redirect(signedIn, '/sign-in?from=https%3A%2F%2Fexample.com'), Routes.home);
      expect(redirect(signedIn, '/sign-in?from=%2F%2Fexample.com'), Routes.home);
    });
  });

  group('in the app', () {
    tearDown(getIt.reset);

    Future<void> signIn(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField), '0700 000 000');
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), DemoData.otp);
      await tester.pumpAndSettle();
    }

    testWidgets('signs in, opens home, and signs out', (tester) async {
      await setUpDemo(signedIn: false);
      await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
      await tester.pumpAndSettle();

      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.text('Demo: any phone number works, and the code is 123456.'), findsOneWidget);

      await signIn(tester);

      expect(find.byType(HomePage), findsOneWidget);
      expect(await getIt<SessionStore>().read(), isNotNull);

      await tester.tap(find.byTooltip('Show menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final signOut = find.widgetWithText(OutlinedButton, 'Sign out');
      await tester.scrollUntilVisible(signOut, 200);
      // Wholly on screen, so the tap lands on it.
      await tester.ensureVisible(signOut);
      await tester.pumpAndSettle();
      await tester.tap(signOut);
      await tester.pumpAndSettle();

      expect(find.byType(SignInPage), findsOneWidget);
      expect(await getIt<SessionStore>().read(), isNull);
    });

    testWidgets('opens a link followed while signed out once signed in', (tester) async {
      await setUpDemo(signedIn: false);
      await tester.pumpWidget(const ChamaApp(locale: Locale('en'), initialLocation: '/groups/01j-unknown/screen'));
      await tester.pumpAndSettle();

      await signIn(tester);

      expect(find.byType(NotFoundPage), findsOneWidget);
    });

    testWidgets('skips sign-in with a saved session', (tester) async {
      await setUpDemo();
      await tester.pumpWidget(const ChamaApp(locale: Locale('en'), initialLocation: Routes.signIn));
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);
    });
  });
}
