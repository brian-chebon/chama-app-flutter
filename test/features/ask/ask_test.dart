import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/ask/data/ask_repositories.dart';
import 'package:chama_ledger/features/ask/domain/ask.dart';
import 'package:chama_ledger/features/ask/presentation/ask_cubit.dart';
import 'package:chama_ledger/features/ask/presentation/ask_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';
import '../../support/fake_http.dart';

// Ask the records (the platform's SPEC §20a, ADR 0015): a member asks, waits while the platform answers (polling,
// nudged by AiAnswerReady), and reads the answer with the passages it quotes.
void main() {
  group('the platform contract', () {
    late FakeHttpAdapter http;
    late ApiAskRepository repository;

    setUp(() {
      http = FakeHttpAdapter();
      repository = ApiAskRepository(
        Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
      );
    });

    test('asks with POST ask, and the answer comes back queued', () async {
      http.replyFixture(202, 'ask.store');

      final asked =
          ((await repository.ask('g1', 'How much does each member save a month?')) as Ok<RecordsQuestion>).value;

      expect(http.requests.single.method, 'POST');
      expect(http.requests.single.path, 'groups/g1/ask');
      expect(http.requests.single.data, {'question': 'How much does each member save a month?'});
      expect(asked.status, AskStatus.queued);
    });

    test("reads the platform's documented answer with its quotes", () async {
      http
        ..replyFixture(200, 'ai-requests.show')
        ..replyFixture(200, 'ai-requests.index');

      final answer = ((await repository.find('g1', 'q/1')) as Ok<RecordsQuestion>).value;
      final mine = ((await repository.mine('g1')) as Ok<List<RecordsQuestion>>).value;

      expect(http.requests.map((r) => r.path), ['groups/g1/ai-requests/q%2F1', 'groups/g1/ai-requests']);
      expect(answer.status, AskStatus.ready);
      expect(answer.answer, contains('Constitution (version 2)'));
      expect(answer.quotes.single.kind, 'document');
      expect(answer.quotes.single.title, 'Constitution (version 2)');
      expect(answer.quotes.single.text, 'Each member saves KES 1,500 a month.');
      expect(answer.recordsLeftOut, 0);
      expect(mine.single.id, answer.id);
    });

    test('takes a status it does not know as failed, so nothing waits for ever', () {
      final question = questionFromJson({'id': 'q1', 'question': 'Q?', 'status': 'thinking', 'citations': null});

      expect(question.status, AskStatus.failed);
      expect(question.quotes, isEmpty);
    });
  });

  group('the cubit', () {
    late _ScriptedAsk repository;
    late StreamController<RealtimeEvent> live;
    const queued = RecordsQuestion(id: 'q1', question: 'How much can I borrow?', status: AskStatus.queued);
    const ready = RecordsQuestion(
      id: 'q1',
      question: 'How much can I borrow?',
      status: AskStatus.ready,
      answer: 'Three times your savings.',
      quotes: [RecordQuote(kind: 'document', recordId: 'd1', title: 'Constitution (version 2)', text: '6.1 …')],
    );
    const answerReady = RealtimeEvent('private-user.u', 'AiAnswerReady', {'question_id': 'q1', 'status': 'ready'});

    setUp(() {
      repository = _ScriptedAsk();
      live = StreamController<RealtimeEvent>.broadcast();
    });
    tearDown(() => live.close());

    test('asks, checks until the answer is ready, and puts it in place', () async {
      repository.finds.addAll([queued, ready]);
      final cubit = AskCubit(repository, 'g1', wait: (_) async {});
      addTearDown(cubit.close);
      await cubit.load();

      expect(await cubit.ask('  How much can I borrow?  '), isTrue);
      expect(repository.asked, ['How much can I borrow?']);
      await pumpEventQueue();

      expect(cubit.state.questions.single.status, AskStatus.ready);
      expect(cubit.state.questions.single.quotes.single.title, 'Constitution (version 2)');
      expect(repository.findCalls, 2);
    });

    test('a live AiAnswerReady ends the wait at once', () async {
      repository.finds.add(ready);
      final cubit = AskCubit(repository, 'g1', wait: (_) => Completer<void>().future, live: live.stream);
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.ask('How much can I borrow?');
      await pumpEventQueue();
      expect(repository.findCalls, 0);

      live.add(answerReady);
      await pumpEventQueue();

      expect(repository.findCalls, 1);
      expect(cubit.state.questions.single.status, AskStatus.ready);
    });

    test('stops checking after a while and offers to check again', () async {
      var now = DateTime(2026, 12, 6, 10);
      repository.finds.addAll([queued, queued, queued]);
      final cubit = AskCubit(
        repository,
        'g1',
        giveUpAfter: const Duration(seconds: 9),
        now: () => now,
        wait: (every) async => now = now.add(every),
      );
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.ask('How much can I borrow?');
      await pumpEventQueue();
      expect(cubit.state.stalled, isTrue);

      repository.finds.add(ready);
      cubit.checkAgain();
      await pumpEventQueue();

      expect(cubit.state.stalled, isFalse);
      expect(cubit.state.questions.single.status, AskStatus.ready);
    });

    test('one question at a time, and never an empty one', () async {
      final cubit = AskCubit(repository, 'g1', wait: (_) => Completer<void>().future);
      addTearDown(cubit.close);
      await cubit.load();

      expect(await cubit.ask(' ? '), isFalse);
      expect(await cubit.ask('How much can I borrow?'), isTrue);
      expect(await cubit.ask('And the interest?'), isFalse);
      expect(repository.asked, ['How much can I borrow?']);
    });

    test("says why the platform didn't take a question, and keeps the screen", () async {
      repository.askAnswer = const Err(
        RejectedFailure(code: 'domain_rule', message: 'AI is not turned on for this group.'),
      );
      final cubit = AskCubit(repository, 'g1');
      addTearDown(cubit.close);
      await cubit.load();

      expect(await cubit.ask('How much can I borrow?'), isFalse);

      expect(cubit.state.error, isA<RejectedFailure>());
      expect(cubit.state.loadError, isNull);
      expect(cubit.state.questions, isEmpty);
    });
  });

  group('the page', () {
    setUp(() async {
      await setUpDemo();
      await getIt.unregister<AskRepository>();
      getIt.registerSingleton<AskRepository>(FakeAskRepository(answerAfter: Duration.zero, latency: Duration.zero));
    });
    tearDown(getIt.reset);

    Future<void> pumpAsk(WidgetTester tester, {String language = 'en'}) async {
      final cubit = AskCubit(getIt<AskRepository>(), 'g1', wait: (_) async {});
      addTearDown(cubit.close);
      unawaited(cubit.load());
      await tester.pumpApp(
        BlocProvider.value(value: cubit, child: const AskPage()),
        language: language,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a member asks and reads the answer with the passage it quotes', (tester) async {
      await pumpAsk(tester);

      await tester.enterText(find.byType(TextField), 'How much does each member save?');
      await tester.tap(find.text('Send question'));
      await tester.pumpAndSettle();

      expect(find.text('How much does each member save?'), findsOneWidget);
      expect(find.text('From the records'), findsOneWidget);
      expect(find.textContaining('Each member saves KES 500 a month'), findsOneWidget);
      expect(find.text('Constitution (version 2)'), findsOneWidget);
      // The field is cleared for the next question.
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, isEmpty);
    });

    testWidgets('speaks Kiswahili', (tester) async {
      await pumpAsk(tester, language: 'sw');

      expect(find.text('Uliza kumbukumbu'), findsOneWidget);
      expect(find.text('Tuma swali'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

final class _ScriptedAsk implements AskRepository {
  final finds = <RecordsQuestion>[];
  final asked = <String>[];
  int findCalls = 0;
  Result<RecordsQuestion>? askAnswer;

  @override
  Future<Result<List<RecordsQuestion>>> mine(String groupId) async => const Ok([]);

  @override
  Future<Result<RecordsQuestion>> ask(String groupId, String question) async {
    if (askAnswer case final answer?) {
      return answer;
    }
    asked.add(question);
    return Ok(RecordsQuestion(id: 'q1', question: question, status: AskStatus.queued));
  }

  @override
  Future<Result<RecordsQuestion>> find(String groupId, String questionId) async {
    findCalls++;
    return finds.isEmpty ? const Err(NetworkFailure()) : Ok(finds.removeAt(0));
  }
}
