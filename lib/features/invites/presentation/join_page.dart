import 'dart:async';

import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/presentation/group_switcher.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/invites/presentation/join_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Where a join link opens (`/join/<code>`, SPEC §3.11): the invite, and joining or turning it down. Joining reloads
/// the groups and opens the new one's home.
class JoinPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.joinTitle)),
      body: BlocConsumer<JoinCubit, JoinState>(
        listener: (context, state) async {
          if (state case JoinAnswered(:final invite, :final accepted)) {
            final messenger = ScaffoldMessenger.of(context);
            final groups = context.read<GroupsCubit>();
            final router = GoRouter.of(context);
            // Reloading tells home's invite list too.
            await groups.load();
            if (accepted) {
              groups.select(invite.group.id);
            }
            messenger.showSnackBar(
              SnackBar(
                content: Text(accepted ? l10n.joinAccepted(invite.group.name) : l10n.joinDeclined(invite.group.name)),
              ),
            );
            router.go(Routes.home);
          }
        },
        builder: (context, state) => switch (state) {
          JoinLoading() || JoinAnswered() => const LoadingView(),
          JoinFailed(:final failure) => ErrorView(failure: failure, onRetry: context.read<JoinCubit>().load),
          JoinNotFound() => EmptyView(
            icon: Icons.mark_email_read_outlined,
            title: l10n.joinNotFoundTitle,
            message: l10n.joinNotFoundMessage,
            actionLabel: l10n.joinGoHome,
            onAction: () => context.go(Routes.home),
          ),
          JoinShowing(:final invite, :final answering, :final failure) => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Icon(Icons.groups_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                l10n.joinInvited(invite.group.name, invite.memberNo),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(l10n.joinRole(invite.role.label(l10n)), textAlign: TextAlign.center),
              if (failure != null) ...[
                const SizedBox(height: 16),
                Text(
                  failure.localizedMessage(l10n),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: answering ? null : () => unawaited(context.read<JoinCubit>().accept()),
                child: Text(l10n.joinAccept),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: answering ? null : () => unawaited(_confirmDecline(context, invite.group.name)),
                child: Text(l10n.joinDecline),
              ),
            ],
          ),
        },
      ),
    );
  }

  Future<void> _confirmDecline(BuildContext context, String group) async {
    final cubit = context.read<JoinCubit>();
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.joinDeclineConfirm(group)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.joinDecline)),
        ],
      ),
    );
    if (sure ?? false) {
      await cubit.decline();
    }
  }
}
