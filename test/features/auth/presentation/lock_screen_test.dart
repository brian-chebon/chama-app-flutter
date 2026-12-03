import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/features/auth/data/app_lock_fakes.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/data/in_memory_session_store.dart';
import 'package:chama_ledger/features/auth/presentation/app_lock_cubit.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/lock_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

void main() {
  late FakeDeviceAuthenticator phone;
  late AppLockCubit lock;

  // Made inside each test, in its fake-async zone (see CLAUDE.md).
  Widget screen() {
    final auth = AuthBloc(
      repository: FakeAuthRepository(DemoData.seeded(today: DateTime(2026, 12, 3)), latency: Duration.zero),
      store: InMemorySessionStore(),
    );
    lock = AppLockCubit(authenticator: phone, settings: InMemoryAppLockSettings(enabled: true));
    addTearDown(auth.close);
    addTearDown(lock.close);

    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: auth),
        BlocProvider.value(value: lock),
      ],
      child: const LockScreen(),
    );
  }

  Future<void> pumpLocked(WidgetTester tester, {String language = 'en'}) async {
    final widget = screen();
    await lock.start(returning: true);
    await tester.pumpApp(widget, language: language);
    await tester.pumpAndSettle();
  }

  setUp(() => phone = FakeDeviceAuthenticator());

  testWidgets("shows the phone's prompt straight away, and unlocks", (tester) async {
    await pumpLocked(tester);

    expect(phone.prompts, 1);
    expect(lock.state, const AppLockState.unlocked(enabled: true, available: true));
  });

  testWidgets('says when the check failed, and lets the person try again', (tester) async {
    phone.passes = false;
    await pumpLocked(tester);

    expect(find.text("That didn't work. Try again, or sign out and sign in with a code."), findsOneWidget);

    phone.passes = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(phone.prompts, 2);
    expect(lock.state, isA<AppLockUnlocked>());
  });

  for (final brightness in brightnesses) {
    testWidgets('meets the accessibility guidelines in ${brightness.name}', (tester) async {
      phone.passes = false;
      final widget = screen();
      await lock.start(returning: true);
      await tester.pumpApp(widget, brightness: brightness);
      await tester.pumpAndSettle();

      await tester.expectAccessible();
    });
  }

  for (final language in languages) {
    testWidgets('fits a small phone at 200% text in $language', (tester) async {
      phone.passes = false;
      tester.useSmallPhone(textScale: 2);
      await pumpLocked(tester, language: language);

      expect(tester.takeException(), isNull);
    });
  }
}
