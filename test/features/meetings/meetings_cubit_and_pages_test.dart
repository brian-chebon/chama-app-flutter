import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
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
