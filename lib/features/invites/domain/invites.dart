import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:flutter/foundation.dart';

/// A group's invitation waiting for this person's answer: a membership with status `invited` in the platform's
/// `GET me`. Its [id] is the membership's, and is the `<code>` in a join link (`https://<platform>/join/<id>`, SPEC §3.11).
@immutable
final class Invite {
  const new({required this.id, required this.memberNo, required this.role, required this.group});

  final String id;
  final String memberNo;
  final MembershipRole role;
  final Group group;

  @override
  bool operator ==(Object other) => other is Invite && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The platform's invites: `GET me` lists them; `POST invites/{id}/accept|decline` answers one.
abstract interface class InvitesRepository {
  Future<Result<List<Invite>>> pending();

  /// Joins the group: the membership becomes active from today.
  Future<Result<void>> accept(String inviteId);

  /// Turns the invite down. The member number is not reused; an official can invite the person again.
  Future<Result<void>> decline(String inviteId);
}
