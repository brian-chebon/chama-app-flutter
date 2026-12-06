import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/ask/domain/ask.dart';
import 'package:chama_ledger/features/documents/data/documents_repositories.dart';
import 'package:dio/dio.dart';

/// [AskRepository] over the platform's `POST ask` and `GET ai-requests[/{id}]`.
final class ApiAskRepository implements AskRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<RecordsQuestion>>> mine(String groupId) => guard(() async {
    final rows = dataOf<List<Object?>>(await _dio.get<Object?>('${_base(groupId)}/ai-requests'));
    return [
      for (final row in rows)
        switch (row) {
          final Map<String, dynamic> q => questionFromJson(q),
          _ => throw const FormatException('Bad question row'),
        },
    ];
  });

  @override
  Future<Result<RecordsQuestion>> ask(String groupId, String question) => guard(
    () async => questionFromJson(
      dataOf<Map<String, dynamic>>(await _dio.post<Object?>('${_base(groupId)}/ask', data: {'question': question})),
    ),
  );

  @override
  Future<Result<RecordsQuestion>> find(String groupId, String questionId) => guard(
    () async => questionFromJson(
      dataOf<Map<String, dynamic>>(
        await _dio.get<Object?>('${_base(groupId)}/ai-requests/${Uri.encodeComponent(questionId)}'),
      ),
    ),
  );

  static String _base(String groupId) => 'groups/${Uri.encodeComponent(groupId)}';
}

/// One question from the platform. An unknown status reads as failed, so the screen never waits for ever.
RecordsQuestion questionFromJson(Map<String, dynamic> json) => RecordsQuestion(
  id: json['id'] as String,
  question: json['question'] as String,
  status: AskStatus.values.asNameMap()[json['status']] ?? AskStatus.failed,
  answer: json['answer'] as String?,
  quotes: [
    for (final citation in (json['citations'] as List<Object?>?) ?? const [])
      switch (citation) {
        final Map<String, dynamic> c => RecordQuote(
          kind: c['kind'] as String,
          recordId: c['id'] as String,
          title: c['title'] as String,
          text: c['cited_text'] as String,
        ),
        _ => throw const FormatException('Bad citation'),
      },
  ],
  problem: json['problem'] as String?,
  recordsLeftOut: (json['sources_left_out'] as int?) ?? 0,
  askedAt: switch (json['asked_at']) {
    final String at => DateTime.parse(at),
    _ => null,
  },
);

/// The demo's answers: after [answerAfter], the sentence of the demo's documents that shares the most words with the
/// question, quoted; or "the records don't say".
final class FakeAskRepository extends FakeRepository implements AskRepository {
  new({this.answerAfter = const Duration(seconds: 2), DateTime Function()? now, super.latency})
    : _now = now ?? DateTime.now;

  final Duration answerAfter;
  final DateTime Function() _now;
  final _asked = <(String id, String question, DateTime at)>[];

  static const _common = {'what', 'when', 'where', 'which', 'does', 'much', 'many', 'have', 'there', 'with', 'this'};

  @override
  Future<Result<List<RecordsQuestion>>> mine(String groupId) =>
      respond(() => Ok([for (final asked in _asked.reversed) _question(asked)]));

  @override
  Future<Result<RecordsQuestion>> ask(String groupId, String question) => respond(() {
    final asked = ('demo-question-${_asked.length + 1}', question, _now());
    _asked.add(asked);
    return Ok(_question(asked));
  });

  @override
  Future<Result<RecordsQuestion>> find(String groupId, String questionId) => respond(
    () => found(switch (_asked.where((a) => a.$1 == questionId)) {
      final matches when matches.isNotEmpty => _question(matches.first),
      _ => null,
    }),
  );

  RecordsQuestion _question((String, String, DateTime) asked) {
    final (id, question, at) = asked;
    if (_now().difference(at) < answerAfter) {
      return RecordsQuestion(id: id, question: question, status: AskStatus.queued, askedAt: at);
    }

    final words = question
        .toLowerCase()
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((w) => w.length >= 4 && !_common.contains(w))
        .toSet();
    (String, String)? best;
    var bestScore = 0;
    for (final (title, text) in FakeDocumentsRepository.demoTexts) {
      for (final sentence in text.split(RegExp(r'(?<=[.!?])\s+|\n+'))) {
        final line = sentence.replaceAll('#', '').trim();
        final score = words.where(line.toLowerCase().contains).length;
        if (line.isNotEmpty && score > bestScore) {
          (best, bestScore) = ((title, line), score);
        }
      }
    }

    return RecordsQuestion(
      id: id,
      question: question,
      status: AskStatus.ready,
      askedAt: at,
      answer: best == null
          ? "Demo answer, made without AI: the group's records don't say. Ask the group's officials."
          : 'Demo answer, made without AI: the closest passage is in ${best.$1}.',
      quotes: [
        if (best case (final title, final line))
          RecordQuote(kind: 'document', recordId: 'demo', title: title, text: line),
      ],
    );
  }
}
