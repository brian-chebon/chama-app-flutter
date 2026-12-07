import 'dart:async';

import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/sync/sync_engines.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:dio/dio.dart';

/// [MeetingsRepository] over the platform's meetings API, with marks sent through each group's [SyncEngine].
final class ApiMeetingsRepository implements MeetingsRepository {
  new(this._dio, this._engines);

  final Dio _dio;
  final SyncEngines _engines;

  @override
  Future<Result<List<Meeting>>> meetings(String groupId) => guard(() async {
    final response = await _dio.get<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/meetings',
      queryParameters: {'per_page': 100},
    );
    return [for (final m in dataOf<List<Object?>>(response)) meetingFromJson(m! as Map<String, dynamic>)];
  });

  @override
  Future<Result<Meeting>> meeting(String groupId, String meetingId) => guard(() async {
    final response = await _dio.get<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/meetings/${Uri.encodeComponent(meetingId)}',
    );
    return meetingFromJson(dataOf<Map<String, dynamic>>(response));
  });

  @override
  Future<Result<List<MeetingMember>>> members(String groupId) => guard(() async {
    final response = await _dio.get<Object?>(
      'groups/${Uri.encodeComponent(groupId)}/members',
      queryParameters: {'status': 'active', 'per_page': 100},
    );
    return [
      for (final m in dataOf<List<Object?>>(response).cast<Map<String, dynamic>>())
        MeetingMember(id: m['id'] as String, memberNo: m['member_no'] as String, name: m['name'] as String),
    ];
  });

  @override
  Future<Result<void>> mark(
    String groupId, {
    required String meetingId,
    required String memberId,
    required AttendanceStatus status,
  }) async {
    final engine = _engines.forGroup(groupId);
    await engine.enqueue(
      type: MutationTypes.attendanceMarked,
      payload: {'meeting_id': meetingId, 'member_id': memberId, 'status': status.name},
    );
    // With a signal it goes now; without, it waits in the queue for the next sync.
    unawaited(engine.sync());
    return const Ok(null);
  }

  /// A meeting as the platform documents it.
  static Meeting meetingFromJson(Map<String, dynamic> json) {
    final counts = json['counts'] as Map<String, dynamic>;
    final minutes = json['minutes'] as Map<String, dynamic>?;
    final live = json['live'] as Map<String, dynamic>?;
    return Meeting(
      id: json['id'] as String,
      title: json['title'] as String,
      scheduledAt: DateTime.parse(json['scheduled_at'] as String),
      location: json['location'] as String?,
      agenda: json['agenda'] as String?,
      status: MeetingStatus.fromJson(json['status'] as String),
      counts: {for (final s in AttendanceStatus.values) s: (counts[s.name] as int?) ?? 0},
      myAttendance: AttendanceStatus.fromJson(json['my_attendance'] as String?),
      live: live == null
          ? null
          : LiveBoard(
              day: live['day'] as String,
              members: live['members'] as int,
              collected: Money.fromJson(live['collected']),
              payments: live['payments'] as int,
            ),
      attendance: [
        for (final row in ((json['attendance'] as List<Object?>?) ?? const []).cast<Map<String, dynamic>>())
          if (AttendanceStatus.fromJson(row['status'] as String?) case final status?)
            AttendanceMark(
              memberId: (row['member'] as Map<String, dynamic>)['id'] as String,
              memberNo: (row['member'] as Map<String, dynamic>)['member_no'] as String,
              name: (row['member'] as Map<String, dynamic>)['name'] as String,
              status: status,
            ),
      ],
      minutes: minutes == null
          ? null
          : Minutes(
              status: minutes['status'] as String,
              body: minutes['body'] as String,
              resolutions: [for (final r in (minutes['resolutions'] as List<Object?>?) ?? const []) r! as String],
              publishedAt: switch (minutes['published_at']) {
                final String at => DateTime.parse(at),
                _ => null,
              },
            ),
    );
  }
}

/// The demo's meetings: three held last months and next month's. Last month's minutes are still a draft, which only
/// officials see (and can have summarised by AI); the older ones are published.
final class FakeMeetingsRepository extends FakeRepository implements MeetingsRepository {
  new(this._demo, {super.latency});

  final DemoData _demo;
  final _marks = <String, Map<String, AttendanceStatus>>{};

