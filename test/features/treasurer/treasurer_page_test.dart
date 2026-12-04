import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/treasurer/presentation/treasurer_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';

void main() {
  setUp(setUpDemo);
  tearDown(getIt.reset);

  Future<GroupsCubit> groups(WidgetTester tester, {required MembershipRole role}) async {
    final cubit = GroupsCubit(getIt<GroupsRepository>());
    await tester.runAsync(cubit.load);
    final membership = (cubit.state as GroupsLoaded).memberships.firstWhere((m) => m.role == role);
    cubit.select(membership.group.id);
    return cubit;
  }

  testWidgets("records a member's cash into the queue, then syncs it", (tester) async {
    final cubit = await groups(tester, role: MembershipRole.treasurer);
    await tester.pumpApp(BlocProvider.value(value: cubit, child: const TreasurerPage()));
    await tester.pumpAndSettle();

    expect(find.text('Record cash'), findsOneWidget);
    await tester.tap(find.text('Baraka Mfano'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '1,500');
    await tester.tap(find.widgetWithText(FilledButton, 'Record'));
    await tester.pumpAndSettle();

    expect(find.text('Recorded KES 1,500.00 from Baraka Mfano.'), findsOneWidget);
    expect(find.text('Queue (1)'), findsOneWidget);

    await tester.tap(find.byTooltip('Sync now'));
    await tester.pumpAndSettle();
    expect(find.text('Sent 1, rejected 0.'), findsOneWidget);
    expect(find.text('Queue (0)'), findsOneWidget);

    await tester.tap(find.text('Queue (0)'));
    await tester.pumpAndSettle();
    expect(find.text('Synced'), findsOneWidget);
    expect(find.text('0002 Baraka Mfano'), findsOneWidget);
  });

  testWidgets("refuses an amount that isn't shillings", (tester) async {
    final cubit = await groups(tester, role: MembershipRole.treasurer);
    await tester.pumpApp(BlocProvider.value(value: cubit, child: const TreasurerPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Neema Mfano'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'elfu moja');
    await tester.tap(find.widgetWithText(FilledButton, 'Record'));
    await tester.pumpAndSettle();

    expect(find.text('Enter an amount in shillings, such as 1500 or 1500.50.'), findsOneWidget);
  });

  testWidgets("tells a member it is the treasurer's screen", (tester) async {
    final cubit = await groups(tester, role: MembershipRole.member);
    await tester.pumpApp(BlocProvider.value(value: cubit, child: const TreasurerPage()));
    await tester.pumpAndSettle();

    expect(find.text('Only the treasurer records cash.'), findsOneWidget);
  });
}
