import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('says what went wrong and retries', (tester) async {
    var retries = 0;
    await tester.pumpApp(ErrorView(failure: const NetworkFailure(), onRetry: () => retries++));

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text("Can't reach the server. Check your connection, then try again."), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retries, 1);
  });

  testWidgets('speaks Kiswahili', (tester) async {
    await tester.pumpApp(
      ErrorView(failure: const ServerFailure(), onRetry: () {}),
      language: 'sw',
    );

    expect(find.text('Hitilafu imetokea'), findsOneWidget);
    expect(find.text('Jaribu tena'), findsOneWidget);
  });

  testWidgets('offers no retry when trying again would fail the same way', (tester) async {
    await tester.pumpApp(ErrorView(failure: const ForbiddenFailure(), onRetry: () {}));

    expect(find.text("Your role in this group can't do this."), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('offers no retry when the screen gives none', (tester) async {
    await tester.pumpApp(const ErrorView(failure: NetworkFailure()));

    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('is announced to screen readers when it appears', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpApp(const ErrorView(failure: NetworkFailure()));

    expect(
      tester.getSemantics(find.text('Something went wrong')),
      matchesSemantics(label: 'Something went wrong', isHeader: true, isLiveRegion: true),
    );
    semantics.dispose();
  });

  for (final language in languages) {
    for (final brightness in brightnesses) {
      testWidgets('is accessible in $language, ${brightness.name}', (tester) async {
        await tester.pumpApp(
          ErrorView(failure: const ServerFailure(), onRetry: () {}),
          language: language,
          brightness: brightness,
        );

        await tester.expectAccessible();
      });
    }

    testWidgets('fits a small phone at 200% text in $language', (tester) async {
      tester.useSmallPhone(textScale: 2);
      await tester.pumpApp(
        ErrorView(failure: const ServerFailure(), onRetry: () {}),
        language: language,
      );

      expect(tester.takeException(), isNull);
    });
  }
}
