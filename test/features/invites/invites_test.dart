import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/invites/data/invites_repositories.dart';
import 'package:chama_ledger/features/invites/domain/invites.dart';
import 'package:chama_ledger/features/invites/presentation/join_cubit.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/api_fixtures.dart';
import '../../helpers/demo_app.dart';
import '../../support/fake_http.dart';

void main() {
  group('the platform contract', () {
    late FakeHttpAdapter http;
    late ApiInvitesRepository invites;

    setUp(() {
      http = FakeHttpAdapter();
      invites = ApiInvitesRepository(
        Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
      );
    });

    test("finds the invites among the person's memberships in GET me", () async {
      final me = apiObject('me');
      final active = (me['memberships'] as List<Object?>).single! as Map<String, dynamic>;
      // An invite, as the platform lists it: no join date until it is accepted.
      me['memberships'] = [
        active,
        {
          ...active,
          'id': '01je6q4m2z0000000000000077',
          'member_no': '0007',
          'role': 'treasurer',
          'status': 'invited',
          'joined_at': null,
          'group': {...active['group'] as Map<String, dynamic>, 'id': 'g2', 'name': 'Bidii Welfare'},
        },
      ];
      http.reply(200, {'data': me});

      final pending = ((await invites.pending()) as Ok<List<Invite>>).value;

      expect(http.requests.single.path, 'me');
      expect(pending, hasLength(1));
      expect(pending.single.id, '01je6q4m2z0000000000000077');
      expect(pending.single.memberNo, '0007');
      expect(pending.single.role, MembershipRole.treasurer);
      expect(pending.single.group.name, 'Bidii Welfare');
    });

    test('answers an invite at its own address', () async {
      http.replyFixture(200, 'invites.accept');
      expect(await invites.accept('01je6q4m2z0000000000000038'), isA<Ok<void>>());
      http.reply(204);
      expect(await invites.decline('01je6q4m2z0000000000000039'), isA<Ok<void>>());

      expect(
        [for (final r in http.requests) '${r.method} ${r.path}'],
        ['POST invites/01je6q4m2z0000000000000038/accept', 'POST invites/01je6q4m2z0000000000000039/decline'],
      );
    });
  });

  group('the join cubit', () {
    test("says so when the link's invite isn't this person's", () async {
      final cubit = JoinCubit(FakeInvitesRepository(latency: Duration.zero), 'someone-elses');
      addTearDown(cubit.close);

      await cubit.load();

      expect(cubit.state, isA<JoinNotFound>());
    });

    test('accepts the invite once', () async {
      final repository = FakeInvitesRepository(latency: Duration.zero);
      final cubit = JoinCubit(repository, FakeInvitesRepository.demoInvite.id);
      addTearDown(cubit.close);
      await cubit.load();

      await Future.wait([cubit.accept(), cubit.accept()]);

      expect(cubit.state, isA<JoinAnswered>().having((s) => s.accepted, 'accepted', isTrue));
      expect((await repository.pending() as Ok<List<Invite>>).value, isEmpty);
    });

    test('treats an invite answered meanwhile elsewhere as gone', () async {
      final repository = FakeInvitesRepository(latency: Duration.zero);
      final cubit = JoinCubit(repository, FakeInvitesRepository.demoInvite.id);
      addTearDown(cubit.close);
      await cubit.load();
      await repository.decline(FakeInvitesRepository.demoInvite.id);

      await cubit.accept();

      expect(cubit.state, isA<JoinNotFound>());
    });

    test('keeps the invite on screen when the answer fails', () async {
      final repository = FakeInvitesRepository(latency: Duration.zero);
      final cubit = JoinCubit(repository, FakeInvitesRepository.demoInvite.id);
      addTearDown(cubit.close);
      await cubit.load();
      repository.failure = const NetworkFailure();

      await cubit.accept();

      expect(cubit.state, isA<JoinShowing>().having((s) => s.failure, 'failure', isA<NetworkFailure>()));
    });
  });

  test('a join link opened while signed out waits for sign-in', () {
    expect(
      authRedirect(const AuthState.signedOut(), Uri.parse(Routes.join('01je6q4m2z0000000000000099'))),
      '/sign-in?from=%2Fjoin%2F01je6q4m2z0000000000000099',
    );
  });

  group('in the demo', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    testWidgets('home shows the invite; joining opens the new group', (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Tumaini SACCO invited you to join.'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'See'));
      await tester.pumpAndSettle();
      expect(find.text('Tumaini SACCO invited you to join as member 0042.'), findsOneWidget);
      expect(find.text('Your role: Member'), findsOneWidget);

      await tester.tap(find.text('Join the group'));
      await tester.pumpAndSettle();

      expect(find.text('You joined Tumaini SACCO.'), findsOneWidget);
      expect(find.text('Tumaini SACCO invited you to join.'), findsNothing);
    });

    testWidgets('turning an invite down asks first', (tester) async {
      await tester.pumpWidget(
        ChamaApp(locale: const Locale('en'), initialLocation: Routes.join(FakeInvitesRepository.demoInvite.id)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Turn down'));
      await tester.pumpAndSettle();
      expect(find.text('Turn down the invitation to Tumaini SACCO? An official can invite you again.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Join the group'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Turn down'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Turn down').last);
      await tester.pumpAndSettle();

      expect(find.text('You turned down the invitation to Tumaini SACCO.'), findsOneWidget);
    });

    testWidgets("a link that isn't for this person says why", (tester) async {
      await tester.pumpWidget(ChamaApp(locale: const Locale('en'), initialLocation: Routes.join('not-mine')));
      await tester.pumpAndSettle();

      expect(find.text("This invitation isn't waiting for you"), findsOneWidget);
      await tester.tap(find.text('Go to home'));
      await tester.pumpAndSettle();
      expect(find.text('Tumaini SACCO invited you to join.'), findsOneWidget);
    });
  });
}
