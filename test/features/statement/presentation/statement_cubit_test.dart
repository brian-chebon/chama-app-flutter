import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/features/statement/data/fake_statement_repository.dart';
import 'package:chama_ledger/features/statement/data/pdf_statement_sharer.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:chama_ledger/features/statement/presentation/statement_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  final [umoja, bidii] = demo.memberships;
  late FakeStatementRepository repository;
  late FakeStatementSharer sharer;

  setUp(() {
    repository = FakeStatementRepository(demo, latency: Duration.zero);
    sharer = FakeStatementSharer();
  });

  const document = StatementPdfDocument(title: 'Statement', headerLines: [], columns: [], sections: [], footer: '');

  TypeMatcher<StatementLoaded> loadedFor(String memberNo, DateTime from, DateTime to) => isA<StatementLoaded>()
      .having((s) => s.statement.memberNo, 'memberNo', memberNo)
      .having((s) => (s.statement.from, s.statement.to), 'period', (from, to));

  blocTest<StatementCubit, StatementState>(
    "loads the platform's default period: this year so far",
    build: () => StatementCubit(repository, sharer: sharer),
    act: (cubit) => cubit.load(umoja),
    expect: () => [const StatementState.loading(), loadedFor('0002', DateTime(2026), DateTime(2026, 12, 3))],
  );

  blocTest<StatementCubit, StatementState>(
    'shows the dates the person picks',
    build: () => StatementCubit(repository, sharer: sharer),
    act: (cubit) async {
      await cubit.load(umoja);
      await cubit.changeDates(DateTime(2026, 6), DateTime(2026, 6, 30));
    },
    skip: 2,
    expect: () => [const StatementState.loading(), loadedFor('0002', DateTime(2026, 6), DateTime(2026, 6, 30))],
  );

  blocTest<StatementCubit, StatementState>(
    'says why it could not load, and tries the same dates again',
    build: () => StatementCubit(repository, sharer: sharer),
    act: (cubit) async {
      repository.failure = const NetworkFailure();
      await cubit.load(bidii, from: DateTime(2026, 3), to: DateTime(2026, 4, 30));
      repository.failure = null;
      await cubit.retry();
    },
    expect: () => [
      const StatementState.loading(),
      const StatementState.failed(NetworkFailure()),
      const StatementState.loading(),
      loadedFor('0011', DateTime(2026, 3), DateTime(2026, 4, 30)),
    ],
  );

  blocTest<StatementCubit, StatementState>(
    'drops an answer that arrives after newer dates were picked',
    build: () =>
        StatementCubit(FakeStatementRepository(demo, latency: const Duration(milliseconds: 20)), sharer: sharer),
    act: (cubit) async {
      unawaited(cubit.load(umoja));
      await cubit.changeDates(DateTime(2026, 6), DateTime(2026, 6, 30));
    },
    wait: const Duration(milliseconds: 50),
    expect: () => [const StatementState.loading(), loadedFor('0002', DateTime(2026, 6), DateTime(2026, 6, 30))],
  );

  blocTest<StatementCubit, StatementState>(
    'ignores new dates and retries before anything was loaded',
    build: () => StatementCubit(repository, sharer: sharer),
    act: (cubit) async {
      await cubit.changeDates(DateTime(2026, 6), DateTime(2026, 6, 30));
      await cubit.retry();
    },
    expect: () => <StatementState>[],
  );

  blocTest<StatementCubit, StatementState>(
    'shares the statement on screen as a PDF, saying so while it does',
    build: () => StatementCubit(repository, sharer: sharer),
    act: (cubit) async {
      await cubit.load(umoja);
      await cubit.share(document, fileName: 'statement.pdf');
    },
    skip: 2,
    expect: () => [
      isA<StatementLoaded>().having((s) => s.sharing, 'sharing', isTrue),
      isA<StatementLoaded>().having((s) => (s.sharing, s.shareFailed), 'sharing, failed', (false, false)),
    ],
    verify: (_) => expect(sharer.shared, [(document, 'statement.pdf')]),
  );

  blocTest<StatementCubit, StatementState>(
    'says when sharing failed, and clears that on the next try',
    build: () => StatementCubit(repository, sharer: sharer),
    act: (cubit) async {
      await cubit.load(umoja);
      sharer.error = Exception('no space left');
      await cubit.share(document, fileName: 'statement.pdf');
      sharer.error = null;
      await cubit.share(document, fileName: 'statement.pdf');
    },
    skip: 3,
    expect: () => [
      isA<StatementLoaded>().having((s) => (s.sharing, s.shareFailed), 'sharing, failed', (false, true)),
      isA<StatementLoaded>().having((s) => (s.sharing, s.shareFailed), 'sharing, failed', (true, false)),
      isA<StatementLoaded>().having((s) => (s.sharing, s.shareFailed), 'sharing, failed', (false, false)),
    ],
  );

  blocTest<StatementCubit, StatementState>(
    'shares nothing before the statement has loaded',
    build: () => StatementCubit(repository, sharer: sharer),
    act: (cubit) => cubit.share(document, fileName: 'statement.pdf'),
    expect: () => <StatementState>[],
    verify: (_) => expect(sharer.shared, isEmpty),
  );
}
