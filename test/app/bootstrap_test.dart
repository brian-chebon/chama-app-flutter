import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/bootstrap.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/flavor.dart';
import 'package:flutter_test/flutter_test.dart';

// Tests run with no --dart-define, like a build where someone forgot --dart-define-from-file.
void main() {
  tearDown(getIt.reset);

  testWidgets('the demo starts with no config at all, and registers it', (tester) async {
    await bootstrap(Flavor.demo);
    await tester.pump();

    expect(find.byType(ChamaApp), findsOneWidget);
    expect(getIt<FlavorConfig>().usesFakeData, isTrue);
  });

  for (final flavor in [Flavor.dev, Flavor.prod]) {
    testWidgets('${flavor.name} stops at launch without its config', (tester) async {
      await expectLater(bootstrap(flavor), throwsA(isA<FlavorConfigException>()));

      expect(find.byType(ChamaApp), findsNothing);
      expect(getIt.isRegistered<FlavorConfig>(), isFalse);
    });
  }
}
