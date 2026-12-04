import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/data/pdf_statement_sharer.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:chama_ledger/features/statement/presentation/statement_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/demo_app.dart';
import '../../../helpers/pump_app.dart';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  Future<void> openStatement(
    WidgetTester tester, {
    String language = 'en',
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    await tester.pumpWidget(
      ChamaApp(locale: Locale(language), themeMode: themeMode, initialLocation: Routes.statement),
    );
    await tester.pumpAndSettle();
  }

  /// A screen tall enough for every row of the lazy lists to be built, so tests can find them without scrolling.
  void useTallScreen(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(800, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('opens from home, and goes back', (tester) async {
    useTallScreen(tester);
    await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('See full statement'));
    await tester.pumpAndSettle();
    expect(find.byType(StatementPage), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets("shows this year so far, each account's balances and totals", (tester) async {
    useTallScreen(tester);
    await openStatement(tester);

    expect(find.text('Neema Mfano, member 0002'), findsOneWidget);
    expect(find.text('Jan 1, 2026 to Dec 3, 2026'), findsOneWidget);
    expect(find.text('Member savings'), findsOneWidget);
    expect(find.text('Opening balance'), findsWidgets);
    expect(find.text('Nov 4, 2026 · Balance KES 10,500.00'), findsOneWidget);
    expect(find.text('Merry-go-round pot'), findsOneWidget);
    expect(find.text('Money in'), findsNWidgets(2));
    expect(find.text('Closing balance'), findsNWidgets(2));
    // Savings: KES 10,500 in this year (money in), all of it the closing balance.
    expect(find.text('KES 10,500.00'), findsNWidgets(2));
  });

  testWidgets('a deep link opens the statement of the group the person was last in: the first', (tester) async {
    await openStatement(tester, language: 'sw');

    expect(find.text('Taarifa ya akaunti'), findsOneWidget);
    expect(find.text('Umoja Women Group'), findsOneWidget);
    expect(find.text('1 Jan 2026 hadi 3 Des 2026'), findsOneWidget);
  });

  testWidgets('opens the date picker on the shown dates, and keeps them when saved', (tester) async {
    await openStatement(tester);

    await tester.tap(find.byTooltip('Choose dates'));
    await tester.pumpAndSettle();
    expect(find.text('Choose dates'), findsWidgets);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Jan 1, 2026 to Dec 3, 2026'), findsOneWidget);
  });

  testWidgets('shares the statement on screen as a PDF', (tester) async {
    await openStatement(tester);

    await tester.tap(find.byTooltip('Share as PDF'));
    await tester.pumpAndSettle();

    final (document, fileName) = (getIt<StatementSharer>() as FakeStatementSharer).shared.single;
    expect(fileName, 'statement-0002-2026-01-01-2026-12-03.pdf');
    expect(document.title, 'Statement: Umoja Women Group');
  });

  testWidgets('says when the PDF could not be made', (tester) async {
    (getIt<StatementSharer>() as FakeStatementSharer).error = Exception('no space left');
    await openStatement(tester);

    await tester.tap(find.byTooltip('Share as PDF'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't make the PDF. Please try again."), findsOneWidget);
  });

  testWidgets('says why it could not load, and tries again', (tester) async {
    final statements = getIt<StatementRepository>() as FakeStatementRepository..failure = const NetworkFailure();
    await openStatement(tester);

    expect(find.text("Can't reach the server. Check your connection, then try again."), findsOneWidget);

    statements.failure = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Member savings'), findsOneWidget);
  });

  testWidgets('reads each line as one item, and accounts as headings', (tester) async {
    useTallScreen(tester);
    final semantics = tester.ensureSemantics();
    await openStatement(tester);

    expect(find.bySemanticsLabel('Contribution\nKES 1,000.00\nNov 4, 2026 · Balance KES 10,500.00'), findsOneWidget);
    expect(tester.getSemantics(find.text('Member savings')), matchesSemantics(label: 'Member savings', isHeader: true));
    semantics.dispose();
  });

  for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('meets the accessibility guidelines in ${themeMode.name}', (tester) async {
      await openStatement(tester, themeMode: themeMode);

      await tester.expectAccessible();
    });
  }

  for (final language in languages) {
    testWidgets('fits a small phone at 200% text in $language, to the end', (tester) async {
      tester.useSmallPhone(textScale: 2);
      await openStatement(tester, language: language);

      await tester.fling(find.byType(Scrollable).last, const Offset(0, -20000), 8000);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
