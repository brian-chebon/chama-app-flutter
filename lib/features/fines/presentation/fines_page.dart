import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/adaptive_list_tile.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/fines/domain/fines.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Fines: what this person owes and has paid, and the group's rules (app SPEC §3). Officials see everyone's. A person
/// pays their own unpaid fines by M-Pesa from here; charging and waiving are done on the web.
class FinesPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.finesTitle)),
      body: switch (groups) {
        GroupsLoaded(:final selected) => _Fines(
          key: ValueKey(selected.group.id),
          groupId: selected.group.id,
          memberId: selected.id,
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Fines extends StatefulWidget {
  const new({required this.groupId, required this.memberId, super.key});

  final String groupId;

  /// The signed-in person's membership: only their own fines get a "Pay by M-Pesa" button.
  final String memberId;

  @override
  State<_Fines> createState() => _FinesState();
}

class _FinesState extends State<_Fines> {
  late Future<(Result<List<Fine>>, Result<List<FineRule>>)> _data = _load();

  Future<(Result<List<Fine>>, Result<List<FineRule>>)> _load() async {
    final repository = getIt<FinesRepository>();
    return (await repository.fines(widget.groupId), await repository.rules(widget.groupId));
  }

  Future<void> _reload() async {
    final next = _load();
    setState(() {
      _data = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snapshot) => switch (snapshot.data) {
      null => const LoadingView(),
      (Err(:final failure), _) ||
      (_, Err(:final failure)) => ErrorView(failure: failure, onRetry: () => unawaited(_reload())),
      (Ok(value: final fines), Ok(value: final rules)) => RefreshIndicator(
        onRefresh: _reload,
        child: _list(context, fines, rules),
      ),
    },
  );

  Widget _list(BuildContext context, List<Fine> fines, List<FineRule> rules) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    String format(Money m) => m.format(locale: l10n.localeName);
    final owed = fines.where((f) => f.status == FineStatus.outstanding).fold(Money.zero, (sum, f) => sum + f.remaining);

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        AdaptiveListTile(
          title: Text(l10n.finesOwed, style: theme.textTheme.titleMedium),
          trailing: Text(format(owed), style: theme.textTheme.titleMedium),
        ),
        if (fines.isEmpty) ListTile(title: Text(l10n.finesNone)),
        for (final fine in fines) ...[
          AdaptiveListTile(
            title: Text(fine.reason),
            subtitle: Text(
              [
                localizations.formatMediumDate(fine.chargedOn),
                ?fine.ruleName,
                if (fine.status == FineStatus.outstanding && fine.paid.isPositive)
                  l10n.finesPartPaid(format(fine.paid), format(fine.amount)),
              ].join(' · '),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(format(fine.status == FineStatus.outstanding ? fine.remaining : fine.amount)),
                Text(
                  switch (fine.status) {
                    FineStatus.outstanding => l10n.finesStatusOwed,
                    FineStatus.paid => l10n.finesStatusPaid,
                    FineStatus.waived => l10n.finesStatusWaived,
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: fine.status == FineStatus.outstanding ? theme.colorScheme.error : null,
                  ),
                ),
              ],
            ),
          ),
          if (fine.memberId == widget.memberId && fine.status == FineStatus.outstanding && fine.remaining.isPositive)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 16, end: 16, bottom: 8),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.phone_android),
                  label: Text(l10n.payByMpesa),
                  onPressed: () => unawaited(_pay(context, fine)),
                ),
              ),
            ),
        ],
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Semantics(header: true, child: Text(l10n.finesRules, style: theme.textTheme.titleSmall)),
        ),
        if (rules.isEmpty) ListTile(title: Text(l10n.finesNoRules)),
        for (final rule in rules)
          ListTile(
            title: Text(rule.name),
            subtitle: Text(_terms(rule, l10n, format)),
            trailing: rule.active ? null : Text(l10n.finesRuleOff),
          ),
      ],
    );
  }

  /// Opens the M-Pesa payment for [fine], and reloads when the person comes back: a paid fine moves to paid.
  Future<void> _pay(BuildContext context, Fine fine) async {
    await context.push(Routes.payFine(fine.id, owed: fine.remaining, title: fine.reason));
    if (mounted) {
      await _reload();
    }
  }

  static String _terms(FineRule rule, AppLocalizations l10n, String Function(Money) format) {
    final amount = switch ((rule.amount, rule.rateBp)) {
      (final a?, _) => format(a),
      (null, final bp?) => l10n.finesRate((bp / 100).toString()),
      _ => '',
    };
    return switch (rule.type) {
      FineRuleType.lateContribution => l10n.finesRuleLate(amount, rule.graceDays, rule.scheduleName ?? ''),
      FineRuleType.absence => l10n.finesRuleAbsence(amount),
      FineRuleType.lateArrival => l10n.finesRuleLateArrival(amount),
      FineRuleType.custom => amount,
    };
  }
}
