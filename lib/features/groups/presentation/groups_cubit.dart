import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'groups_cubit.freezed.dart';

@freezed
sealed class GroupsState with _$GroupsState {
  const factory loading() = GroupsLoading;

  /// [memberships] has at least one entry, and [selected] is one of them.
  const factory loaded({required List<Membership> memberships, required Membership selected}) = GroupsLoaded;

  /// Signed in, but in no group yet.
  const factory empty() = GroupsEmpty;

  const factory failed(Failure failure) = GroupsFailed;
}

/// The signed-in person's groups, and the one the screens show (the group switcher, SPEC §1).
class GroupsCubit extends Cubit<GroupsState> {
  new(this._repository) : super(const GroupsState.loading());

  final GroupsRepository _repository;

  /// Loads the groups, keeping the selected one if it is still there.
  Future<void> load() async {
    final previous = switch (state) {
      GroupsLoaded(:final selected) => selected.group.id,
      _ => null,
    };
    emit(const GroupsState.loading());

    switch (await _repository.memberships()) {
      case Ok(:final value):
        // Someone who has left a group keeps its history on the platform, but it isn't theirs to switch to.
        final memberships = [
          for (final m in value)
            if (m.status != MembershipStatus.exited) m,
        ];
        if (memberships.isEmpty) {
          emit(const GroupsState.empty());
        } else {
          final selected = memberships.where((m) => m.group.id == previous).firstOrNull ?? memberships.first;
          emit(GroupsState.loaded(memberships: memberships, selected: selected));
        }
      case Err(:final failure):
        emit(GroupsState.failed(failure));
    }
  }

  void select(String groupId) {
    if (state case GroupsLoaded(:final memberships) && final loaded) {
      if (memberships.where((m) => m.group.id == groupId).firstOrNull case final membership?) {
        emit(loaded.copyWith(selected: membership));
      }
    }
  }
}
