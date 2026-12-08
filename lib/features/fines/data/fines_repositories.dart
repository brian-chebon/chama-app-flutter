import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/fines/domain/fines.dart';
import 'package:dio/dio.dart';

/// [FinesRepository] over the platform's `fines` and `fine-rules`.
final class ApiFinesRepository implements FinesRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<Fine>>> fines(String groupId) => guard(() async {
    final response = await _dio.get<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/fines',
      queryParameters: {'per_page': 100},
    );
    return [for (final f in dataOf<List<Object?>>(response)) fineFromJson(f! as Map<String, dynamic>)];
  });

  @override
  Future<Result<List<FineRule>>> rules(String groupId) => guard(() async {
    final response = await _dio.get<Object?>('groups/${Uri.encodeComponent(groupId)}/fine-rules');
    return [for (final r in dataOf<List<Object?>>(response)) ruleFromJson(r! as Map<String, dynamic>)];
  });

  static Fine fineFromJson(Map<String, dynamic> json) {
    final member = json['member'] as Map<String, dynamic>;
    return Fine(
      id: json['id'] as String,
      memberId: member['id'] as String,
      memberNo: member['member_no'] as String,
      memberName: member['name'] as String,
      reason: json['reason'] as String,
      amount: Money.fromJson(json['amount']),
      paid: Money.fromJson(json['paid']),
      remaining: Money.fromJson(json['remaining']),
      status: FineStatus.fromJson(json['status'] as String),
      chargedOn: DateTime.parse(json['charged_on'] as String),
      ruleName: (json['rule'] as Map<String, dynamic>?)?['name'] as String?,
    );
  }

  static FineRule ruleFromJson(Map<String, dynamic> json) => FineRule(
    id: json['id'] as String,
    name: json['name'] as String,
    type: FineRuleType.fromJson(json['type'] as String),
    amount: json['amount'] == null ? null : Money.fromJson(json['amount']),
    rateBp: json['rate_bp'] as int?,
    scheduleName: (json['schedule'] as Map<String, dynamic>?)?['name'] as String?,
    graceDays: json['grace_days'] as int,
    active: json['active'] == true,
  );
}

/// The demo's fines: two missed meetings (one paid) and a late contribution, under the demo group's rules. What is
/// left on them is [DemoData.myFinesOwed], which home shows.
final class FakeFinesRepository extends FakeRepository implements FinesRepository {
  new(this._demo, {super.latency});

  final DemoData _demo;

  @override
  Future<Result<List<Fine>>> fines(String groupId) => respond(() {
    final membership = _demo.memberships.firstWhere((m) => m.group.id == groupId);
    final today = _demo.today;
    Fine fine(String id, String reason, int shillings, int paid, int monthsAgo, String rule) => Fine(
      id: id,
      memberId: membership.id,
      memberNo: membership.memberNo,
      memberName: _demo.user.name,
      reason: reason,
      amount: Money.ofMinor(shillings * 100),
      paid: Money.ofMinor(paid * 100),
      remaining: Money.ofMinor((shillings - paid) * 100),
      status: paid == shillings ? FineStatus.paid : FineStatus.outstanding,
      chargedOn: DateTime(today.year, today.month - monthsAgo, 6),
      ruleName: rule,
    );
    return Ok([
      fine('demo-fine-3', 'Late savings for ${today.month}/${today.year}', 100, 0, 0, 'Late savings'),
      fine('demo-fine-2', 'Absent from the monthly meeting', 200, 50, 1, 'Missed meeting'),
      fine('demo-fine-1', 'Absent from the monthly meeting', 200, 200, 2, 'Missed meeting'),
    ]);
  });

  @override
  Future<Result<List<FineRule>>> rules(String groupId) => respond(
    () => const Ok([
      FineRule(
        id: 'demo-rule-1',
        name: 'Late savings',
        type: FineRuleType.lateContribution,
        amount: Money.ofMinor(10000),
        scheduleName: 'Monthly savings',
        graceDays: 3,
        active: true,
      ),
      FineRule(
        id: 'demo-rule-2',
        name: 'Missed meeting',
        type: FineRuleType.absence,
        amount: Money.ofMinor(20000),
        graceDays: 0,
        active: true,
      ),
    ]),
  );
}
