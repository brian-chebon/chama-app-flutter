import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/sync/sync_engines.dart';
import 'package:chama_ledger/features/meetings/data/meetings_repositories.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_sync_transport.dart';

// Contract tests: the platform's documented meeting responses (test/fixtures/api/), and marks sent as
// `attendance.marked` mutations through the outbox.
void main() {
  late FakeHttpAdapter http;
  late FakeSyncTransport platform;
  late ApiMeetingsRepository meetings;
  late SyncEngines engines;
  const group = '01je6q4m2z0000000000000001';

  setUp(() {
    http = FakeHttpAdapter();
    platform = FakeSyncTransport();
    final dio = Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http;
    engines = SyncEngines(
      (groupId) => SyncEngine(store: InMemoryOutboxStore(), transport: platform, sink: const _IgnoreSink()),
    );
    meetings = ApiMeetingsRepository(dio, engines);
  });

  T ok<T>(Result<T> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => throw StateError('$failure'),
  };

  test("reads a held meeting with the reader's mark and the published minutes", () async {
    http.replyFixture(200, 'meetings.show');

    final meeting = ok(await meetings.meeting(group, '01je6q4m2z0000000000000108'));

    expect(http.requests.single.path, 'groups/$group/meetings/01je6q4m2z0000000000000108');
    expect(meeting.title, 'April meeting');
    expect(meeting.status, MeetingStatus.held);
    expect(meeting.isOpen, isFalse);
    expect(meeting.scheduledAt, DateTime.utc(2026, 4, 5, 11));
    expect(meeting.myAttendance, AttendanceStatus.absent);
    expect(meeting.counts[AttendanceStatus.late], 1);
    // A member doesn't get everyone's marks.
    expect(meeting.attendance, isEmpty);
    expect(meeting.minutes?.status, 'published');
    expect(meeting.minutes?.resolutions, ['Raise the monthly contribution to KES 1,500 from June.']);
  });

  test('reads the live board on the meeting day, and none on other days', () async {
    http.replyFixture(200, 'meetings.show');
    expect(ok(await meetings.meeting(group, 'm')).live, isNull);

    final today = fixture('meetings.show');
    (today['data'] as Map<String, dynamic>).addAll({
      'status': 'scheduled',
      'live': {
        'day': '2026-04-05',
        'members': 14,
        'collected': {'minor': 1250000, 'currency': 'KES', 'formatted': 'KES 12,500.00'},
        'payments': 9,
      },
    });
    http.reply(200, today);

    final meeting = ok(await meetings.meeting(group, 'm'));

    expect(
      meeting.live,
      const LiveBoard(day: '2026-04-05', members: 14, collected: Money.ofMinor(1250000), payments: 9),
    );
    expect(meeting.marked, 4);
  });

  test("lists meetings, and reads an official's view with every mark", () async {
    http.replyFixture(200, 'meetings.index');
    final list = ok(await meetings.meetings(group));
    expect(list.map((m) => m.title), containsAll(['April meeting', 'May meeting']));

    http.replyFixture(200, 'meetings.attendance');
    final official = ok(await meetings.meeting(group, 'any'));
    expect(official.attendance.map((m) => m.status), containsAll([AttendanceStatus.present, AttendanceStatus.late]));
  });

  test('reads the active members to mark', () async {
    http.replyFixture(200, 'members.index');

    final roll = ok(await meetings.members(group));

    expect(http.requests.single.queryParameters, {'status': 'active', 'per_page': 100});
    expect(roll, isNotEmpty);
  });

  test('sends a mark as attendance.marked, and keeps it while offline', () async {
    platform.online = false;

    expect(
      await meetings.mark(group, meetingId: 'mt1', memberId: 'm2', status: AttendanceStatus.apology),
      isA<Ok<void>>(),
    );
    await pumpEventQueue();
    expect(platform.pushed, isEmpty);

    // Back in signal: the app's connectivity listener runs "sync now", which skips the offline backoff.
    platform.online = true;
    await meetings.mark(group, meetingId: 'mt1', memberId: 'm3', status: AttendanceStatus.late);
    // Let the run the mark started (held back by the backoff) finish first.
    await pumpEventQueue();
    await engines.forGroup(group).syncNow();

    expect(platform.pushed.map((m) => m.type).toSet(), {MutationTypes.attendanceMarked});
    expect(platform.pushed.map((m) => m.payload), [
      {'meeting_id': 'mt1', 'member_id': 'm2', 'status': 'apology'},
      {'meeting_id': 'mt1', 'member_id': 'm3', 'status': 'late'},
    ]);
  });
}

final class _IgnoreSink implements ReadModelSink {
  const new();

  @override
  Future<void> apply(PullResponse page) async {}

  @override
  Future<void> reset() async {}
}
