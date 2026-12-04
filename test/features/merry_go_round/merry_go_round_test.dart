import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/merry_go_round/data/merry_go_round_repositories.dart';
import 'package:chama_ledger/features/merry_go_round/domain/merry_go_round.dart';
import 'package:chama_ledger/features/merry_go_round/presentation/merry_go_round_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/api_fixtures.dart';
import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';

void main() {
  test("reads the platform's documented merry-go-round", () {
    final cycle = ApiMerryGoRoundRepository.cycleFromJson(
      (apiData('merry-go-round')! as List<Object?>).first! as Map<String, dynamic>,
    );

    expect(cycle.name, '2026 rotation');
    expect(cycle.contribution, const Money.ofMinor(50000));
    expect(cycle.slots.map((s) => s.position), [1, 2, 3]);
    expect(cycle.slots.first.status, SlotStatus.paidOut);
    expect(cycle.slots.first.paidOutOn, DateTime(2026, 3, 15));
    expect(cycle.slots[1].status, SlotStatus.pending);
    expect(cycle.slots.first.amount, const Money.ofMinor(150000));
  });

  group('the screen', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    testWidgets("picks out this person's turn among the order", (tester) async {
      final groups = GroupsCubit(getIt<GroupsRepository>());
      await tester.runAsync(groups.load);
      await tester.pumpApp(BlocProvider.value(value: groups, child: const MerryGoRoundPage()));
      await tester.pumpAndSettle();

      expect(find.textContaining('rotation'), findsOneWidget);
      expect(find.textContaining('Your turn is number 4'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsWidgets);
      expect(find.textContaining('swapped places'), findsOneWidget);

      final cycles = await tester.runAsync(
        () => getIt<MerryGoRoundRepository>().cycles((groups.state as GroupsLoaded).selected.group.id),
      );
      expect(cycles, isA<Ok<List<MgrCycle>>>());
    });
  });
}
