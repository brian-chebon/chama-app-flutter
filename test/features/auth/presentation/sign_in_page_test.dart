import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  late FakeAuthRepository repository;
  late AuthBloc auth;
  late SignInBloc signIn;

  setUp(() => repository = FakeAuthRepository(demo, latency: Duration.zero));

  // Blocs are made inside each test, in its fake-async zone: made in setUp, their events would never run on pump().
  Widget page({String? demoCode, Session? saved}) {
    auth = AuthBloc(repository: repository, store: InMemorySessionStore(saved))..add(const AuthStarted());
    signIn = SignInBloc(repository);
    addTearDown(signIn.close);
    addTearDown(auth.close);

    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: auth),
        BlocProvider.value(value: signIn),
      ],
      child: SignInPage(demoCode: demoCode),
    );
  }

  Future<void> toCodeStep(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), '0700 000 000');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
  }

  testWidgets('refuses what is not a phone number', (tester) async {
    await tester.pumpApp(page());

    await tester.enterText(find.byType(TextField), '0700');
    await tester.tap(find.text('Send code'));
    await tester.pump();

    expect(find.textContaining('Enter a Kenyan mobile number'), findsOneWidget);
  });

  testWidgets('says why when the code could not be sent', (tester) async {
    repository.failure = const NetworkFailure();
    await tester.pumpApp(page());

    await toCodeStep(tester);

    expect(find.textContaining("Can't reach the server"), findsOneWidget);
    expect(find.text('Send code'), findsOneWidget);
  });

  testWidgets('shows the number masked on the code step', (tester) async {
    await tester.pumpApp(page());

    await toCodeStep(tester);

    expect(find.text('We sent a 6-digit code to +2547•••••000.'), findsOneWidget);
    expect(find.textContaining('700 000'), findsNothing);
  });

  testWidgets('signs in as soon as the 6th digit is typed', (tester) async {
    await tester.pumpApp(page());
    await toCodeStep(tester);

    await tester.enterText(find.byType(TextField), DemoData.otp);
    await tester.pumpAndSettle();

    expect(auth.state, isA<AuthSignedIn>().having((s) => s.session.user, 'user', demo.user));
  });

  testWidgets('says when the code is wrong, and sends a new one', (tester) async {
    await tester.pumpApp(page());
    await toCodeStep(tester);

    await tester.enterText(find.byType(TextField), '000000');
    await tester.pumpAndSettle();
    expect(find.text('That code is wrong or has expired. Ask for a new one.'), findsOneWidget);

    await tester.tap(find.text('Send a new code'));
    await tester.pumpAndSettle();
    expect(find.text('A new code is on its way.'), findsOneWidget);
  });

  testWidgets('goes back for another number', (tester) async {
    await tester.pumpApp(page());
    await toCodeStep(tester);

    await tester.tap(find.text('Use another number'));
    await tester.pumpAndSettle();

    expect(find.text('Send code'), findsOneWidget);
  });

  testWidgets('shows the demo code only in the demo', (tester) async {
    await tester.pumpApp(page(demoCode: DemoData.otp));
    expect(find.textContaining('the code is 123456'), findsOneWidget);

    await tester.pumpApp(page());
    expect(find.textContaining('the code is'), findsNothing);
  });

  testWidgets('says why when the session ended', (tester) async {
    await tester.pumpApp(
      page(
        saved: Session(token: 't', expiresAt: DateTime(2020), user: demo.user),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your session has ended. Please sign in again.'), findsOneWidget);
  });

  for (final brightness in brightnesses) {
    testWidgets('both steps meet the accessibility guidelines in ${brightness.name}', (tester) async {
      await tester.pumpApp(page(demoCode: DemoData.otp), brightness: brightness);
      await tester.expectAccessible();

      await toCodeStep(tester);
      await tester.expectAccessible();
    });
  }

  for (final language in languages) {
    testWidgets('both steps fit a small phone at 200% text in $language', (tester) async {
      tester.useSmallPhone(textScale: 2);
      await tester.pumpApp(page(demoCode: DemoData.otp), language: language);
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField), '0700 000 000');
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(signIn.state, isA<SignInCodeStep>());
      expect(tester.takeException(), isNull);
    });
  }
}
