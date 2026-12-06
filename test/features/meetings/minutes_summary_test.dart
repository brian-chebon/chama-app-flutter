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
import 'package:chama_ledger/features/meetings/data/minutes_summaries.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_ledger/features/meetings/domain/minutes_summary.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_cubit.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_page.dart';
import 'package:chama_ledger/features/meetings/presentation/minutes_summary_cubit.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';
import '../../support/fake_http.dart';

// The AI summary of a meeting's draft notes (platform SPEC §20b, ADR 0014): the documented responses, the demo's fake,
// the cubit that follows a summary until it is made, and the card on the meeting page.
void main() {
  const groupId = '01je6q4m2z0000000000000001';
  const meeting = '01je6q4m2z0000000000000136';

  T ok<T>(Result<T> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => throw StateError('$failure'),
  };

  group('ApiMinutesSummaries', () {
    late FakeHttpAdapter http;
    late ApiMinutesSummaries summaries;

    setUp(() {
      http = FakeHttpAdapter();
      summaries = ApiMinutesSummaries(
        Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
      );
    });

    test('reads a finished summary in both languages, and the text to copy into the minutes', () async {
      http.replyFixture(200, 'meetings.minutes.summary');

      final summary = ok(await summaries.find(groupId, meeting))!;

      expect(http.requests.single.method, 'GET');
      expect(http.requests.single.path, 'groups/$groupId/meetings/$meeting/minutes/summary');
      expect(summary.status, SummaryStatus.ready);
      expect(summary.stale, isFalse);
      expect(summary.summary?.sw, startsWith('Kikundi kiliongeza mchango'));
      expect(summary.decisions.single.en, 'The monthly contribution is KES 1,500 from June.');
      expect(summary.actionItems.single.owner, 'Treasurer');
      expect(summary.actionItems.single.due, '2026-05-20');
      expect(summary.amounts.single.amount, const Money.ofMinor(150000));
      expect(summary.minutesText, contains('Decisions:\n- The monthly contribution is KES 1,500 from June.'));
      expect(summary.minutesText, contains('Maamuzi:'));
      expect(
        summary.minutesText,
        endsWith(
          '\n\n1. The monthly contribution is KES 1,500 from June. (Mchango wa mwezi ni KES 1,500 kuanzia Juni.)',
        ),
      );
    });

    test('asks for one, which starts queued', () async {
      http.replyFixture(202, 'meetings.minutes.summary.store');

      final summary = ok(await summaries.request(groupId, meeting));

      expect(http.requests.single.method, 'POST');
      expect(summary.status, SummaryStatus.queued);
      expect(summary.summary, isNull);
      expect(summary.decisions, isEmpty);
      expect(summary.minutesText, isNull);
    });

    test('takes a 404 as none asked for yet, and passes on why asking was refused', () async {
      http
        ..replyProblem(404, {'title': 'Not found.', 'status': 404, 'code': 'not_found'})
        ..replyProblem(422, {
          'title': 'The request breaks a rule of the group or the ledger.',
          'status': 422,
          'detail': 'AI is not turned on for this group.',
          'code': 'domain_rule',
        });

      expect(ok(await summaries.find(groupId, meeting)), isNull);
      expect(
        await summaries.request(groupId, meeting),
        isA<Err<MinutesSummary>>().having(
          (e) => e.failure,
          'failure',
          isA<RejectedFailure>().having((f) => f.message, 'message', 'AI is not turned on for this group.'),
        ),
      );
    });
  });

  test("the demo's fake makes a summary a moment after it is asked for, once", () async {
    var now = DateTime(2026, 12, 6, 10);
    final fake = FakeMinutesSummaries(now: () => now, latency: Duration.zero);

    expect(ok(await fake.find('g', 'demo-meeting-1')), isNull);
    expect(ok(await fake.request('g', 'demo-meeting-1')).status, SummaryStatus.queued);

    now = now.add(const Duration(seconds: 3));
    final made = ok(await fake.find('g', 'demo-meeting-1'))!;
    expect(made.status, SummaryStatus.ready);
    expect(made.decisions, hasLength(2));
    expect(ok(await fake.request('g', 'demo-meeting-1')).status, SummaryStatus.ready);
  });

  test("the demo's last meeting has draft minutes for an official and none for a member", () async {
    final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
    final meetings = FakeMeetingsRepository(demo, latency: Duration.zero);
    Future<Minutes?> minutesIn(MembershipRole role) async =>
        ok(await meetings.meeting(demo.memberships.firstWhere((m) => m.role == role).group.id, 'demo-meeting-1'))
            .minutes;

    expect((await minutesIn(MembershipRole.treasurer))?.status, 'draft');
    expect((await minutesIn(MembershipRole.treasurer))?.body, FakeMeetingsRepository.draftNotes);
    expect(await minutesIn(MembershipRole.member), isNull);
  });

  group('MinutesSummaryCubit', () {
    late _ScriptedSummaries summaries;
    late StreamController<RealtimeEvent> live;

    const queued = MinutesSummary(id: 's', meetingId: meeting, status: SummaryStatus.queued, stale: false);
    const ready = MinutesSummary(
      id: 's',
      meetingId: meeting,
      status: SummaryStatus.ready,
      stale: false,
      summary: Bilingual(en: 'Made.', sw: 'Tayari.'),
    );

    setUp(() {
      summaries = _ScriptedSummaries();
      live = StreamController<RealtimeEvent>.broadcast();
    });
    tearDown(() => live.close());

    test('starts with nothing asked, then asks and follows the summary until it is made', () async {
      summaries.finds.addAll([null, queued, queued, ready]);
      summaries.requests.add(const Ok(queued));
      final cubit = MinutesSummaryCubit(summaries, groupId, meeting, wait: (_) async {});
      addTearDown(cubit.close);

      await cubit.load();
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.summary, isNull);

      await cubit.ask();
      expect(cubit.state.summary?.status, SummaryStatus.queued);
      await pumpEventQueue();

      expect(cubit.state.summary?.status, SummaryStatus.ready);
      expect(summaries.findCalls, 4);
    });

    test('a live MinutesSummaryReady for this meeting ends the wait at once', () async {
      summaries.finds.addAll([queued, ready]);
      final cubit = MinutesSummaryCubit(
        summaries,
        groupId,
        meeting,
        wait: (_) => Completer<void>().future,
        live: live.stream,
      );
      addTearDown(cubit.close);

      await cubit.load();
      live.add(
        const RealtimeEvent('private-user.u', 'MinutesSummaryReady', {'meeting_id': 'another', 'status': 'ready'}),
      );
      await pumpEventQueue();
      expect(summaries.findCalls, 1);

      live.add(
        const RealtimeEvent('private-user.u', 'MinutesSummaryReady', {'meeting_id': meeting, 'status': 'ready'}),
      );
      await pumpEventQueue();

      expect(summaries.findCalls, 2);
      expect(cubit.state.summary?.status, SummaryStatus.ready);
    });

    test('stops checking after a while and offers to check again; a late event still brings the summary', () async {
      var now = DateTime(2026, 12, 6, 10);
      summaries.finds.addAll([queued, queued, queued, queued]);
      final cubit = MinutesSummaryCubit(
        summaries,
        groupId,
        meeting,
        giveUpAfter: const Duration(seconds: 10),
        now: () => now,
        wait: (every) async => now = now.add(every),
        live: live.stream,
      );
      addTearDown(cubit.close);

      await cubit.load();
      await pumpEventQueue();
      expect(cubit.state.stalled, isTrue);
      expect(summaries.findCalls, 4);

      summaries.finds.add(ready);
      live.add(
        const RealtimeEvent('private-user.u', 'MinutesSummaryReady', {'meeting_id': meeting, 'status': 'ready'}),
      );
      await pumpEventQueue();

      expect(cubit.state.summary?.status, SummaryStatus.ready);
      expect(cubit.state.stalled, isFalse);
    });

    test('says why when asking is refused, and keeps what was shown', () async {
      summaries.finds.add(null);
      summaries.requests.add(
        const Err(RejectedFailure(code: 'domain_rule', message: "This group has used this month's AI allowance.")),
      );
      final cubit = MinutesSummaryCubit(summaries, groupId, meeting);
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.ask();

      expect(cubit.state.asking, isFalse);
      expect(cubit.state.summary, isNull);
      expect(cubit.state.error, isA<RejectedFailure>());
    });
  });

  group('the card on the meeting page', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    Future<Widget> page(WidgetTester tester, {required bool official}) async {
      final groups = GroupsCubit(getIt<GroupsRepository>());
      await tester.runAsync(groups.load);
      final me = (groups.state as GroupsLoaded).selected;
      final meetingCubit = MeetingCubit(getIt<MeetingsRepository>(), me.group.id, 'demo-meeting-1', official: official);
      final summaryCubit = MinutesSummaryCubit(
        FakeMinutesSummaries(makeAfter: Duration.zero, latency: Duration.zero),
        me.group.id,
        'demo-meeting-1',
      );
      addTearDown(meetingCubit.close);
      addTearDown(summaryCubit.close);
      await tester.runAsync(meetingCubit.load);
      await tester.runAsync(summaryCubit.load);

      return MultiBlocProvider(
        providers: [
          BlocProvider.value(value: meetingCubit),
          BlocProvider.value(value: summaryCubit),
        ],
        child: const MeetingPage(),
      );
    }

    testWidgets('an official has the draft summarised, reads it in Kiswahili and copies it for the minutes', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpApp(await page(tester, official: true));
      await tester.pumpAndSettle();

      expect(find.text('Not yet published: only officials see this.'), findsOneWidget);
      await tester.ensureVisible(find.text('Summarise with AI'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Summarise with AI'));
      await tester.pumpAndSettle();

      expect(find.text('Decisions'), findsOneWidget);
      expect(find.text('• The merry-go-round contribution is KES 1,200 from next month.'), findsOneWidget);
      expect(find.text('• KES 1,200.00: The new merry-go-round contribution.'), findsOneWidget);
      expect(find.textContaining('(Treasurer)'), findsOneWidget);

      await tester.tap(find.text('Kiswahili'));
      await tester.pumpAndSettle();
      expect(find.text('• Mchango wa mzunguko ni KES 1,200 kuanzia mwezi ujao.'), findsOneWidget);

      await tester.ensureVisible(find.text('Copy for the minutes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy for the minutes'));
      await tester.pump();
      expect(copied, startsWith('The group raised the merry-go-round contribution'));
      expect(find.textContaining('Paste it into the draft minutes on the web'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('speaks Kiswahili, and is not there for a member', (tester) async {
      await tester.pumpApp(await page(tester, official: true), language: 'sw');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Fupisha kwa AI'));
      await tester.pumpAndSettle();
      expect(find.text('Muhtasari wa AI'), findsOneWidget);

      await tester.pumpApp(await page(tester, official: false));
      await tester.pumpAndSettle();
      expect(find.text('AI summary'), findsNothing);
    });
  });
}

/// Answers `find` from [finds] in order (the last one repeats) and `request` from [requests].
final class _ScriptedSummaries implements MinutesSummaries {
  final finds = <MinutesSummary?>[];
  final requests = <Result<MinutesSummary>>[];
  int findCalls = 0;

  @override
  Future<Result<MinutesSummary?>> find(String groupId, String meetingId) async {
    final i = findCalls++;
    return Ok(finds[i < finds.length ? i : finds.length - 1]);
  }

  @override
  Future<Result<MinutesSummary>> request(String groupId, String meetingId) async => requests.removeAt(0);
}
