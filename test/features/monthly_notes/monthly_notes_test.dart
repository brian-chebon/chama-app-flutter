import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/monthly_notes/data/monthly_notes_repositories.dart';
import 'package:chama_ledger/features/monthly_notes/domain/monthly_notes.dart';
import 'package:chama_ledger/features/monthly_notes/presentation/monthly_note_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import '../../support/fake_http.dart';

// The member's monthly note on home (the platform's SPEC §20c, ADR 0016): the AI's words, with the figures from the
// books under them.
void main() {
  group('the platform contract', () {
    test("reads the platform's documented notes", () async {
      final http = FakeHttpAdapter()..replyFixture(200, 'monthly-notes.index');
      final repository = ApiMonthlyNotesRepository(
        Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
      );

      final notes = ((await repository.mine('g/1')) as Ok<List<MonthlyNote>>).value;

      expect(http.requests.single.path, 'groups/g%2F1/monthly-notes');
      expect(notes.single.month, '2026-03');
      expect(notes.single.ready, isTrue);
      expect(notes.single.note, startsWith('Demo note, made without AI.'));
      expect(notes.single.facts, hasLength(3));
      expect(notes.single.monthStart, DateTime(2026, 3));
    });

    test('a note still being written, or one that failed, is not ready', () {
      expect(monthlyNoteFromJson({'id': 'n', 'month': '2026-03', 'status': 'queued', 'facts': null}).ready, isFalse);
      expect(
        monthlyNoteFromJson({'id': 'n', 'month': '2026-03', 'status': 'failed', 'facts': <Object?>[]}).ready,
        isFalse,
      );
    });
  });

  group('the card', () {
    const ready = MonthlyNote(
      id: 'n2',
      month: '2026-03',
      ready: true,
      note: 'Habari Baraka, mwezi wa Machi uliweka KES 1,500.00.',
      facts: ['Savings: KES 0.00 at the start of March 2026, KES 1,500.00 paid in.'],
    );

    testWidgets('shows the latest ready note, with the figures it was written from', (tester) async {
      final notes = _Notes(const Ok([MonthlyNote(id: 'n3', month: '2026-04', ready: false), ready]));
      await tester.pumpApp(MonthlyNoteCard(notes: notes.mine('g1')));
      await tester.pumpAndSettle();

      expect(notes.asked, ['g1']);
      expect(find.text('My month: March 2026'), findsOneWidget);
      expect(find.text('Habari Baraka, mwezi wa Machi uliweka KES 1,500.00.'), findsOneWidget);
      expect(find.textContaining('KES 1,500.00 paid in'), findsNothing);

      await tester.tap(find.text('The figures'));
      await tester.pumpAndSettle();

      expect(find.textContaining('KES 1,500.00 paid in'), findsOneWidget);
      expect(find.textContaining('the figures are right'), findsOneWidget);
    });

    testWidgets('names the month in Kiswahili', (tester) async {
      await tester.pumpApp(MonthlyNoteCard(notes: _Notes(const Ok([ready])).mine('g1')), language: 'sw');
      await tester.pumpAndSettle();

      expect(find.text('Mwezi wangu: Machi 2026'), findsOneWidget);
      expect(find.text('Takwimu'), findsOneWidget);
    });

    testWidgets('shows nothing before the first note, or when the notes fail to load', (tester) async {
      await tester.pumpApp(
        Column(
          children: [
            MonthlyNoteCard(notes: _Notes(const Ok([])).mine('g1')),
            MonthlyNoteCard(notes: _Notes(const Err(NetworkFailure())).mine('g1')),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Card), findsNothing);
    });

    test('the demo has a note on last month, made from the figures home and the statement show', () async {
      final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
      final umoja = demo.memberships.first;
      final notes = ((await FakeMonthlyNotesRepository(
        demo,
        latency: Duration.zero,
      ).mine(umoja.group.id)) as Ok<List<MonthlyNote>>).value;
      final november = demo
          .statement(groupId: umoja.group.id, memberId: umoja.id, from: DateTime(2026, 11), to: DateTime(2026, 11, 30))!
          .accounts
          .first;
      final behind = demo.summary(umoja.group.id)!.contributions.fold(Money.zero, (sum, c) => sum + c.arrears);

      expect(notes.single.month, '2026-11');
      expect(notes.single.note, contains('November 2026'));
      expect(notes.single.note, contains('you had ${november.closing.format(locale: 'en')} there'));
      expect(notes.single.note, contains('You are ${behind.format(locale: 'en')} behind'));
      expect(notes.single.note, contains('${DemoData.myLoanSchedule.rows[1].payment.format(locale: 'en')}, due on'));
      expect(notes.single.facts.first, startsWith('Member savings: '));
      expect(notes.single.facts.first, contains('at the start of November 2026'));
    });

    test('the demo has no note for a group the person is not in', () async {
      final demo = DemoData.seeded(today: DateTime(2026, 12, 3));

      final notes = await FakeMonthlyNotesRepository(demo, latency: Duration.zero).mine('another-group');

      expect((notes as Ok<List<MonthlyNote>>).value, isEmpty);
    });
  });
}

final class _Notes implements MonthlyNotesRepository {
  new(this.answer);

  final Result<List<MonthlyNote>> answer;
  final asked = <String>[];

  @override
  Future<Result<List<MonthlyNote>>> mine(String groupId) async {
    asked.add(groupId);
    return answer;
  }
}
