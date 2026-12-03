import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/groups/presentation/group_switcher.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The home screen, for the group picked in the app bar. For now the person's role there; the Home task (SPEC §3.2)
/// brings balances, the next contribution due and recent activity.
class HomePage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: const GroupSwitcher(),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: l10n.signOut,
            onPressed: () => context.read<AuthBloc>().add(const AuthSignOutRequested()),
          ),
        ],
      ),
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
