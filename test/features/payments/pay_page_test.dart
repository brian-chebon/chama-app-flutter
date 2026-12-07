import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/payments/data/payments_repositories.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:chama_ledger/features/payments/presentation/pay_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  /// The demo's M-Pesa, answering after [answerAfter].
  Future<void> phoneAnswersAfter(Duration answerAfter, {Map<String, String> names = const {}}) async {
    await getIt.unregister<PaymentsRepository>();
    getIt.registerSingleton<PaymentsRepository>(
      FakePaymentsRepository(getIt<DemoData>(), answerAfter: answerAfter, names: names, latency: Duration.zero),
    );
  }

  Future<void> openPay(WidgetTester tester, {String? scheduleId}) async {
    final groups = GroupsCubit(getIt<GroupsRepository>());
    await tester.runAsync(groups.load);
    await tester.pumpApp(
      BlocProvider.value(
        value: groups,
        child: PayPage(scheduleId: scheduleId),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester, String amount) async {
    await tester.enterText(find.widgetWithText(TextField, 'Amount (KES)'), amount);
    await tester.tap(find.text('Send the M-Pesa prompt'));
  }

  testWidgets('pays a contribution and shows the receipt', (tester) async {
    await phoneAnswersAfter(Duration.zero);
    await openPay(tester);

    expect(find.text('Pay towards'), findsOneWidget);
    await send(tester, '500');
    await tester.pumpAndSettle();

    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('KES 500.00 towards Monthly savings.'), findsOneWidget);
    expect(find.text('M-Pesa receipt TLDEMO0001'), findsOneWidget);
  });

  testWidgets('preselects the contribution the home screen asked for', (tester) async {
    await phoneAnswersAfter(Duration.zero);
    final groups = GroupsCubit(getIt<GroupsRepository>());
    await tester.runAsync(groups.load);
    final membership = (groups.state as GroupsLoaded).selected;
    final second = getIt<DemoData>().summary(membership.group.id)!.contributions.last;

    await tester.pumpApp(
      BlocProvider.value(
        value: groups,
        child: PayPage(scheduleId: second.scheduleId),
      ),
    );
    await tester.pumpAndSettle();
    await send(tester, '100');
    await tester.pumpAndSettle();

    expect(find.text('KES 100.00 towards ${second.scheduleName}.'), findsOneWidget);
  });

  Future<void> openDue(WidgetTester tester, PaymentTarget target, Money owed, String title) async {
    final groups = GroupsCubit(getIt<GroupsRepository>());
    await tester.runAsync(groups.load);
    await tester.pumpApp(
      BlocProvider.value(
        value: groups,
        child: PayDuePage(target: target, owed: owed, title: title),
      ),
    );
    await tester.pumpAndSettle();
  }

  String amountField(WidgetTester tester) =>
      tester.widget<TextField>(find.widgetWithText(TextField, 'Amount (KES)')).controller!.text;

  testWidgets('pays part of a fine, never more than is owed on it', (tester) async {
    await phoneAnswersAfter(Duration.zero, names: {'demo-fine-2': 'Fine: Absent from the monthly meeting'});
    await openDue(
      tester,
      const PaymentTarget.fine('demo-fine-2'),
      const Money.ofMinor(15000),
      'Absent from the monthly meeting',
    );

    expect(find.text('Absent from the monthly meeting'), findsOneWidget);
    expect(find.text('Still owed: KES 150.00'), findsOneWidget);
    expect(Money.parse(amountField(tester)), const Money.ofMinor(15000));

    await send(tester, '200');
    await tester.pumpAndSettle();
    expect(find.text('Enter whole shillings, up to KES 150.00.'), findsOneWidget);

    await send(tester, '100');
    await tester.pumpAndSettle();
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('KES 100.00 towards Fine: Absent from the monthly meeting.'), findsOneWidget);
  });

  testWidgets("suggests whole shillings, and caps a loan repayment at M-Pesa's limit", (tester) async {
    await phoneAnswersAfter(Duration.zero);
    await openDue(tester, const PaymentTarget.loan('l1'), const Money.ofMinor(30000050), 'Repayment on your loan');

    expect(find.text('Still owed: KES 300,000.50'), findsOneWidget);
    expect(Money.parse(amountField(tester)), const Money.ofMinor(25000000));

    await send(tester, '250001');
    await tester.pumpAndSettle();
    expect(find.text('Enter whole shillings, up to KES 250,000.00.'), findsOneWidget);
  });

  testWidgets('shows how M-Pesa refused, and starts again', (tester) async {
    await phoneAnswersAfter(Duration.zero);
    await openPay(tester);

    await send(tester, '80000');
    await tester.pumpAndSettle();

    expect(find.text('Not paid'), findsOneWidget);
    expect(find.text('The balance is insufficient for the transaction.'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Send the M-Pesa prompt'), findsOneWidget);
  });

  testWidgets('checks the amount before sending anything', (tester) async {
    await phoneAnswersAfter(Duration.zero);
    await openPay(tester);

    await send(tester, '12.50');
    await tester.pumpAndSettle();

    expect(find.text('Enter whole shillings, from 1 to 250,000.'), findsOneWidget);
    expect(find.text('Paid'), findsNothing);
  });

  testWidgets('waits for the phone, and the person can stop waiting', (tester) async {
    await phoneAnswersAfter(const Duration(hours: 1));
    await openPay(tester);

    await send(tester, '500');
    // The send, its answer, and the frame that shows it. (The spinner never settles.)
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('Check your phone'), findsOneWidget);
    expect(find.text('Type your M-Pesa PIN on the prompt to pay KES 500.00 towards Monthly savings.'), findsOneWidget);

    await tester.tap(find.text('Stop waiting'));
    await tester.pump();
    expect(find.text('Send the M-Pesa prompt'), findsOneWidget);
    // Let the poll already on its way finish, so no timer outlives the test.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the form meets the accessibility guidelines on a small phone, in Kiswahili too', (tester) async {
    tester.useSmallPhone();
    for (final language in languages) {
      final groups = GroupsCubit(getIt<GroupsRepository>());
      await tester.runAsync(groups.load);
      await tester.pumpApp(
        BlocProvider.value(value: groups, child: const PayPage()),
        language: language,
      );
      await tester.pumpAndSettle();

      await tester.expectAccessible();
      expect(tester.takeException(), isNull);
    }
  });
}
