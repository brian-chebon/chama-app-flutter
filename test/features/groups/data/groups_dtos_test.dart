import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/groups/data/groups_dtos.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/api_fixtures.dart';

void main() {
  group('GET groups', () {
    test('reads each membership and its group', () {
      final memberships = [
        for (final json in apiData('groups.index')! as List<Object?>)
          MembershipDto.fromJson(json! as Map<String, dynamic>).toDomain(),
      ];

      expect(memberships, hasLength(1));
      final membership = memberships.single;
      expect(membership.memberNo, '0001');
      expect(membership.role, MembershipRole.chairperson);
      expect(membership.status, MembershipStatus.active);
      expect(membership.joinedAt, DateTime(2026));
      expect(membership.group.name, 'Umoja Women Group');
      expect(membership.group.type, GroupType.chama);
      expect(membership.group.timezone, 'Africa/Nairobi');
    });

    test('treats a role or status the app does not know as the least it can be', () {
      final json = (apiData('groups.index')! as List<Object?>).single! as Map<String, dynamic>
        ..['role'] = 'auditor'
        ..['status'] = 'archived';
      (json['group'] as Map<String, dynamic>)['type'] = 'investment_club';

      final membership = MembershipDto.fromJson(json).toDomain();

      expect(membership.role, MembershipRole.member);
      expect(membership.role.isOfficial, isFalse);
      expect(membership.status, MembershipStatus.suspended);
      expect(membership.group.type, GroupType.chama);
    });
  });

  group('GET groups/{group}', () {
    test('reads the member balances and standing', () {
      final summary = GroupSummaryDto.fromJson(apiObject('groups.show')).toDomain();

      expect(summary.group.id, summary.membership.group.id);
      expect(summary.balances.savings, Money.zero);
      final standing = summary.contributions.single;
      expect(standing.scheduleName, 'Monthly savings');
      expect(standing.expected, const Money.ofMinor(400000));
      expect(standing.arrears, const Money.ofMinor(400000));
      expect(standing.nextDueOn, DateTime(2026, 5, 5));
      expect(standing.nextDueAmount, const Money.ofMinor(100000));
    });

    test('reads the requests waiting for an official, an empty list of kinds as none', () {
      final none = GroupSummaryDto.fromJson(apiObject('groups.show')).toDomain().approvalsWaiting!;
      expect(none.total, 0);
      expect(none.byKind, isEmpty);

      final json = apiObject('groups.show')
        ..['approvals_waiting'] = {
          'total': 3,
          'by_action': {'loan_approval': 1, 'receipt_allocation': 1, 'something_new': 1},
        };
      final waiting = GroupSummaryDto.fromJson(json).toDomain().approvalsWaiting!;

      expect(waiting.total, 3);
      expect(waiting.byKind, {ApprovalKind.loanApproval: 1, ApprovalKind.receiptAllocation: 1, ApprovalKind.other: 1});
    });

    test('reads a schedule with no next due date', () {
      final json = apiObject('groups.show');
      ((json['my_contributions'] as List<Object?>).single! as Map<String, dynamic>)['next_due'] = null;

      expect(GroupSummaryDto.fromJson(json).toDomain().contributions.single.nextDueOn, isNull);
    });

    test("reads the official's group totals", () {
      final totals = GroupSummaryDto.fromJson(apiObject('groups.show')).toDomain().totals!;

      expect(totals.activeMembers, 2);
      expect(totals.cashAtHand + totals.mpesa, totals.savings + totals.unallocatedReceipts);
    });

    test('has no totals for an ordinary member', () {
      final json = apiObject('groups.show')..['totals'] = null;

      expect(GroupSummaryDto.fromJson(json).toDomain().totals, isNull);
    });
  });
}
