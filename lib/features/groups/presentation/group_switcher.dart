import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The app bar title: the selected group's name. With more than one group it opens the list to switch (SPEC §1).
class GroupSwitcher extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BlocBuilder<GroupsCubit, GroupsState>(
      builder: (context, state) => switch (state) {
        GroupsLoaded(:final memberships, :final selected) when memberships.length > 1 => Tooltip(
          message: l10n.groupSwitcherTooltip,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              textStyle: Theme.of(context).textTheme.titleLarge,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => _showGroups(context, memberships, selected),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(selected.group.name, overflow: TextOverflow.ellipsis)),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
        GroupsLoaded(:final selected) => Text(selected.group.name, overflow: TextOverflow.ellipsis),
        _ => Text(l10n.appTitle),
      },
    );
  }

  Future<void> _showGroups(BuildContext context, List<Membership> memberships, Membership selected) {
    final cubit = context.read<GroupsCubit>();

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Semantics(
                header: true,
                child: Text(context.l10n.groupSwitcherTitle, style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
            for (final membership in memberships)
              ListTile(
                title: Text(membership.group.name),
                subtitle: Text(membership.role.label(context.l10n)),
                selected: membership == selected,
                trailing: membership == selected ? const Icon(Icons.check) : null,
                onTap: () {
                  cubit.select(membership.group.id);
                  Navigator.of(sheetContext).pop();
                },
              ),
          ],
        ),
      ),
    );
  }
}

extension MembershipRoleLabel on MembershipRole {
  String label(AppLocalizations l10n) => switch (this) {
    MembershipRole.member => l10n.roleMember,
    MembershipRole.treasurer => l10n.roleTreasurer,
    MembershipRole.secretary => l10n.roleSecretary,
    MembershipRole.chairperson => l10n.roleChairperson,
  };
}
