import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  final membership = demo.memberships.first;
  late FakeStatementRepository repository;

  setUp(() => repository = FakeStatementRepository(demo, latency: Duration.zero));

  test("gives the demo user's statement for the range", () async {
    final result = await repository.memberStatement(
      groupId: membership.group.id,
      memberId: membership.id,
      from: DateTime(2026, 3),
      to: DateTime(2026, 3, 31),
    );

    final statement = (result as Ok<Statement>).value;
    expect(statement.memberNo, membership.memberNo);
    expect(statement.from, DateTime(2026, 3));
    expect(statement.to, DateTime(2026, 3, 31));
  });

  test("answers not found for someone else's statement", () async {
    final result = await repository.memberStatement(groupId: membership.group.id, memberId: 'someone-else');

    expect(result, isA<Err<Statement>>().having((e) => e.failure, 'failure', isA<NotFoundFailure>()));
  });
}
