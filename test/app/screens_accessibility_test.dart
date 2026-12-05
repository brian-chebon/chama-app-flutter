import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/features/invites/data/invites_repositories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/demo_app.dart';
import '../helpers/pump_app.dart';

// Every screen in the home menu, on a budget phone (360 × 640 dp) at the phone's text size and at 200%, in both themes:
// 48 dp tap targets, labelled buttons and AA contrast (SPEC §8), and no overflow, which fails the test by itself.

void main() {
  final screens = {
    'settings': Routes.settings,
    'close account': Routes.closeAccount,
    'join': Routes.join(FakeInvitesRepository.demoInvite.id),
    'inbox': Routes.inbox,
    'fines': Routes.fines,
    'meetings': Routes.meetings,
    'loans': Routes.loans,
    'merry-go-round': Routes.merryGoRound,
    'reports': Routes.reports,
  };

  setUp(setUpDemo);
  tearDown(getIt.reset);

  for (final MapEntry(key: name, value: path) in screens.entries) {
    for (final textScale in [1.0, 2.0]) {
      for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('$name at ${(textScale * 100).round()}% text, ${themeMode.name}', (tester) async {
          tester.useSmallPhone(textScale: textScale);
          await tester.pumpWidget(ChamaApp(locale: const Locale('en'), themeMode: themeMode, initialLocation: path));
          await tester.pumpAndSettle();

          await tester.expectAccessible();
        });
      }
    }
  }
}
