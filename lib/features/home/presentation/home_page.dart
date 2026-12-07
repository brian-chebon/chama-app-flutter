import 'dart:async';
import 'dart:math';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/local_clock.dart';
import 'package:chama_ledger/core/native/home_screen_widget.dart';
import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/core/network/offline_banner.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/live_refresh.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/group_switcher.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/home/presentation/home_cubit.dart';
import 'package:chama_ledger/features/home/presentation/home_sections.dart';
import 'package:chama_ledger/features/inbox/presentation/inbox_page.dart';
import 'package:chama_ledger/features/invites/domain/invites.dart';
import 'package:chama_ledger/features/invites/presentation/pending_invites.dart';
import 'package:chama_ledger/features/monthly_notes/domain/monthly_notes.dart';
import 'package:chama_ledger/features/monthly_notes/presentation/monthly_note_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The home screen for the group picked in the app bar (SPEC §3.2): the person's balances, where each contribution
/// stands, the group's totals for officials, and recent activity. Pull down to refresh; a strip says when the phone is
/// offline.
class HomePage extends StatelessWidget {
  /// [network] drives the offline strip; the demo, which needs no network, has none. [invites] shows the invites
  /// waiting for an answer above everything else.
  const new({super.key, this.network, this.invites, this.notes});

  final NetworkStatus? network;
  final InvitesRepository? invites;

