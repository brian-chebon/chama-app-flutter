import 'dart:async';

import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/invites/domain/invites.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Invites waiting for this person, above home, each opening its join screen. Someone who lost the text, or whose
/// phone opened the link in the browser, finds them here. Looked up again whenever the groups reload, as answering an
/// invite does.
class PendingInvites extends StatefulWidget {
  const new({required this.repository, super.key});

  final InvitesRepository repository;

  @override
  State<PendingInvites> createState() => _PendingInvitesState();
}

class _PendingInvitesState extends State<PendingInvites> {
  List<Invite> _invites = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    // Nothing to show is the quiet answer to a failure too: home has its own error view.
    final invites = switch (await widget.repository.pending()) {
      Ok(:final value) => value,
      Err() => const <Invite>[],
    };
    if (mounted) {
      setState(() {
        _invites = invites;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BlocListener<GroupsCubit, GroupsState>(
      listenWhen: (previous, current) => current is GroupsLoaded || current is GroupsEmpty,
      listener: (context, state) => unawaited(_load()),
      child: Column(
        children: [
          for (final invite in _invites)
            Material(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: ListTile(
                leading: const Icon(Icons.mail_outline),
                title: Text(l10n.invitesBanner(invite.group.name)),
                trailing: TextButton(
                  onPressed: () => unawaited(context.push(Routes.join(invite.id))),
                  child: Text(l10n.invitesBannerAction),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
