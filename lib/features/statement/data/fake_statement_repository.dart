import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';

/// The demo user's statements from [DemoData]. Anyone else's is a `NotFoundFailure`.
final class FakeStatementRepository extends FakeRepository implements StatementRepository {
  new(this._data, {super.latency});

  final DemoData _data;

  @override
  Future<Result<Statement>> memberStatement({
    required String groupId,
    required String memberId,
    DateTime? from,
    DateTime? to,
  }) => respond(() => found(_data.statement(groupId: groupId, memberId: memberId, from: from, to: to)));
}
