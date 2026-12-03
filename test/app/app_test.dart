import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/demo_app.dart';
import '../helpers/pump_app.dart';

const _englishTagline = 'Balances, payments, loans and meetings for your chama.';
const _kiswahiliTagline = 'Salio, malipo, mikopo na mikutano ya chama chako.';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  group('ChamaApp', () {
    testWidgets('speaks English', (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
      await tester.pumpAndSettle();

      expect(find.text('Umoja Women Group'), findsOneWidget);
      expect(find.text(_englishTagline), findsOneWidget);
    });

    testWidgets("speaks Kiswahili, Material's own strings included", (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('sw')));
      await tester.pumpAndSettle();

      expect(find.text(_kiswahiliTagline), findsOneWidget);
      // Fails with "No MaterialLocalizations found" if the app uses AppLocalizations.localizationsDelegates.
      final context = tester.element(find.byType(Scaffold));
      expect(MaterialLocalizations.of(context).okButtonLabel, 'Sawa');
    });

    testWidgets("follows the phone's language", (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('sw', 'KE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(const ChamaApp());
      await tester.pumpAndSettle();

      expect(find.text(_kiswahiliTagline), findsOneWidget);
    });

    testWidgets("falls back to English for a language it doesn't have", (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fr')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(const ChamaApp());
      await tester.pumpAndSettle();

      expect(find.text(_englishTagline), findsOneWidget);
    });

    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('meets the accessibility guidelines in ${themeMode.name}', (tester) async {
        await tester.pumpWidget(ChamaApp(locale: const Locale('en'), themeMode: themeMode));
        await tester.pumpAndSettle();

        await tester.expectAccessible();
      });
    }

    testWidgets('uses the brand colour in Material 3, light and dark', (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('en'), themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();
      final theme = Theme.of(tester.element(find.byType(Scaffold)));

      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme, ColorScheme.fromSeed(seedColor: brandSeed, brightness: Brightness.dark));
      expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded, reason: '48 dp targets on the web demo too');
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
        await tester.pumpAndSettle();

        // An overflow is reported as an exception.
        expect(tester.takeException(), isNull);
      });
    }
  });
}
