import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/merry_go_round/domain/merry_go_round.dart';
import 'package:dio/dio.dart';

/// [MerryGoRoundRepository] over `GET groups/{group}/merry-go-round`.
final class ApiMerryGoRoundRepository implements MerryGoRoundRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<MgrCycle>>> cycles(String groupId) => guard(() async {
    final response = await _dio.get<Object?>('groups/${Uri.encodeComponent(groupId)}/merry-go-round');
    return [for (final c in dataOf<List<Object?>>(response)) cycleFromJson(c! as Map<String, dynamic>)];
  });

  /// One cycle of the response, as the platform documents it.
  static MgrCycle cycleFromJson(Map<String, dynamic> json) {
    final schedule = json['schedule'] as Map<String, dynamic>;
    return MgrCycle(
      id: json['id'] as String,
      name: json['name'] as String,
      scheduleName: schedule['name'] as String,
      contribution: Money.fromJson(schedule['amount']),
      slots: [
        for (final s in (json['slots'] as List<Object?>).cast<Map<String, dynamic>>())
          MgrSlot(
            id: s['id'] as String,
            position: s['position'] as int,
            memberId: (s['member'] as Map<String, dynamic>)['id'] as String,
            memberNo: (s['member'] as Map<String, dynamic>)['member_no'] as String,
            memberName: (s['member'] as Map<String, dynamic>)['name'] as String,
            payoutOn: DateTime.parse(s['payout_on'] as String),
            amount: Money.fromJson(s['amount']),
            status: SlotStatus.fromJson(s['status'] as String),
            swapped: s['swapped'] == true,
            paidOutOn: switch (s['paid_out_on']) {
              final String day => DateTime.parse(day),
              _ => null,
            },
          ),
      ],
    );
  }
}

/// The demo's merry-go-round: six members at KES 1,000 a month, the demo person fourth, the first rounds paid.
final class FakeMerryGoRoundRepository extends FakeRepository implements MerryGoRoundRepository {
  new(this._demo, {super.latency});

  final DemoData _demo;

  @override
  Future<Result<List<MgrCycle>>> cycles(String groupId) => respond(() {
    final membership = _demo.memberships.firstWhere((m) => m.group.id == groupId);
    final today = _demo.today;
    final first = DateTime(today.year, today.month - 2, 15);
    final names = [
      ('demo-m-01', '0001', 'Neema Mfano'),
      ('demo-m-02', '0002', 'Baraka Mfano'),
      ('demo-m-03', '0003', 'Amani Mfano'),
      (membership.id, membership.memberNo, _demo.user.name),
      ('demo-m-04', '0004', 'Zawadi Mfano'),
      ('demo-m-05', '0005', 'Imani Mfano'),
    ];
    const pot = Money.ofMinor(600000);
    return Ok([
      MgrCycle(
        id: 'demo-mgr-1',
        name: '${today.year} rotation',
        scheduleName: 'Merry-go-round',
        contribution: const Money.ofMinor(100000),
        slots: [
          for (final (i, (id, no, name)) in names.indexed)
            MgrSlot(
              id: 'demo-slot-$i',
              position: i + 1,
              memberId: id,
              memberNo: no,
              memberName: name,
              payoutOn: DateTime(first.year, first.month + i, 15),
              amount: pot,
              status: DateTime(first.year, first.month + i, 15).isAfter(today)
                  ? SlotStatus.pending
                  : SlotStatus.paidOut,
              swapped: i == 1,
              paidOutOn: DateTime(first.year, first.month + i, 15).isAfter(today)
                  ? null
                  : DateTime(first.year, first.month + i, 15),
            ),
        ],
      ),
    ]);
  });
}
