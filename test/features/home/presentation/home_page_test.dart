import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/core/network/offline_banner.dart';
import 'package:chama_ledger/core/widgets/labelled_value.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/demo_app.dart';
import '../../../helpers/pump_app.dart';
import '../../../support/fake_http.dart';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  Future<void> openApp(WidgetTester tester, {String language = 'en', ThemeMode themeMode = ThemeMode.light}) async {
    await tester.pumpWidget(ChamaApp(locale: Locale(language), themeMode: themeMode));
    await tester.pumpAndSettle();
  }

  Future<void> switchTo(WidgetTester tester, String group) async {
    await tester.tap(find.byTooltip('Switch group'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(group));
    await tester.pumpAndSettle();
  }

  FakeStatementRepository statements() => getIt<StatementRepository>() as FakeStatementRepository;

  testWidgets("shows the treasurer's savings, arrears and the group's totals", (tester) async {
    await openApp(tester);

    expect(find.text('Treasurer in Umoja Women Group'), findsOneWidget);
    expect(find.text('KES 10,500.00'), findsOneWidget);
    // The demo's loan and fines, as the Loans and Fines screens show them.
    expect(find.text('KES 19,546.72'), findsOneWidget);
    expect(find.text('Fines owed'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('KES 500.00 in arrears'), 200);
    expect(find.text('Next: KES 1,000.00 due Sat, Dec 5'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Loans to approve'), 200);
    expect(find.text('2 requests wait for you'), findsOneWidget);
    expect(find.text('Payments to allocate'), findsOneWidget);
    expect(find.text('Decide these on the web.'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Receipts to match'), 200);
    expect(find.text('Group totals'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    expect(
      find.descendant(of: find.widgetWithText(LabelledValue, 'Receipts to match'), matching: find.text('KES 250.00')),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(find.text('Recent activity'), 200);
    expect(find.text('Merry-go-round contribution'), findsWidgets);
  });

  testWidgets("reads each amount with its label, and the money's headings as headings", (tester) async {
    final semantics = tester.ensureSemantics();
    await openApp(tester);

    expect(find.bySemanticsLabel('My savings\nKES 10,500.00'), findsOneWidget);
    expect(find.bySemanticsLabel('Loan balance\nKES 19,546.72'), findsOneWidget);
    expect(find.bySemanticsLabel('Fines owed\nKES 250.00'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Contributions'), 200);
    expect(tester.getSemantics(find.text('Contributions')), matchesSemantics(label: 'Contributions', isHeader: true));
    await tester.scrollUntilVisible(find.text('Recent activity'), 200);
    expect(find.bySemanticsLabel('Contribution\nKES 1,000.00\nNov 4 · Member savings'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets("a member's home has no group totals, and shows what is in arrears", (tester) async {
    await openApp(tester);
    await switchTo(tester, 'Bidii Welfare');

    expect(find.text('Member in Bidii Welfare'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('KES 600.00 in arrears'), 200);
    await tester.scrollUntilVisible(find.text('Recent activity'), 200);
    expect(find.text('Group totals'), findsNothing);
    expect(find.textContaining('wait for you'), findsNothing);
  });

  testWidgets('offers the reports to officials only', (tester) async {
    await openApp(tester);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    expect(find.text('Reports'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await switchTo(tester, 'Bidii Welfare');
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    expect(find.text('Reports'), findsNothing);
  });

  testWidgets('says why home could not load, and tries again', (tester) async {
    statements().failure = const ServerFailure();
    await openApp(tester);

    expect(find.text('Something went wrong on our side. Please try again shortly.'), findsOneWidget);

    statements().failure = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('KES 10,500.00'), findsOneWidget);
  });

  testWidgets('pull to refresh keeps the numbers when it fails, and says why', (tester) async {
    await openApp(tester);
    statements().failure = const NetworkFailure();

    await tester.fling(find.text('My savings'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't refresh. Can't reach the server. Check your connection, then try again."),
      findsOneWidget,
    );
    expect(find.text('KES 10,500.00'), findsOneWidget);
  });

  testWidgets('says when the phone is offline, above the numbers it still shows', (tester) async {
    getIt.registerSingleton<NetworkStatus>(FakeNetworkStatus()..online = false);
    await openApp(tester);

    expect(find.byType(OfflineBanner), findsOneWidget);
    expect(find.textContaining("You're offline."), findsOneWidget);
    expect(find.text('KES 10,500.00'), findsOneWidget);
  });

  for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets("a member's home meets the accessibility guidelines in ${themeMode.name}", (tester) async {
      await openApp(tester, themeMode: themeMode);
      await switchTo(tester, 'Bidii Welfare');

      await tester.expectAccessible();
    });
  }

  for (final language in languages) {
    testWidgets("the treasurer's whole home fits a small phone at 200% text in $language", (tester) async {
      tester.useSmallPhone(textScale: 2);
      await openApp(tester, language: language);

      await tester.fling(find.byType(Scrollable).last, const Offset(0, -10000), 5000);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
