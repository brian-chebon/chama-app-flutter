import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';

/// The demo user's groups and home numbers from [DemoData]. Another group is a `NotFoundFailure`, as on the platform.
final class FakeGroupsRepository extends FakeRepository implements GroupsRepository {
  new(this._data, {super.latency});

  final DemoData _data;

  @override
  Future<Result<List<Membership>>> memberships() => respond(() => Ok(_data.memberships));

  @override
  Future<Result<GroupSummary>> summary(String groupId) => respond(() => found(_data.summary(groupId)));
}
