import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/fines/data/fines_repositories.dart';
import 'package:chama_ledger/features/fines/domain/fines.dart';
import 'package:chama_ledger/features/fines/presentation/fines_page.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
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
    late ApiFinesRepository fines;

    setUp(() {
      http = FakeHttpAdapter();
      fines = ApiFinesRepository(Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http);
    });

    T ok<T>(Result<T> result) => switch (result) {
      Ok(:final value) => value,
      Err(:final failure) => throw StateError('$failure'),
    };

    test('reads fines with what is paid and still owed', () async {
      http.replyFixture(200, 'fines.index');

      final list = ok(await fines.fines('g1'));

      expect(http.requests.single.path, 'groups/g1/fines');
      final partly = list.firstWhere((f) => f.reason == 'Left the meeting early without permission');
      expect(partly.status, FineStatus.outstanding);
      expect(partly.paid, const Money.ofMinor(20000));
      expect(partly.remaining, const Money.ofMinor(30000));
      expect(list.where((f) => f.ruleName == 'Missed meeting'), isNotEmpty);
    });

    test('reads the rules', () async {
      http.replyFixture(200, 'fine-rules.index');

      final rule = ok(await fines.rules('g1')).single;

      expect(rule.type, FineRuleType.absence);
      expect(rule.amount, const Money.ofMinor(20000));
      expect(rule.active, isTrue);
    });
  });

  group('the page', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    testWidgets("shows what is owed, part payments, and the group's rules, in Kiswahili too", (tester) async {
      for (final language in languages) {
        final groups = GroupsCubit(getIt<GroupsRepository>());
        await tester.runAsync(groups.load);
        await tester.pumpApp(
          BlocProvider.value(value: groups, child: const FinesPage()),
          language: language,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // The last language pumped is Kiswahili.
      expect(find.text('Sheria za kikundi'), findsOneWidget);
    });

    testWidgets("offers M-Pesa for each of the person's unpaid fines, and opens it with what is owed", (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('en'), initialLocation: Routes.fines));
      await tester.pumpAndSettle();

      // Two of the demo's three fines are unpaid; the paid one has no button.
      expect(find.text('Pay by M-Pesa'), findsNWidgets(2));

      await tester.tap(find.text('Pay by M-Pesa').first);
      await tester.pumpAndSettle();

      expect(find.text('Late savings for 12/2026'), findsOneWidget);
      expect(find.text('Still owed: KES 100.00'), findsOneWidget);
      expect(find.text('Send the M-Pesa prompt'), findsOneWidget);
    });

    testWidgets('adds up what is still owed', (tester) async {
      final groups = GroupsCubit(getIt<GroupsRepository>());
      await tester.runAsync(groups.load);
      await tester.pumpApp(BlocProvider.value(value: groups, child: const FinesPage()));
      await tester.pumpAndSettle();

      expect(find.text('Still owed'), findsOneWidget);
      expect(find.text('KES 250.00'), findsOneWidget);
      expect(find.textContaining('KES 50.00 of KES 200.00 paid'), findsOneWidget);
      expect(find.text('KES 100.00, 3 days after Monthly savings is due'), findsOneWidget);
    });
  });
}
