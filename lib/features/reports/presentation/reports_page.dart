import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/reports/domain/reports.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The group's books for officials (the platform's SPEC §19): the loan portfolio with PAR30, income since 1 January,
/// the balance sheet and the trial balance, as of today. Other dates and the CSV, Excel and PDF downloads are on the web,
/// and the footer says so; an `export_ready` inbox message opens here.
class ReportsPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.reportsTitle)),
      body: switch (groups) {
        GroupsLoaded(:final selected) => _Reports(key: ValueKey(selected.group.id), groupId: selected.group.id),
        _ => const LoadingView(),
      },
    );
  }
}

class _Reports extends StatefulWidget {
  const new({required this.groupId, super.key});

  final String groupId;

  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  late Future<Result<GroupReports>> _reports = getIt<ReportsRepository>().reports(widget.groupId);

  Future<void> _reload() async {
    final next = getIt<ReportsRepository>().reports(widget.groupId);
    setState(() {
      _reports = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _reports,
    builder: (context, snapshot) => switch (snapshot.data) {
      null => const LoadingView(),
      Err(:final failure) => ErrorView(failure: failure, onRetry: () => unawaited(_reload())),
      Ok(:final value) => RefreshIndicator(onRefresh: _reload, child: _list(context, value)),
    },
  );

  Widget _list(BuildContext context, GroupReports reports) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    String format(Money m) => m.format(locale: l10n.localeName);
    final date = MaterialLocalizations.of(context).formatMediumDate(reports.asOf);

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Text(text, style: theme.textTheme.titleMedium),
    );
    Widget row(String label, Money amount, {bool total = false}) => ListTile(
      dense: true,
      title: Text(label, style: total ? const TextStyle(fontWeight: FontWeight.bold) : null),
      trailing: Text(format(amount), style: total ? const TextStyle(fontWeight: FontWeight.bold) : null),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(l10n.reportsAsOf(date), style: theme.textTheme.bodySmall),
        ),
        heading(l10n.reportsLoanPortfolio),
        ListTile(
          title: Text(l10n.reportsLoans(reports.loans, format(reports.loansOutstanding))),
          subtitle: Text(l10n.reportsPar30((reports.par30BasisPoints / 100).toStringAsFixed(2))),
        ),
        heading(l10n.reportsIncomeStatement),
        for (final line in reports.income) row(line.name, line.amount),
        for (final line in reports.expenses) row(line.name, line.amount),
        row(l10n.reportsSurplus, reports.surplus, total: true),
        heading(l10n.reportsBalanceSheet),
        for (final line in reports.assets) row(line.name, line.amount),
        row(l10n.reportsTotalAssets, reports.totalAssets, total: true),
        for (final line in reports.funding) row(line.name, line.amount),
        row(l10n.reportsSurplusToDate, reports.surplusToDate),
        row(l10n.reportsTotalFunding, reports.totalFunding, total: true),
        heading(l10n.reportsTrialBalance),
        ListTile(
          leading: Icon(
            reports.balanced ? Icons.check_circle : Icons.error,
            color: reports.balanced ? theme.colorScheme.primary : theme.colorScheme.error,
          ),
          title: Text(reports.balanced ? l10n.reportsBalanced : l10n.reportsOutOfBalance),
          subtitle: Text(l10n.reportsDebitsCredits(format(reports.totalDebit), format(reports.totalCredit))),
        ),
        ListTile(
          leading: const Icon(Icons.open_in_browser),
          title: Text(l10n.reportsOnTheWeb, style: theme.textTheme.bodySmall),
        ),
      ],
    );
  }
}
