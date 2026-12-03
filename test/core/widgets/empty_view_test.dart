import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('shows the title, the message and a working button', (tester) async {
    var tapped = 0;
    await tester.pumpApp(
      EmptyView(
        icon: Icons.inbox,
        title: 'No payments yet',
        message: 'Payments you make appear here.',
        actionLabel: 'Pay now',
        onAction: () => tapped++,
      ),
    );

    expect(find.text('No payments yet'), findsOneWidget);
    expect(find.text('Payments you make appear here.'), findsOneWidget);
    await tester.tap(find.text('Pay now'));
    expect(tapped, 1);
  });

  testWidgets('has no button without an action', (tester) async {
    await tester.pumpApp(const EmptyView(icon: Icons.inbox, title: 'Nothing here', actionLabel: 'Pay now'));

    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('reads the title as a heading and skips the icon', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpApp(const EmptyView(icon: Icons.inbox, title: 'Nothing here'));

    expect(tester.getSemantics(find.text('Nothing here')), matchesSemantics(label: 'Nothing here', isHeader: true));
    expect(find.bySemanticsLabel(RegExp('inbox')), findsNothing);
    semantics.dispose();
  });

  for (final brightness in brightnesses) {
    testWidgets('meets the accessibility guidelines in ${brightness.name}', (tester) async {
      await tester.pumpApp(
        EmptyView(icon: Icons.inbox, title: 'Nothing here', message: 'Not yet.', actionLabel: 'Go', onAction: () {}),
        brightness: brightness,
      );

      await tester.expectAccessible();
    });
  }

  testWidgets('scrolls rather than overflowing at 200% text on a small phone', (tester) async {
    tester.useSmallPhone(textScale: 2);
    await tester.pumpApp(
      EmptyView(
        icon: Icons.inbox,
        title: 'A long title that wraps over several lines at double size',
        message: 'And a long message under it. ' * 8,
        actionLabel: 'A button with a long label',
        onAction: () {},
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
