import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/meetings/data/meetings_repositories.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_cubit.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_page.dart';
import 'package:chama_ledger/features/meetings/presentation/meetings_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';

void main() {
  group('MeetingCubit', () {
    late DemoData demo;
    late FakeMeetingsRepository repository;
    late String group;

    setUp(() {
      demo = DemoData.seeded(today: DateTime(2026, 12, 3));
      repository = FakeMeetingsRepository(demo, latency: Duration.zero);
      group = demo.memberships.first.group.id;
    });

    test('gives an official the roll for an open meeting, and shows a mark at once as queued', () async {
      final cubit = MeetingCubit(repository, group, 'demo-meeting-next', official: true);
      addTearDown(cubit.close);
      await cubit.load();

      final ready = cubit.state as MeetingReady;
      expect(ready.members, hasLength(5));
      expect(ready.marks, isEmpty);

      await cubit.mark('demo-m-02', AttendanceStatus.late);

      final marked = cubit.state as MeetingReady;
      expect(marked.marks, {'demo-m-02': AttendanceStatus.late});
      expect(marked.queued, {'demo-m-02'});

      // The platform has it too, as the next load shows.
      await cubit.load();
      expect((cubit.state as MeetingReady).marks, {'demo-m-02': AttendanceStatus.late});
    });

    test('gives no roll for a held meeting or to a member, and ignores their marks', () async {
      final held = MeetingCubit(repository, group, 'demo-meeting-1', official: true);
      final member = MeetingCubit(repository, group, 'demo-meeting-next', official: false);
      addTearDown(held.close);
      addTearDown(member.close);
      await held.load();
      await member.load();

      expect((held.state as MeetingReady).members, isEmpty);
      await member.mark('demo-m-02', AttendanceStatus.present);
      expect((member.state as MeetingReady).marks, isEmpty);
    });

    test('fetches the meeting again on a live MeetingUpdated for it, keeping marks still on their way', () async {
      final live = StreamController<RealtimeEvent>();
      final counting = _CountingMeetings(repository);
      final cubit = MeetingCubit(counting, group, 'demo-meeting-next', official: true, live: live.stream);
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.mark('demo-m-02', AttendanceStatus.late);
      final fetched = counting.meetingCalls;

      live
        ..add(const RealtimeEvent('private-group.g', 'MeetingUpdated', {'meeting_id': 'demo-meeting-1'}))
        ..add(const RealtimeEvent('private-group.g', 'ContributionRecorded', {'meeting_id': 'demo-meeting-next'}));
      await pumpEventQueue();
      expect(counting.meetingCalls, fetched);

      live.add(const RealtimeEvent('private-group.g', 'MeetingUpdated', {'meeting_id': 'demo-meeting-next'}));
      await pumpEventQueue();

      expect(counting.meetingCalls, fetched + 1);
      final ready = cubit.state as MeetingReady;
      expect(ready.marks['demo-m-02'], AttendanceStatus.late);
      expect(ready.members, hasLength(5));
    });

    test('fetches again on a ContributionRecorded for the meeting day while the live board shows', () async {
      final live = StreamController<RealtimeEvent>();
      final counting = _CountingMeetings(repository)..live = _board;
      final cubit = MeetingCubit(counting, group, 'demo-meeting-next', official: false, live: live.stream);
      addTearDown(cubit.close);
      await cubit.load();
      final fetched = counting.meetingCalls;

      live.add(const RealtimeEvent('private-group.g', 'ContributionRecorded', {'received_on': '2026-12-02'}));
      await pumpEventQueue();
      expect(counting.meetingCalls, fetched);

      live.add(const RealtimeEvent('private-group.g', 'ContributionRecorded', {'received_on': '2026-12-03'}));
      await pumpEventQueue();
      expect(counting.meetingCalls, fetched + 1);
    });

    test('puts a mark back and says why when it could not be queued', () async {
      final cubit = MeetingCubit(repository, group, 'demo-meeting-next', official: true);
      addTearDown(cubit.close);
      await cubit.load();
      repository.failure = const ServerFailure();

      await cubit.mark('demo-m-02', AttendanceStatus.present);

      final ready = cubit.state as MeetingReady;
      expect(ready.marks, isEmpty);
      expect(ready.error, isA<ServerFailure>());
    });
  });

  group('pages', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    Future<GroupsCubit> groups(WidgetTester tester) async {
      final cubit = GroupsCubit(getIt<GroupsRepository>());
      await tester.runAsync(cubit.load);
      return cubit;
    }

    testWidgets('lists what is coming up, then the past meetings with my attendance', (tester) async {
      await tester.pumpApp(BlocProvider.value(value: await groups(tester), child: const MeetingsPage()));
      await tester.pumpAndSettle();

      expect(find.text('Coming up'), findsOneWidget);
      expect(find.text('Meeting 2027-01'), findsOneWidget);
      expect(find.text('Past'), findsOneWidget);
      expect(find.textContaining('Present · Held'), findsWidgets);
    });

    testWidgets('an official marks attendance at an open meeting', (tester) async {
      final cubits = await groups(tester);
      final me = (cubits.state as GroupsLoaded).selected;
      final cubit = MeetingCubit(getIt<MeetingsRepository>(), me.group.id, 'demo-meeting-next', official: true);
      addTearDown(cubit.close);
      await tester.runAsync(cubit.load);

      await tester.pumpApp(BlocProvider.value(value: cubit, child: const MeetingPage()));
      await tester.pumpAndSettle();

      expect(find.text('Attendance'), findsOneWidget);
      await tester.tap(
        find.descendant(of: find.byType(SegmentedButton<AttendanceStatus>).first, matching: find.text('Late')),
      );
      await tester.pumpAndSettle();

      expect((cubit.state as MeetingReady).marks.values, [AttendanceStatus.late]);
      expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget);
    });

    testWidgets('shows the live board on the meeting day, in Kiswahili too', (tester) async {
      for (final language in languages) {
        final cubits = await groups(tester);
        final me = (cubits.state as GroupsLoaded).selected;
        final repository = _CountingMeetings(getIt<MeetingsRepository>())..live = _board;
        final cubit = MeetingCubit(repository, me.group.id, 'demo-meeting-next', official: false);
        addTearDown(cubit.close);
        await tester.runAsync(cubit.load);

        await tester.pumpApp(
          BlocProvider.value(value: cubit, child: const MeetingPage()),
          language: language,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Ubao wa moja kwa moja'), findsOneWidget);

      final cubits = await groups(tester);
      final me = (cubits.state as GroupsLoaded).selected;
      final cubit = MeetingCubit(
        _CountingMeetings(getIt<MeetingsRepository>())..live = _board,
        me.group.id,
        'demo-meeting-next',
        official: false,
      );
      addTearDown(cubit.close);
      await tester.runAsync(cubit.load);
      await tester.pumpApp(BlocProvider.value(value: cubit, child: const MeetingPage()));
      await tester.pumpAndSettle();

      expect(find.text('Live board'), findsOneWidget);
      expect(find.text('0 of 5 members marked'), findsOneWidget);
      expect(find.text('KES 1,500.00 counted today from 2 payments'), findsOneWidget);
    });

    testWidgets('a held meeting shows the totals and the published minutes, in Kiswahili too', (tester) async {
      for (final language in languages) {
        final cubits = await groups(tester);
        final me = (cubits.state as GroupsLoaded).selected;
        final cubit = MeetingCubit(getIt<MeetingsRepository>(), me.group.id, 'demo-meeting-2', official: false);
        addTearDown(cubit.close);
        await tester.runAsync(cubit.load);

        await tester.pumpApp(
          BlocProvider.value(value: cubit, child: const MeetingPage()),
          language: language,
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Members in arrears pay by the 20th.'), findsOneWidget);
        expect(find.byType(SegmentedButton<AttendanceStatus>), findsNothing);
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Maazimio'), findsOneWidget);
    });
  });
}

const _board = LiveBoard(day: '2026-12-03', members: 5, collected: Money.ofMinor(150000), payments: 2);

/// Counts `meeting` calls, passing everything to [_inner]; with [live] set, the meeting has that live board.
final class _CountingMeetings implements MeetingsRepository {
  new(this._inner);

  final MeetingsRepository _inner;
  int meetingCalls = 0;
  LiveBoard? live;

  @override
  Future<Result<List<Meeting>>> meetings(String groupId) => _inner.meetings(groupId);

  @override
  Future<Result<Meeting>> meeting(String groupId, String meetingId) {
    meetingCalls++;
    final board = live;
    if (board == null) {
      return _inner.meeting(groupId, meetingId);
    }
    return _inner
        .meeting(groupId, meetingId)
        .then(
          (result) => switch (result) {
            Ok(:final value) => Ok(value.copyWith(live: board)),
            Err() => result,
          },
        );
  }

  @override
  Future<Result<List<MeetingMember>>> members(String groupId) => _inner.members(groupId);

  @override
  Future<Result<void>> mark(
    String groupId, {
    required String meetingId,
    required String memberId,
    required AttendanceStatus status,
  }) => _inner.mark(groupId, meetingId: meetingId, memberId: memberId, status: status);
}