  /// The member's monthly note on home; none in tests that don't need it.
  final MonthlyNotesRepository? notes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: const GroupSwitcher(), actions: const [InboxBell(), _HomeMenu()]),
      body: SafeArea(
        child: Column(
          children: [
            OfflineBanner(status: network),
            if (invites case final invites?) PendingInvites(repository: invites),
            Expanded(
              child: BlocBuilder<GroupsCubit, GroupsState>(
                builder: (context, state) => switch (state) {
                  GroupsLoading() => const LoadingView(),
                  GroupsFailed(:final failure) => ErrorView(
                    failure: failure,
                    onRetry: context.read<GroupsCubit>().load,
                  ),
                  GroupsEmpty() => EmptyView(
                    icon: Icons.groups_outlined,
                    title: l10n.groupsEmptyTitle,
                    message: l10n.groupsEmptyMessage,
                  ),
                  // Keyed by group: switching group starts that group's home afresh.
                  GroupsLoaded(:final selected) => _GroupHome(
                    key: ValueKey(selected.id),
                    membership: selected,
                    notes: notes,
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupHome extends StatefulWidget {
  const new({required this.membership, this.notes, super.key});

  final Membership membership;
  final MonthlyNotesRepository? notes;

  @override
  State<_GroupHome> createState() => _GroupHomeState();
}

class _GroupHomeState extends State<_GroupHome> {
  /// Asked for with home's own numbers, so both arrive together.
  Future<Result<List<MonthlyNote>>>? _notes;

  @override
  void initState() {
    super.initState();
    unawaited(context.read<HomeCubit>().load(widget.membership));
    _notes = widget.notes?.mine(widget.membership.group.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final home = context.read<HomeCubit>();

    // Money counted for anyone in the group, or this person's own M-Pesa prompt, moves the numbers (SPEC §15).
    return LiveRefresh(
      groupId: widget.membership.group.id,
      groupEvents: const {'ContributionRecorded'},
      mineEvents: const {'PaymentConfirmed'},
      onEvent: () => unawaited(home.refresh()),
      child: BlocListener<HomeCubit, HomeState>(
        // New numbers go to the home-screen widget too (SPEC §3.13).
        listenWhen: (previous, current) =>
            current is HomeLoaded && (previous is! HomeLoaded || previous.summary != current.summary),
        listener: (context, state) {
          if (state case HomeLoaded(:final summary)) {
            unawaited(_showOnWidget(l10n, summary));
          }
        },
        child: BlocConsumer<HomeCubit, HomeState>(
          listenWhen: (previous, current) => current is HomeLoaded && current.refreshFailure != null,
          listener: (context, state) {
            if (state case HomeLoaded(refreshFailure: final failure?)) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(l10n.homeRefreshFailed(failure.localizedMessage(l10n)))));
            }
          },
          builder: (context, state) => switch (state) {
            HomeLoading() => const LoadingView(),
            HomeFailed(:final failure) => ErrorView(
              failure: failure,
              onRetry: () => unawaited(home.load(widget.membership)),
            ),
            HomeLoaded(:final summary, :final recent) => RefreshIndicator(
              onRefresh: home.refresh,
              child: LayoutBuilder(
                // One readable column on a tablet or the web demo.
                builder: (context, constraints) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: max(16, (constraints.maxWidth - _maxContentWidth) / 2),
                    vertical: 16,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        l10n.homeYourRole(summary.membership.role.label(l10n), summary.group.name),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    BalancesCard(balances: summary.balances),
                    if (_notes case final notes?) MonthlyNoteCard(notes: notes),
                    if (summary.contributions.isNotEmpty)
                      ContributionsCard(
                        contributions: summary.contributions,
                        onPay: (scheduleId) => unawaited(context.push(Routes.pay(scheduleId))),
                      ),
                    if (summary.approvalsWaiting case final waiting? when waiting.total > 0)
                      ApprovalsCard(waiting: waiting, onOpenLoans: () => unawaited(context.push(Routes.loans))),
                    if (summary.totals case final totals?) GroupTotalsCard(totals: totals),
                    RecentActivityCard(
                      lines: recent,
                      days: home.recentDays,
                      onSeeStatement: () => unawaited(context.push(Routes.statement)),
                    ),
                  ],
                ),
              ),
            ),
          },
        ),
      ),
    );
  }

  /// The widget hides the money while the app lock is on, as the app does.
  static Future<void> _showOnWidget(AppLocalizations l10n, GroupSummary summary) async {
    final hideAmounts = await getIt<AppLockSettings>().isEnabled();
    await getIt<HomeScreenWidget>().show(
      HomeWidgetLines.fromSummary(summary, l10n, hideAmounts: hideAmounts, now: getIt<LocalClock>().now()),
    );
  }

  static const double _maxContentWidth = 640;
}

enum _MenuItem { pay, loans, merryGoRound, meetings, fines, documents, ask, reports, recordCash, settings }

/// The group's screens, and settings (SPEC §3.12).
class _HomeMenu extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return PopupMenuButton<_MenuItem>(
      onSelected: (item) {
        switch (item) {
          case _MenuItem.pay:
            unawaited(context.push(Routes.pay()));
          case _MenuItem.loans:
            unawaited(context.push(Routes.loans));
          case _MenuItem.merryGoRound:
            unawaited(context.push(Routes.merryGoRound));
          case _MenuItem.meetings:
            unawaited(context.push(Routes.meetings));
          case _MenuItem.fines:
            unawaited(context.push(Routes.fines));
          case _MenuItem.documents:
            unawaited(context.push(Routes.documents));
          case _MenuItem.ask:
            unawaited(context.push(Routes.ask));
          case _MenuItem.reports:
            unawaited(context.push(Routes.reports));
          case _MenuItem.recordCash:
            unawaited(context.push(Routes.treasurer));
          case _MenuItem.settings:
            unawaited(context.push(Routes.settings));
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: _MenuItem.pay, child: Text(l10n.payTitle)),
        PopupMenuItem(value: _MenuItem.loans, child: Text(l10n.loansTitle)),
        PopupMenuItem(value: _MenuItem.merryGoRound, child: Text(l10n.mgrTitle)),
        PopupMenuItem(value: _MenuItem.meetings, child: Text(l10n.meetingsTitle)),
        PopupMenuItem(value: _MenuItem.fines, child: Text(l10n.finesTitle)),
        PopupMenuItem(value: _MenuItem.documents, child: Text(l10n.documentsTitle)),
        PopupMenuItem(value: _MenuItem.ask, child: Text(l10n.askTitle)),
        if (context.read<GroupsCubit>().state case GroupsLoaded(:final selected) when selected.role.isOfficial)
          PopupMenuItem(value: _MenuItem.reports, child: Text(l10n.reportsTitle)),
        if (context.read<GroupsCubit>().state case GroupsLoaded(:final selected)
            when selected.role == MembershipRole.treasurer)
          PopupMenuItem(value: _MenuItem.recordCash, child: Text(l10n.treasurerTitle)),
        PopupMenuItem(value: _MenuItem.settings, child: Text(l10n.settingsTitle)),
      ],
    );
  }
}
