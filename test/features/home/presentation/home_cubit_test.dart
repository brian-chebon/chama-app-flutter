import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/local_clock.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/groups/data/fake_groups_repository.dart';
import 'package:chama_ledger/features/home/presentation/home_cubit.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 3);
  final demo = DemoData.seeded(today: today);
  final [umoja, bidii] = demo.memberships;
  late FakeGroupsRepository groups;
  late FakeStatementRepository statements;

  setUp(() {
    groups = FakeGroupsRepository(demo, latency: Duration.zero);
    statements = FakeStatementRepository(demo, latency: Duration.zero);
  });

  HomeCubit build() => HomeCubit(groups: groups, statements: statements, clock: LocalClock(today));

  TypeMatcher<HomeLoaded> loadedFor(String groupName) => isA<HomeLoaded>()
      .having((s) => s.summary.group.name, 'group', groupName)
      .having((s) => s.refreshFailure, 'refreshFailure', isNull);

  blocTest<HomeCubit, HomeState>(
    "loads the group's numbers, and the statement lines of the last 90 days, newest first",
    build: build,
    act: (cubit) => cubit.load(umoja),
    expect: () => [
      const HomeState.loading(),
      isA<HomeLoaded>().having((s) => s.summary, 'summary', demo.summary(umoja.group.id))
      // 90 days back from 3 December is 4 September: Umoja's September payments (on the 3rd) are too old.
      .having((s) => s.recent.map((l) => (l.line.date, l.line.type, l.account)), 'recent', [
        (DateTime(2026, 11, 4), EntryType.mgrContribution, 'Merry-go-round pot'),
        (DateTime(2026, 11, 4), EntryType.contribution, 'Member savings'),
        (DateTime(2026, 10, 5), EntryType.mgrContribution, 'Merry-go-round pot'),
        (DateTime(2026, 10, 5), EntryType.contribution, 'Member savings'),
      ]),
    ],
  );

  blocTest<HomeCubit, HomeState>(
    'shows at most 5 recent lines',
    build: () => HomeCubit(groups: groups, statements: statements, clock: LocalClock(today), recentDays: 365),
    act: (cubit) => cubit.load(umoja),
    expect: () => [const HomeState.loading(), isA<HomeLoaded>().having((s) => s.recent, 'recent', hasLength(5))],
  );

  blocTest<HomeCubit, HomeState>(
    "gives a member's home without the group's totals",
    build: build,
    act: (cubit) => cubit.load(bidii),
    expect: () => [
      const HomeState.loading(),
      loadedFor('Bidii Welfare')
          .having((s) => s.summary.totals, 'totals', isNull)
          .having((s) => s.summary.contributions.single.arrears, 'arrears', const Money.ofMinor(60000)),
    ],
  );

  blocTest<HomeCubit, HomeState>(
    'fails with the reason when the numbers cannot load',
    build: build,
    setUp: () => groups.failure = const NetworkFailure(),
    act: (cubit) => cubit.load(umoja),
    expect: () => [const HomeState.loading(), const HomeState.failed(NetworkFailure())],
  );

  blocTest<HomeCubit, HomeState>(
    'fails when the statement cannot load',
    build: build,
    setUp: () => statements.failure = const ServerFailure(),
    act: (cubit) => cubit.load(umoja),
    expect: () => [const HomeState.loading(), const HomeState.failed(ServerFailure())],
  );

  blocTest<HomeCubit, HomeState>(
    "drops the first group's answer when the person switches group before it arrives",
    build: () {
      groups = FakeGroupsRepository(demo, latency: const Duration(milliseconds: 20));
      return build();
    },
    act: (cubit) async {
      unawaited(cubit.load(umoja));
      await cubit.load(bidii);
    },
    wait: const Duration(milliseconds: 50),
    expect: () => [const HomeState.loading(), loadedFor('Bidii Welfare')],
  );

  blocTest<HomeCubit, HomeState>(
    'refreshing keeps the numbers on screen and says why when it fails',
    build: build,
    act: (cubit) async {
      await cubit.load(umoja);
      groups.failure = const NetworkFailure();
      await cubit.refresh();
    },
    expect: () => [
      const HomeState.loading(),
      loadedFor('Umoja Women Group'),
      isA<HomeLoaded>()
          .having((s) => s.summary.group.name, 'group', 'Umoja Women Group')
          .having((s) => s.refreshFailure, 'refreshFailure', const NetworkFailure()),
    ],
  );

  blocTest<HomeCubit, HomeState>(
    'reports a second failed refresh in a row, then clears the failure when one works',
    build: build,
    act: (cubit) async {
      await cubit.load(umoja);
      groups.failure = const NetworkFailure();
      await cubit.refresh();
      await cubit.refresh();
      groups.failure = null;
      await cubit.refresh();
    },
    expect: () => [
      const HomeState.loading(),
      loadedFor('Umoja Women Group'),
      isA<HomeLoaded>().having((s) => s.refreshFailure, 'refreshFailure', isNotNull),
      loadedFor('Umoja Women Group'),
      isA<HomeLoaded>().having((s) => s.refreshFailure, 'refreshFailure', isNotNull),
      loadedFor('Umoja Women Group'),
    ],
  );

  blocTest<HomeCubit, HomeState>(
    'refreshing after a failed load loads again',
    build: build,
    act: (cubit) async {
      groups.failure = const NetworkFailure();
      await cubit.load(umoja);
      groups.failure = null;
      await cubit.refresh();
    },
    expect: () => [
      const HomeState.loading(),
      const HomeState.failed(NetworkFailure()),
      const HomeState.loading(),
      loadedFor('Umoja Women Group'),
    ],
  );

  blocTest<HomeCubit, HomeState>(
    'does nothing on refresh before any group is shown',
    build: build,
    act: (cubit) => cubit.refresh(),
    expect: () => <HomeState>[],
  );
}
