import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:chama_ledger/features/loans/presentation/loan_page.dart';
import 'package:chama_ledger/features/loans/presentation/loans_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  Future<GroupsCubit> treasurerIn(WidgetTester tester) async {
    final cubit = GroupsCubit(getIt<GroupsRepository>());
    await tester.runAsync(cubit.load);
    cubit.select(
      (cubit.state as GroupsLoaded).memberships.firstWhere((m) => m.role == MembershipRole.treasurer).group.id,
    );
    return cubit;
  }

  testWidgets('puts what waits on this person first, then their loans and the products', (tester) async {
    final groups = await treasurerIn(tester);
    await tester.pumpApp(BlocProvider.value(value: groups, child: const LoansPage()));
    await tester.pumpAndSettle();

    expect(find.text('Waiting for you'), findsOneWidget);
    expect(find.textContaining("You're asked to guarantee"), findsOneWidget);
    expect(find.text('Recommended; needs a second official'), findsOneWidget);
    expect(find.text('My loans'), findsOneWidget);
    expect(find.text('Being repaid'), findsWidgets);
    expect(find.text('Apply for a loan'), findsOneWidget);
  });

  testWidgets('a guarantor accepts from the loan screen', (tester) async {
    final groups = await treasurerIn(tester);
    final me = (groups.state as GroupsLoaded).selected;
    final loans = await tester.runAsync(() => getIt<LoansRepository>().loans(me.group.id));
    final asked = switch (loans!) {
      Ok(:final value) => value.firstWhere((l) => l.pendingPledgeOf(me.id) != null),
      _ => throw StateError('no loans'),
    };

    await tester.pumpApp(
      BlocProvider.value(
        value: groups,
        child: LoanPage(loanId: asked.id),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('You were asked to guarantee KES 2,000.00'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
    await tester.pumpAndSettle();

    expect(find.textContaining('You were asked to guarantee'), findsNothing);
    expect(find.text('Accepted'), findsOneWidget);
  });

  testWidgets("shows a disbursed loan's schedule with the paid installment ticked", (tester) async {
    final groups = await treasurerIn(tester);
    final me = (groups.state as GroupsLoaded).selected;
    final loans = await tester.runAsync(() => getIt<LoansRepository>().loans(me.group.id));
    final mine = switch (loans!) {
      Ok(:final value) => value.firstWhere((l) => l.memberId == me.id),
      _ => throw StateError('no loans'),
    };

    await tester.pumpApp(
      BlocProvider.value(
        value: groups,
        child: LoanPage(loanId: mine.id),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byIcon(Icons.check_circle), 200);

    expect(find.text('Schedule'), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.check_circle)).semanticLabel, 'Paid');
  });

  testWidgets('offers the borrower M-Pesa on their own loan only', (tester) async {
    final groups = await treasurerIn(tester);
    final me = (groups.state as GroupsLoaded).selected;
    final loans = await tester.runAsync(() => getIt<LoansRepository>().loans(me.group.id));
    final all = switch (loans!) {
      Ok(:final value) => value,
      _ => throw StateError('no loans'),
    };

    Future<void> open(Loan loan) async {
      await tester.pumpApp(
        BlocProvider.value(
          value: groups,
          child: LoanPage(key: ValueKey(loan.id), loanId: loan.id),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open(all.firstWhere((l) => l.memberId == me.id && l.status == LoanStatus.active));
    await tester.scrollUntilVisible(find.text('Pay by M-Pesa'), 200);
    expect(find.text('Pay by M-Pesa'), findsOneWidget);

    await open(all.firstWhere((l) => l.memberId != me.id));
    expect(find.text('Pay by M-Pesa'), findsNothing);
  });
}
