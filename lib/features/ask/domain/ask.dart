import 'package:chama_ledger/core/result.dart';

/// Where a question to the records is: being answered, answered, declined, or failed (the platform's SPEC §20a).
enum AskStatus {
  queued,
  ready,
  refused,
  failed;

  bool get finished => this != queued;
}

/// A passage the answer quotes, with the record it came from: a document version or a meeting's minutes.
final class RecordQuote {
  const new({required this.kind, required this.recordId, required this.title, required this.text});

  /// `document` or `minutes`.
  final String kind;
  final String recordId;

  /// The record's title as it was when the answer was made, e.g. "Constitution (version 2)".
  final String title;
  final String text;
}

/// A question the person asked the group's records, and its answer. Only they can read it.
final class RecordsQuestion {
  const new({
    required this.id,
    required this.question,
    required this.status,
    this.answer,
    this.quotes = const [],
    this.problem,
    this.recordsLeftOut = 0,
    this.askedAt,
  });

  final String id;
  final String question;
  final AskStatus status;
  final String? answer;
  final List<RecordQuote> quotes;

  /// Why it was declined or failed, in the person's language.
  final String? problem;

  /// Older records that didn't fit in what was sent.
  final int recordsLeftOut;
  final DateTime? askedAt;
}

/// Questions to the group's records (the platform's `ask` and `ai-requests`).
abstract interface class AskRepository {
  /// The person's last 20 questions in the group, newest first.
  Future<Result<List<RecordsQuestion>>> mine(String groupId);

  /// Asks; the answer is made in the background, so it comes back queued.
  Future<Result<RecordsQuestion>> ask(String groupId, String question);

  Future<Result<RecordsQuestion>> find(String groupId, String questionId);
}
