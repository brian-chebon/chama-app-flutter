import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/data/groups_dtos.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/invites/domain/invites.dart';
import 'package:dio/dio.dart';

/// [InvitesRepository] over the platform's `me` and `invites/*`.
final class ApiInvitesRepository implements InvitesRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<Invite>>> pending() => guard(() async {
    final me = dataOf<Map<String, dynamic>>(await _dio.get<Object?>('me'));
    return [
      for (final m in me['memberships'] as List<Object?>? ?? const [])
        if (m case final Map<String, dynamic> json when json['status'] == 'invited') inviteFromJson(json),
    ];
  });

  @override
  Future<Result<void>> accept(String inviteId) => guard(() async {
    await _dio.post<Object?>('invites/${Uri.encodeComponent(inviteId)}/accept');
  });

  @override
  Future<Result<void>> decline(String inviteId) => guard(() async {
    await _dio.post<Object?>('invites/${Uri.encodeComponent(inviteId)}/decline');
  });

  static Invite inviteFromJson(Map<String, dynamic> json) => Invite(
    id: json['id'] as String,
    memberNo: json['member_no'] as String,
    role: MembershipRole.values.asNameMap()[json['role']] ?? MembershipRole.member,
    group: GroupDto.fromJson(json['group'] as Map<String, dynamic>).toDomain(),
  );
}

/// The demo's one invite, from a SACCO the demo person isn't in yet. Answering it takes it off the list; the demo's
/// groups stay as they are.
final class FakeInvitesRepository extends FakeRepository implements InvitesRepository {
  new({List<Invite>? invites, super.latency})
    : _invites = [
        ...invites ?? const [demoInvite],
      ];

  static const demoInvite = Invite(
    id: '01je6q4m2z0000000000000099',
    memberNo: '0042',
    role: MembershipRole.member,
    group: Group(
      id: '01je6q4m2z0000000000000009',
      name: 'Tumaini SACCO',
      type: GroupType.sacco,
      locale: 'en',
      timezone: 'Africa/Nairobi',
    ),
  );

  final List<Invite> _invites;

  @override
  Future<Result<List<Invite>>> pending() => respond(() => Ok(List.unmodifiable(_invites)));

  @override
  Future<Result<void>> accept(String inviteId) => _answer(inviteId);

  @override
  Future<Result<void>> decline(String inviteId) => _answer(inviteId);

  Future<Result<void>> _answer(String inviteId) => respond(() {
    final before = _invites.length;
    _invites.removeWhere((i) => i.id == inviteId);
    return before == _invites.length ? const Err(NotFoundFailure()) : const Ok(null);
  });
}
