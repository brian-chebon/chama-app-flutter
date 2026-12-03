import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('says "Loading" to screen readers, once, in the user\'s language', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpApp(const LoadingView(), language: 'sw');

    expect(find.bySemanticsLabel('Inapakia'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('draws the rows it is asked for', (tester) async {
    await tester.pumpApp(const LoadingView(rows: 3));

    expect(find.byType(FractionallySizedBox), findsNWidgets(6), reason: 'two lines per row');
  });

  testWidgets('pulses', (tester) async {
    await tester.pumpApp(const LoadingView());

    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('holds still when the phone asks for less motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpApp(const LoadingView());

    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('stops animating when it leaves the screen', (tester) async {
    await tester.pumpApp(const LoadingView());
    await tester.pumpApp(const SizedBox());

    expect(tester.hasRunningAnimations, isFalse);
  });
}
