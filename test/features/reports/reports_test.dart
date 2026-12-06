import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/reports/data/reports_repositories.dart';
import 'package:chama_ledger/features/reports/domain/reports.dart';
import 'package:chama_ledger/features/reports/presentation/reports_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';
import '../../support/fake_http.dart';

void main() {
  test("reads the platform's four reports into statements that balance", () async {
    final http = FakeHttpAdapter()
      ..replyFixture(200, 'reports.trial-balance')
      ..replyFixture(200, 'reports.income-statement')
      ..replyFixture(200, 'reports.balance-sheet')
      ..replyFixture(200, 'reports.loan-portfolio');
    final repository = ApiReportsRepository(
      Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
    );

    final result = await repository.reports('g1');
    final reports = (result as Ok<GroupReports>).value;

    expect(http.requests.map((r) => r.path), [
      'groups/g1/reports/trial-balance',
      'groups/g1/reports/income-statement',
      'groups/g1/reports/balance-sheet',
      'groups/g1/reports/loan-portfolio',
    ]);
    expect(reports.balanced, isTrue);
    expect(reports.totalAssets, reports.totalFunding);
    expect(reports.income.map((l) => l.code), contains('4100'));
    expect(reports.loans, 1);
    expect(reports.par30BasisPoints, 0);
  });

  test("the demo's books balance too", () async {
    await setUpDemo();
    addTearDown(getIt.reset);

    final reports = ((await getIt<ReportsRepository>().reports('any')) as Ok<GroupReports>).value;

    expect(reports.balanced, isTrue);
    expect(reports.totalAssets, reports.totalFunding);
    expect(
      reports.surplus.minor,
      reports.income.fold(0, (s, l) => s + l.amount.minor) - reports.expenses.fold(0, (s, l) => s + l.amount.minor),
    );
  });

  group('the page', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    testWidgets('shows PAR30, the surplus and whether the books balance, in Kiswahili too', (tester) async {
      for (final language in languages.reversed) {
        final groups = GroupsCubit(getIt<GroupsRepository>());
        await tester.runAsync(groups.load);
        await tester.pumpApp(
          BlocProvider.value(value: groups, child: const ReportsPage()),
          language: language,
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(tester.takeException(), isNull);
      }

      // The last language pumped is English.

      expect(find.textContaining('PAR30: 0.00%'), findsOneWidget);
      expect(find.text('Surplus'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Balanced'), 200);
      expect(find.text('Balanced'), findsOneWidget);
      // The app shows today's books; the officials' downloads are on the web.
      await tester.scrollUntilVisible(find.textContaining('CSV, Excel or PDF'), 200);
      expect(find.text('Other dates, and downloads as CSV, Excel or PDF, are on the web.'), findsOneWidget);
    });
  });
}
