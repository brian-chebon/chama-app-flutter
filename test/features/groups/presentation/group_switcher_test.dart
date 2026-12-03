import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/features/groups/presentation/group_switcher.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/demo_app.dart';
import '../../../helpers/pump_app.dart';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  Future<void> openApp(WidgetTester tester, {String language = 'en', ThemeMode themeMode = ThemeMode.light}) async {
    await tester.pumpWidget(ChamaApp(locale: Locale(language), themeMode: themeMode));
    await tester.pumpAndSettle();
  }

  testWidgets('opens on the first group, showing the role there', (tester) async {
    await openApp(tester);

    expect(find.text('Umoja Women Group'), findsOneWidget);
    expect(find.text('Treasurer in Umoja Women Group'), findsOneWidget);
  });

  testWidgets('switches to another group', (tester) async {
    await openApp(tester);

    await tester.tap(find.byTooltip('Switch group'));
    await tester.pumpAndSettle();
    expect(find.text('Your groups'), findsOneWidget);

    await tester.tap(find.text('Bidii Welfare'));
    await tester.pumpAndSettle();

    expect(find.text('Member in Bidii Welfare'), findsOneWidget);
    expect(find.text('Your groups'), findsNothing);
  });

  testWidgets('names roles in Kiswahili', (tester) async {
    await openApp(tester, language: 'sw');

    expect(find.text('Mweka hazina katika Umoja Women Group'), findsOneWidget);
  });

  for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('home and the group list meet the accessibility guidelines in ${themeMode.name}', (tester) async {
      await openApp(tester, themeMode: themeMode);
      await tester.expectAccessible();

      await tester.tap(find.byTooltip('Switch group'));
      await tester.pumpAndSettle();
      await tester.expectAccessible();
    });
  }

  for (final language in languages) {
    testWidgets('home and the group list fit a small phone at 200% text in $language', (tester) async {
      tester.useSmallPhone(textScale: 2);
      await openApp(tester, language: language);
      expect(tester.takeException(), isNull);

      expect(tester.element(find.byType(HomePage)).read<GroupsCubit>().state, isA<GroupsLoaded>());
      await tester.tap(find.descendant(of: find.byType(GroupSwitcher), matching: find.byType(TextButton)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
