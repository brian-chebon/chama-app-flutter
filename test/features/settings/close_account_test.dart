import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/data/fake_auth_repository.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_page.dart';
import 'package:chama_ledger/features/settings/data/account_repositories.dart';
import 'package:chama_ledger/features/settings/presentation/close_account_cubit.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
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

    test('closes with DELETE me and the texted code', () async {
      http.reply(204);

      expect(await account.closeAccount('123456'), isA<Ok<void>>());
      expect(http.requests.single.method, 'DELETE');
      expect(http.requests.single.path, 'me');
      expect(http.requests.single.data, {'code': '123456'});
    });

    test("passes on the platform's reason for refusing", () async {
      http.replyProblem(422, {
        ...fixture('errors.validation'),
        'detail': 'You still owe on a loan in Umoja Women Group.',
        'errors': {
          'account': ['You still owe on a loan in Umoja Women Group.'],
        },
      });

      final failure = (await account.closeAccount('123456') as Err<void>).failure;

      expect(failure, isA<RejectedFailure>().having((f) => f.fieldErrors['account'], 'account', isNotEmpty));
    });
  });

  group('the cubit', () {
    late FakeAuthRepository auth;
    late FakeAccountRepository account;
    late CloseAccountCubit cubit;

    setUp(() {
      final demo = DemoData.seeded(today: DateTime(2026, 12, 5));
      auth = FakeAuthRepository(demo, latency: Duration.zero);
      account = FakeAccountRepository(latency: Duration.zero);
      cubit = CloseAccountCubit(auth: auth, account: account, phone: '+254700000001');
    });
    tearDown(() => cubit.close());

    test('sends a code, then closes with it', () async {
      await cubit.sendCode();
      expect(cubit.state, isA<CloseAccountCodeSent>());

      await cubit.confirm('000000');
      expect(cubit.state, isA<CloseAccountCodeSent>().having((s) => s.failure, 'failure', isA<RejectedFailure>()));

      await cubit.confirm(' ${DemoData.otp} ');
      expect(cubit.state, isA<CloseAccountClosed>());
    });

    test('stays on the explanation when the code cannot be sent', () async {
      auth.failure = const NetworkFailure();

      await cubit.sendCode();

      expect(cubit.state, isA<CloseAccountIntro>().having((s) => s.failure, 'failure', isA<NetworkFailure>()));
    });

    test('closes nothing before a code is sent', () async {
      await cubit.confirm(DemoData.otp);

      expect(cubit.state, isA<CloseAccountIntro>());
    });
  });

  group('in the demo', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    testWidgets('closing signs out, after a texted code', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(720, 3000);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ChamaApp(locale: Locale('en'), initialLocation: Routes.settings));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Close account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Text me a code to confirm'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), DemoData.otp);
      await tester.tap(find.text('Close my account'));
      await tester.pumpAndSettle();

      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.text('Your account is closed.'), findsOneWidget);
    });
  });
}
