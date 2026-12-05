import 'package:chama_ledger/core/widgets/adaptive_list_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpTile(WidgetTester tester, double textScale) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: const Scaffold(
          body: AdaptiveListTile(
            title: Text('Fines owed'),
            subtitle: Text('Since January'),
            trailing: Text('KES 1,500.00'),
          ),
        ),
      ),
    ),
  );

  testWidgets('keeps the value beside the title at ordinary sizes', (tester) async {
    await pumpTile(tester, 1);

    expect(
      tester.getTopLeft(find.text('KES 1,500.00')).dx,
      greaterThan(tester.getTopRight(find.text('Fines owed')).dx),
    );
  });

  testWidgets('puts the value under the title and subtitle at large sizes', (tester) async {
    await pumpTile(tester, 2);

    expect(
      tester.getTopLeft(find.text('KES 1,500.00')).dy,
      greaterThan(tester.getBottomLeft(find.text('Since January')).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
