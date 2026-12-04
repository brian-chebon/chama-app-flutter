import 'dart:async';
import 'dart:math';

import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/local_clock.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/labelled_value.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:chama_ledger/features/statement/presentation/entry_type_label.dart';
import 'package:chama_ledger/features/statement/presentation/statement_cubit.dart';
import 'package:chama_ledger/features/statement/presentation/statement_pdf_text.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The person's statement in the selected group (SPEC §3.4): each account's opening balance, its lines, money in and
/// out, and its closing balance, for dates the person picks. The list is built lazily, so a long range stays smooth on
/// a budget phone.
class StatementPage extends StatelessWidget {
  const new({required this.clock, super.key});

  /// For the last day the date picker allows: today.
  final LocalClock clock;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final membership = switch (context.watch<GroupsCubit>().state) {
      GroupsLoaded(:final selected) => selected,
      _ => null,
    };
    final statement = context.watch<StatementCubit>().state;

    return BlocListener<StatementCubit, StatementState>(
      listenWhen: (previous, current) => current is StatementLoaded && current.shareFailed,
      listener: (context, state) => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.statementShareFailed))),
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.statementTitle),
          actions: [
            if (membership != null) ...[
              IconButton(
                icon: const Icon(Icons.date_range),
                tooltip: l10n.statementChooseDates,
                onPressed: () => _chooseDates(context, membership),
              ),
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: l10n.statementShare,
                onPressed: switch (statement) {
                  StatementLoaded(:final statement, sharing: false) => () => _share(context, statement, membership),
                  _ => null,
                },
              ),
            ],
          ],
          bottom: statement is StatementLoaded && statement.sharing
              ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator())
              : null,
        ),
        body: SafeArea(
          child: switch (membership) {
            final membership? => _MemberStatement(key: ValueKey(membership.id), membership: membership),
            null => const LoadingView(),
          },
        ),
      ),
    );
  }

  void _share(BuildContext context, Statement statement, Membership membership) {
    final document = statementPdfDocument(
      statement,
      groupName: membership.group.name,
      l10n: context.l10n,
      madeOn: clock.today(),
    );
    unawaited(context.read<StatementCubit>().share(document, fileName: statementFileName(statement)));
  }

  Future<void> _chooseDates(BuildContext context, Membership membership) async {
    final cubit = context.read<StatementCubit>();
    final today = clock.today();
    final current = switch (cubit.state) {
      StatementLoaded(:final statement) => DateTimeRange(start: statement.from, end: statement.to),
      _ => null,
    };

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(membership.joinedAt.year),
      lastDate: today,
      initialDateRange: current,
      helpText: context.l10n.statementChooseDates,
    );
    if (picked != null) {
      await cubit.changeDates(picked.start, picked.end);
    }
  }
}

class _MemberStatement extends StatefulWidget {
  const new({required this.membership, super.key});

  final Membership membership;

  @override
  State<_MemberStatement> createState() => _MemberStatementState();
}

class _MemberStatementState extends State<_MemberStatement> {
  @override
  void initState() {
    super.initState();
    unawaited(context.read<StatementCubit>().load(widget.membership));
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StatementCubit>();

    return BlocBuilder<StatementCubit, StatementState>(
      builder: (context, state) => switch (state) {
        StatementLoading() => const LoadingView(),
        StatementFailed(:final failure) => ErrorView(failure: failure, onRetry: () => unawaited(cubit.retry())),
        StatementLoaded(:final statement) => _StatementList(
          statement: statement,
          groupName: widget.membership.group.name,
        ),
      },
    );
  }
}

/// The rows of the statement, flattened so [ListView.builder] only builds those on screen.
sealed class _Row {
  const new();
}

final class _Heading extends _Row {
  const new();
}

final class _Empty extends _Row {
  const new();
}

final class _AccountStart extends _Row {
  const new(this.account);

  final StatementAccount account;
}

final class _Line extends _Row {
  const new(this.line);

  final StatementLine line;
}

final class _AccountEnd extends _Row {
  const new(this.account);

  final StatementAccount account;
}

class _StatementList extends StatelessWidget {
  const new({required this.statement, required this.groupName});

  final Statement statement;
  final String groupName;

  static const double _maxContentWidth = 640;

  @override
  Widget build(BuildContext context) {
    final rows = <_Row>[
      const _Heading(),
      if (statement.accounts.isEmpty) const _Empty(),
      for (final account in statement.accounts) ...[
        _AccountStart(account),
        for (final line in account.lines) _Line(line),
        _AccountEnd(account),
      ],
    ];

    return LayoutBuilder(
      builder: (context, constraints) => ListView.builder(
        padding: EdgeInsets.symmetric(horizontal: max(16, (constraints.maxWidth - _maxContentWidth) / 2), vertical: 16),
        itemCount: rows.length,
        itemBuilder: (context, index) => switch (rows[index]) {
          _Heading() => _StatementHeading(statement: statement, groupName: groupName),
          _Empty() => Builder(
            builder: (context) => EmptyView(
              icon: Icons.event_busy_outlined,
              title: context.l10n.statementEmptyTitle,
              message: context.l10n.statementEmptyMessage,
            ),
          ),
          _AccountStart(:final account) => _AccountHeading(account: account),
          _Line(:final line) => _LineTile(line: line),
          _AccountEnd(:final account) => _AccountTotals(account: account),
        },
      ),
    );
  }
}

class _StatementHeading extends StatelessWidget {
  const new({required this.statement, required this.groupName});

  final Statement statement;
  final String groupName;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final date = DateFormat.yMMMd(l10n.localeName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(groupName, style: theme.textTheme.titleMedium),
          Text(l10n.statementMember(statement.memberName, statement.memberNo)),
          Text(
            l10n.statementPeriod(date.format(statement.from), date.format(statement.to)),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _AccountHeading extends StatelessWidget {
  const new({required this.account});

  final StatementAccount account;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(account.name, style: theme.textTheme.titleLarge)),
          const SizedBox(height: 4),
          LabelledValue(label: l10n.statementOpening, value: _format(context, account.opening)),
          const Divider(),
        ],
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const new({required this.line});

  final StatementLine line;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(line.type.icon, color: muted)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LabelledValue(
                    label: line.type.label(l10n),
                    value: _format(context, line.amount),
                    mergeSemantics: false,
                  ),
                  Text(
                    '${DateFormat.yMMMd(l10n.localeName).format(line.date)} · '
                    '${l10n.statementLineBalance(_format(context, line.balance))}',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountTotals extends StatelessWidget {
  const new({required this.account});

  final StatementAccount account;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final strong = Theme.of(context).textTheme.titleMedium;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          LabelledValue(label: l10n.statementMoneyIn, value: _format(context, account.moneyIn)),
          LabelledValue(label: l10n.statementMoneyOut, value: _format(context, account.moneyOut)),
          LabelledValue(
            label: l10n.statementClosing,
            value: _format(context, account.closing),
            labelStyle: strong,
            valueStyle: strong,
          ),
        ],
      ),
    );
  }
}

String _format(BuildContext context, Money amount) => amount.format(locale: context.l10n.localeName);
