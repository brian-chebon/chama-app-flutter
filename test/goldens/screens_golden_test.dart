@Tags(['golden'])
library;

import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/demo_app.dart';
import '../helpers/pump_app.dart';

// Golden baselines (SPEC §11): the main screens with the demo's data on a 360 × 640 dp phone, light and dark. A
// change to how a screen looks fails here until the images are made again on purpose:
//
//   TZ=Africa/Nairobi flutter test --update-goldens --tags golden
//
// and the new images are reviewed in the pull request like any other change. Run them in Nairobi time, as CI does:
// the meetings screen prints times in the phone's timezone. Text is drawn in the test font (boxes), so the images show
// layout, colour and spacing rather than words.

void main() {
  final screens = {
    'home': Routes.home,
    'loans': Routes.loans,
    'fines': Routes.fines,
    'pay': Routes.pay(),
    'meetings': Routes.meetings,
    'settings': Routes.settings,
  };

  setUp(setUpDemo);
  tearDown(getIt.reset);

  for (final MapEntry(key: name, value: path) in screens.entries) {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('$name, ${themeMode.name}', (tester) async {
        tester.useSmallPhone();
        await tester.pumpWidget(ChamaApp(locale: const Locale('en'), themeMode: themeMode, initialLocation: path));
        await tester.pumpAndSettle();

        await expectLater(find.byType(ChamaApp), matchesGoldenFile('images/${name}_${themeMode.name}.png'));
      });
    }
  }
}
