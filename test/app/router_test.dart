import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/not_found_page.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/demo_app.dart';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  testWidgets('opens on home', (tester) async {
    await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
    await tester.pumpAndSettle();

    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('shows "not found" for a link it does not know, with a way home', (tester) async {
    await tester.pumpWidget(const ChamaApp(locale: Locale('en'), initialLocation: '/groups/01j-unknown/screen'));
    await tester.pumpAndSettle();

    expect(find.byType(NotFoundPage), findsOneWidget);
    expect(find.text('Page not found'), findsOneWidget);

    await tester.tap(find.text('Go to home'));
    await tester.pumpAndSettle();

    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('says "not found" in Kiswahili', (tester) async {
    await tester.pumpWidget(const ChamaApp(locale: Locale('sw'), initialLocation: '/nowhere'));
    await tester.pumpAndSettle();

    expect(find.text('Ukurasa haupatikani'), findsOneWidget);
    expect(find.text('Nenda mwanzo'), findsOneWidget);
  });
}
