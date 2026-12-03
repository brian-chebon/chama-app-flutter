import 'package:bloc_test/bloc_test.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/data/fake_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

/// A groups repository that answers with whatever memberships a test gives it.
final class _Memberships implements GroupsRepository {
  new(this._memberships);

  final List<Membership> _memberships;

  @override
  Future<Result<List<Membership>>> memberships() async => Ok(_memberships);

  @override
  Future<Result<GroupSummary>> summary(String groupId) => throw UnimplementedError();
}

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  final [umoja, bidii] = demo.memberships;
  late FakeGroupsRepository repository;

  setUp(() => repository = FakeGroupsRepository(demo, latency: Duration.zero));

  blocTest<GroupsCubit, GroupsState>(
    'loads the groups and picks the first',
    build: () => GroupsCubit(repository),
    act: (cubit) => cubit.load(),
    expect: () => [
      const GroupsState.loading(),
      GroupsState.loaded(memberships: [umoja, bidii], selected: umoja),
    ],
  );

  blocTest<GroupsCubit, GroupsState>(
    'switches group',
    build: () => GroupsCubit(repository),
    seed: () => GroupsState.loaded(memberships: [umoja, bidii], selected: umoja),
    act: (cubit) => cubit.select(bidii.group.id),
    expect: () => [
      GroupsState.loaded(memberships: [umoja, bidii], selected: bidii),
    ],
  );

  blocTest<GroupsCubit, GroupsState>(
    'ignores a group the person is not in',
    build: () => GroupsCubit(repository),
    seed: () => GroupsState.loaded(memberships: [umoja, bidii], selected: umoja),
    act: (cubit) => cubit.select('not-a-group'),
    expect: () => <GroupsState>[],
  );

  blocTest<GroupsCubit, GroupsState>(
    'keeps the selected group when it reloads',
    build: () => GroupsCubit(repository),
    seed: () => GroupsState.loaded(memberships: [umoja, bidii], selected: bidii),
    act: (cubit) => cubit.load(),
    expect: () => [
      const GroupsState.loading(),
      GroupsState.loaded(memberships: [umoja, bidii], selected: bidii),
    ],
  );

  blocTest<GroupsCubit, GroupsState>(
    'leaves out groups the person has left, and is empty with none',
    build: () => GroupsCubit(_Memberships([umoja.copyWith(status: MembershipStatus.exited)])),
    act: (cubit) => cubit.load(),
    expect: () => [const GroupsState.loading(), const GroupsState.empty()],
  );

  blocTest<GroupsCubit, GroupsState>(
    'says why it could not load',
    build: () => GroupsCubit(repository..failure = const NetworkFailure()),
    act: (cubit) => cubit.load(),
    expect: () => [const GroupsState.loading(), const GroupsState.failed(NetworkFailure())],
  );
}
