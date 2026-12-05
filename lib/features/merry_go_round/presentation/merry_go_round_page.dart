import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/merry_go_round/domain/merry_go_round.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The merry-go-round's order, calendar and who has been paid, with this person's turn picked out (app SPEC §3,
/// item 6).
class MerryGoRoundPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groups = context.watch<GroupsCubit>().state;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.mgrTitle)),
      body: switch (groups) {
        GroupsLoaded(:final selected) => _Cycles(
          key: ValueKey(selected.group.id),
          groupId: selected.group.id,
          me: selected.id,
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Cycles extends StatefulWidget {
  const new({required this.groupId, required this.me, super.key});

  final String groupId;
  final String me;

  @override
  State<_Cycles> createState() => _CyclesState();
}

class _CyclesState extends State<_Cycles> {
  late Future<Result<List<MgrCycle>>> _cycles = getIt<MerryGoRoundRepository>().cycles(widget.groupId);

  Future<void> _reload() async {
    final next = getIt<MerryGoRoundRepository>().cycles(widget.groupId);
    setState(() {
      _cycles = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return FutureBuilder(
      future: _cycles,
      builder: (context, snapshot) => switch (snapshot.data) {
        null => const LoadingView(),
        Err(:final failure) => ErrorView(failure: failure, onRetry: () => unawaited(_reload())),
        Ok(:final value) when value.isEmpty => EmptyView(icon: Icons.autorenew, title: l10n.mgrNone),
        Ok(:final value) => RefreshIndicator(
          onRefresh: _reload,
          child: ListView(children: [for (final cycle in value) ..._cycle(context, cycle)]),
        ),
      },
    );
  }

  List<Widget> _cycle(BuildContext context, MgrCycle cycle) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final mine = cycle.slots.where((s) => s.memberId == widget.me).firstOrNull;

    return [
      ListTile(
        title: Text(cycle.name, style: theme.textTheme.titleMedium),
        subtitle: Text(l10n.mgrContribution(cycle.scheduleName, cycle.contribution.format())),
      ),
      if (mine != null)
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              mine.status == SlotStatus.paidOut
                  ? l10n.mgrYouWerePaid(
                      mine.amount.format(),
                      localizations.formatMediumDate(mine.paidOutOn ?? mine.payoutOn),
                    )
                  : l10n.mgrYourTurn(
                      mine.position,
                      localizations.formatMediumDate(mine.payoutOn),
                      mine.amount.format(),
                    ),
              style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
            ),
          ),
        ),
      for (final slot in cycle.slots)
        ListTile(
          selected: slot.memberId == widget.me,
          leading: CircleAvatar(child: Text('${slot.position}')),
          title: Text('${slot.memberNo} ${slot.memberName}'),
          subtitle: Text(
            [localizations.formatMediumDate(slot.payoutOn), if (slot.swapped) l10n.mgrSwapped].join(' · '),
          ),
          trailing: switch (slot.status) {
            SlotStatus.paidOut => Icon(
              Icons.check_circle,
              color: theme.colorScheme.primary,
              semanticLabel: l10n.mgrPaid,
            ),
            SlotStatus.skipped => Text(l10n.mgrSkipped),
            SlotStatus.pending => Text(slot.amount.format()),
          },
        ),
      const Divider(),
    ];
  }
}
