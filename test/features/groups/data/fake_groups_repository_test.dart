import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/data/fake_groups_repository.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  late FakeGroupsRepository repository;

  setUp(() => repository = FakeGroupsRepository(demo, latency: Duration.zero));

  test("lists the demo user's groups", () async {
    final result = await repository.memberships();

    expect((result as Ok<List<Membership>>).value, demo.memberships);
  });

  test("gives a group's home numbers", () async {
    final groupId = demo.memberships.first.group.id;

    final result = await repository.summary(groupId);

    expect((result as Ok<GroupSummary>).value, demo.summary(groupId));
  });

  test('answers not found for a group the demo user is not in', () async {
    final result = await repository.summary('01je6q4m2z0000000000009999');

    expect(result, isA<Err<GroupSummary>>().having((e) => e.failure, 'failure', isA<NotFoundFailure>()));
  });

  test('fails with the failure it is given', () async {
    repository.failure = const ServerFailure();

    expect(await repository.memberships(), isA<Err<List<Membership>>>());
  });
}