  /// Last month's notes as the secretary typed them, the same as the platform's demo sandbox.
  static const draftNotes =
      'The chairperson opened the meeting at 2 pm.\n'
      'Agreed to raise the merry-go-round contribution to KES 1,200 from next month.\n'
      'The treasurer will bank the cash collected today by Friday.\n'
      'Resolved that members who pay after the 20th pay a KES 100 late fee.\n'
      'The secretary will send every member the new contribution dates.\n'
      'The meeting closed at 4 pm.';

  static const _names = [
    ('demo-m-01', '0001', 'Neema Mfano'),
    ('demo-m-02', '0002', 'Baraka Mfano'),
    ('demo-m-03', '0003', 'Amani Mfano'),
    ('demo-m-04', '0004', 'Zawadi Mfano'),
  ];

  @override
  Future<Result<List<Meeting>>> meetings(String groupId) => respond(() => Ok(_all(groupId)));

  @override
  Future<Result<Meeting>> meeting(String groupId, String meetingId) =>
      respond(() => found(_all(groupId).where((m) => m.id == meetingId).firstOrNull));

  @override
  Future<Result<List<MeetingMember>>> members(String groupId) => respond(() {
    final membership = _demo.memberships.firstWhere((m) => m.group.id == groupId);
    return Ok([
      for (final (id, no, name) in [..._names, (membership.id, membership.memberNo, _demo.user.name)])
        MeetingMember(id: id, memberNo: no, name: name),
    ]);
  });

  @override
  Future<Result<void>> mark(
    String groupId, {
    required String meetingId,
    required String memberId,
    required AttendanceStatus status,
  }) => respond(() {
    (_marks[meetingId] ??= {})[memberId] = status;
    return const Ok(null);
  });

  List<Meeting> _all(String groupId) {
    final membership = _demo.memberships.firstWhere((m) => m.group.id == groupId);
    final official = membership.role.isOfficial;
    final today = _demo.today;
    final me = (membership.id, membership.memberNo, _demo.user.name);
    final people = [..._names, me];

    Meeting held(int monthsAgo, List<AttendanceStatus> statuses) {
      final at = DateTime.utc(today.year, today.month - monthsAgo, 6, 11);
      final marks = [
        for (final (i, (id, no, name)) in people.indexed)
          AttendanceMark(memberId: id, memberNo: no, name: name, status: statuses[i % statuses.length]),
      ];
      return Meeting(
        id: 'demo-meeting-$monthsAgo',
        title: 'Meeting ${at.year}-${at.month.toString().padLeft(2, '0')}',
        scheduledAt: at,
        location: 'Community hall',
        agenda: '1. Contributions and arrears\n2. Loans\n3. Any other business',
        status: MeetingStatus.held,
        counts: {for (final s in AttendanceStatus.values) s: marks.where((m) => m.status == s).length},
        attendance: official ? marks : const [],
        myAttendance: marks.last.status,
        minutes: switch ((monthsAgo, official)) {
          (1, true) => const Minutes(status: 'draft', body: draftNotes, resolutions: []),
          (1, false) => null,
          _ => Minutes(
            status: 'published',
            body: 'The chairperson opened the meeting at 2 pm.\nMembers in arrears were reminded to pay.',
            resolutions: const ['Members in arrears pay by the 20th.'],
            publishedAt: at.add(const Duration(days: 1)),
          ),
        },
      );
    }

    final next = DateTime.utc(today.year, today.month + 1, 6, 11);
    final nextMarks = _marks['demo-meeting-next'] ?? const <String, AttendanceStatus>{};
    final upcoming = [
      for (final (id, no, name) in people)
        if (nextMarks[id] case final status?) AttendanceMark(memberId: id, memberNo: no, name: name, status: status),
    ];

    return [
      Meeting(
        id: 'demo-meeting-next',
        title: 'Meeting ${next.year}-${next.month.toString().padLeft(2, '0')}',
        scheduledAt: next,
        location: 'Community hall',
        status: MeetingStatus.scheduled,
        counts: {for (final s in AttendanceStatus.values) s: upcoming.where((m) => m.status == s).length},
        attendance: official ? upcoming : const [],
        myAttendance: nextMarks[membership.id],
      ),
      held(1, const [
        AttendanceStatus.present,
        AttendanceStatus.present,
        AttendanceStatus.late,
        AttendanceStatus.present,
        AttendanceStatus.present,
      ]),
      held(2, const [
        AttendanceStatus.present,
        AttendanceStatus.apology,
        AttendanceStatus.present,
        AttendanceStatus.absent,
        AttendanceStatus.present,
      ]),
      held(3, const [AttendanceStatus.present]),
    ];
  }
}
