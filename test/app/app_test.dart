import 'package:chama_ledger/app/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _englishTagline = 'Balances, payments, loans and meetings for your chama.';
const _kiswahiliTagline = 'Salio, malipo, mikopo na mikutano ya chama chako.';

void main() {
  group('ChamaApp', () {
    testWidgets('speaks English', (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('en')));

      expect(find.text('Chama Ledger'), findsOneWidget);
      expect(find.text(_englishTagline), findsOneWidget);
    });

    testWidgets("speaks Kiswahili, Material's own strings included", (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('sw')));

      expect(find.text(_kiswahiliTagline), findsOneWidget);
      // Fails with "No MaterialLocalizations found" if the app uses AppLocalizations.localizationsDelegates.
      final context = tester.element(find.byType(Scaffold));
      expect(MaterialLocalizations.of(context).okButtonLabel, 'Sawa');
    });

    testWidgets("follows the phone's language", (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('sw', 'KE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(const ChamaApp());

      expect(find.text(_kiswahiliTagline), findsOneWidget);
    });

    testWidgets("falls back to English for a language it doesn't have", (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fr')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(const ChamaApp());

      expect(find.text(_englishTagline), findsOneWidget);
    });

    testWidgets('meets the accessibility guidelines', (tester) async {
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(const ChamaApp(locale: Locale('en')));

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });

    for (final language in ['en', 'sw']) {
      testWidgets('fits a small phone at 200% text in $language', (tester) async {
        // 360 x 640 dp, a common budget Android screen.
        tester.view
          ..physicalSize = const Size(720, 1280)
          ..devicePixelRatio = 2;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(ChamaApp(locale: Locale(language)));

        // An overflow is reported as an exception.
        expect(tester.takeException(), isNull);
      });
    }
  });
}
