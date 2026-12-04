import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/core/network/offline_banner.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/treasurer/domain/treasurer.dart';
import 'package:chama_ledger/features/treasurer/presentation/treasurer_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Recording cash at a meeting, with or without a signal (app SPEC §3, item 8). Only the treasurer records cash
/// (platform SPEC §14), so others see why the screen is empty.
class TreasurerPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groups = context.watch<GroupsCubit>().state;

    return switch (groups) {
      GroupsLoaded(:final selected) when selected.role == MembershipRole.treasurer => BlocProvider(
        key: ValueKey(selected.group.id),
        create: (context) {
          final cubit = TreasurerCubit(getIt<TreasurerRepository>(), selected.group.id);
          unawaited(cubit.load());
          return cubit;
        },
        child: const _TreasurerView(),
      ),
      GroupsLoaded() => Scaffold(
        appBar: AppBar(title: Text(l10n.treasurerTitle)),
        body: EmptyView(icon: Icons.lock_outline, title: l10n.treasurerOnly),
      ),
      _ => Scaffold(
        appBar: AppBar(title: Text(l10n.treasurerTitle)),
        body: const LoadingView(),
      ),
    };
  }
}

class _TreasurerView extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BlocConsumer<TreasurerCubit, TreasurerState>(
      listenWhen: (previous, current) =>
          current is TreasurerReady &&
          current.lastSync != null &&
          (previous as TreasurerReady?)?.lastSync != current.lastSync,
      listener: (context, state) {
        if (state case TreasurerReady(:final lastSync?)) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  lastSync.reachedServer
                      ? l10n.treasurerSynced(lastSync.sent, lastSync.rejected)
                      : l10n.treasurerSyncOffline,
                ),
              ),
            );
        }
      },
      builder: (context, state) {
        final waiting = switch (state) {
          TreasurerReady(:final queue) => queue.where((q) => q.status == QueuedCashStatus.pending).length,
          _ => 0,
        };

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text(l10n.treasurerTitle),
              actions: [
                if (state case TreasurerReady(:final syncing))
                  IconButton(
                    tooltip: l10n.treasurerSyncNow,
                    onPressed: syncing ? null : () => unawaited(context.read<TreasurerCubit>().syncNow()),
                    icon: syncing
                        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Badge(isLabelVisible: waiting > 0, label: Text('$waiting'), child: const Icon(Icons.sync)),
                  ),
              ],
              bottom: TabBar(
                tabs: [
                  Tab(text: l10n.treasurerMembersTab),
                  Tab(text: l10n.treasurerQueueTab(waiting)),
                ],
              ),
            ),
            body: Column(
              children: [
                OfflineBanner(status: getIt.isRegistered<NetworkStatus>() ? getIt<NetworkStatus>() : null),
                Expanded(
                  child: switch (state) {
                    TreasurerLoading() => const LoadingView(),
                    TreasurerFailed(:final failure) => ErrorView(
                      failure: failure,
                      onRetry: context.read<TreasurerCubit>().load,
                    ),
                    final TreasurerReady ready => TabBarView(
                      children: [
                        _MembersTab(ready: ready),
                        _QueueTab(queue: ready.queue),
                      ],
                    ),
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MembersTab extends StatelessWidget {
  const new({required this.ready});

  final TreasurerReady ready;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final book = ready.book;

    if (book.members.isEmpty || book.schedules.isEmpty) {
      return EmptyView(
        icon: Icons.people_outline,
        title: l10n.treasurerNoMembers,
        actionLabel: l10n.treasurerSyncNow,
        onAction: () => unawaited(context.read<TreasurerCubit>().load()),
      );
    }

    final schedule = book.schedules.firstWhere((s) => s.id == ready.scheduleId, orElse: () => book.schedules.first);

    return Column(
      children: [
        if (book.schedules.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in book.schedules)
                  ChoiceChip(
                    label: Text(s.name),
                    selected: s.id == schedule.id,
                    onSelected: (_) => context.read<TreasurerCubit>().selectSchedule(s.id),
                  ),
              ],
            ),
          ),
        Expanded(
          child: ListView.separated(
            itemCount: book.members.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final member = book.members[index];
              return ListTile(
                leading: CircleAvatar(child: Text(member.memberNo.substring(member.memberNo.length - 2))),
                title: Text(member.name),
                subtitle: Text(member.memberNo),
                trailing: const Icon(Icons.add_circle_outline),
                onTap: () => unawaited(_recordFor(context, member, schedule)),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _recordFor(BuildContext context, CashMember member, CashSchedule schedule) async {
    final cubit = context.read<TreasurerCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final amount = await showModalBottomSheet<(Money, DateTime)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _RecordSheet(member: member, schedule: schedule),
    );
    if (amount == null) {
      return;
    }
    final (money, receivedOn) = amount;
    if (await cubit.record(memberId: member.id, amount: money, receivedOn: receivedOn)) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.treasurerRecorded(money.format(), member.name))));
    }
  }
}

class _RecordSheet extends StatefulWidget {
  const new({required this.member, required this.schedule});

  final CashMember member;
  final CashSchedule schedule;

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  late final _amount = TextEditingController(text: (widget.schedule.amount.minor ~/ 100).toString());
  final _receivedOn = DateTime.now();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    try {
      final money = Money.parse(_amount.text.replaceAll(',', '').trim());
      if (money.minor <= 0) {
        throw const FormatException();
      }
      Navigator.of(context).pop((money, DateTime(_receivedOn.year, _receivedOn.month, _receivedOn.day)));
    } on FormatException {
      setState(() => _error = l10n.treasurerAmountInvalid);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final localizations = MaterialLocalizations.of(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${widget.member.memberNo} ${widget.member.name}', style: Theme.of(context).textTheme.titleMedium),
          Text(widget.schedule.name),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.treasurerAmount, errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text(l10n.treasurerReceivedOn(localizations.formatMediumDate(_receivedOn))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: Text(l10n.treasurerRecord)),
        ],
      ),
    );
  }
}

class _QueueTab extends StatelessWidget {
  const new({required this.queue});

  final List<QueuedCash> queue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final localizations = MaterialLocalizations.of(context);

    if (queue.isEmpty) {
      return EmptyView(icon: Icons.inbox_outlined, title: l10n.queueEmpty);
    }

    return ListView.separated(
      itemCount: queue.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = queue[index];
        final (label, icon) = switch (item.status) {
          QueuedCashStatus.pending => (l10n.queueStatusPending, Icons.schedule),
          QueuedCashStatus.sending => (l10n.queueStatusSending, Icons.upload),
          QueuedCashStatus.synced => (l10n.queueStatusSynced, Icons.cloud_done_outlined),
          QueuedCashStatus.rejected => (l10n.queueStatusRejected, Icons.error_outline),
        };
        final rejected = item.status == QueuedCashStatus.rejected;

        return ListTile(
          title: Text(item.memberLabel),
          subtitle: Text(
            [
              '${item.scheduleName} · ${localizations.formatMediumDate(item.receivedOn)}',
              if (rejected && item.error != null) item.error!,
            ].join('\n'),
          ),
          isThreeLine: rejected,
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(item.amount.format()),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: rejected ? Theme.of(context).colorScheme.error : null),
                  const SizedBox(width: 4),
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ],
          ),
          onLongPress: rejected ? () => unawaited(context.read<TreasurerCubit>().discard(item.id)) : null,
          leading: rejected
              ? IconButton(
                  tooltip: l10n.queueDiscard,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => unawaited(context.read<TreasurerCubit>().discard(item.id)),
                )
              : null,
        );
      },
    );
  }
}
