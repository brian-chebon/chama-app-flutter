import 'dart:async';

import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/auth/presentation/app_lock_cubit.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/group_switcher.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The home screen, for the group picked in the app bar. For now the person's role there; the Home task (SPEC §3.2)
/// brings balances, the next contribution due and recent activity.
class HomePage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: const GroupSwitcher(), actions: const [_HomeMenu()]),
      body: SafeArea(
        child: BlocBuilder<GroupsCubit, GroupsState>(
          builder: (context, state) => switch (state) {
            GroupsLoading() => const LoadingView(),
            GroupsFailed(:final failure) => ErrorView(failure: failure, onRetry: context.read<GroupsCubit>().load),
            GroupsEmpty() => EmptyView(
              icon: Icons.groups_outlined,
              title: l10n.groupsEmptyTitle,
              message: l10n.groupsEmptyMessage,
            ),
            GroupsLoaded(:final selected) => Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      l10n.homeYourRole(selected.role.label(l10n), selected.group.name),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    Text(l10n.appTagline, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          },
        ),
      ),
    );
  }
}

enum _MenuItem { loans, merryGoRound, recordCash, appLock, signOut }

/// The app lock switch and sign out, until the settings screen (SPEC §3.12) takes them over.
class _HomeMenu extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lock = context.watch<AppLockCubit>().state;

    return PopupMenuButton<_MenuItem>(
      onSelected: (item) {
        switch (item) {
          case _MenuItem.loans:
            unawaited(context.push(Routes.loans));
          case _MenuItem.merryGoRound:
            unawaited(context.push(Routes.merryGoRound));
          case _MenuItem.recordCash:
            unawaited(context.push(Routes.treasurer));
          case _MenuItem.appLock:
            final enabled = lock is AppLockUnlocked && lock.enabled;
            unawaited(context.read<AppLockCubit>().setEnabled(enabled: !enabled, reason: l10n.appLockEnableReason));
          case _MenuItem.signOut:
            context.read<AuthBloc>().add(const AuthSignOutRequested());
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: _MenuItem.loans, child: Text(l10n.loansTitle)),
        PopupMenuItem(value: _MenuItem.merryGoRound, child: Text(l10n.mgrTitle)),
        if (context.read<GroupsCubit>().state case GroupsLoaded(:final selected)
            when selected.role == MembershipRole.treasurer)
          PopupMenuItem(value: _MenuItem.recordCash, child: Text(l10n.treasurerTitle)),
        // Offered only on a phone that can check its owner.
        if (lock case AppLockUnlocked(available: true, :final enabled))
          CheckedPopupMenuItem(value: _MenuItem.appLock, checked: enabled, child: Text(l10n.appLockSetting)),
        PopupMenuItem(value: _MenuItem.signOut, child: Text(l10n.signOut)),
      ],
    );
  }
}
