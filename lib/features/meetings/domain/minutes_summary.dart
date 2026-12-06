import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';

/// Where an AI summary of a meeting's notes is (platform SPEC §20b, ADR 0014): asked for, made, declined by the AI, or
/// failed.
enum SummaryStatus {
  queued,
  ready,
  refused,
  failed;

  static SummaryStatus fromJson(String value) => switch (value) {
    'ready' => ready,
    'refused' => refused,
    'failed' => failed,
    _ => queued,
  };
}

/// The same text in the two languages the summary is written in.
final class Bilingual {
  const new({required this.en, required this.sw});

  final String en;
  final String sw;

  /// The Kiswahili text for `sw`, the English for anything else.
  String inLanguage(String languageCode) => languageCode == 'sw' ? sw : en;
}

/// A task the meeting gave someone, with their name or office and the date it is due, as the notes said them (either
/// may be empty).
final class SummaryActionItem {
  const new({required this.task, required this.owner, required this.due});

  final Bilingual task;
  final String owner;
  final String due;
}

/// An amount of money the notes mentioned, and what it was about.
final class SummaryAmount {
  const new({required this.amount, required this.about});

  final Money amount;
  final Bilingual about;
}

/// The AI's summary of a meeting's saved notes. Officials only; it is a suggestion for the minutes, which the secretary
/// edits and publishes on the web.
final class MinutesSummary {
  const new({
    required this.id,
    required this.meetingId,
    required this.status,
    required this.stale,
    this.summary,
    this.decisions = const [],
    this.actionItems = const [],
    this.amounts = const [],
    this.minutesText,
    this.problem,
  });

  final String id;
  final String meetingId;
  final SummaryStatus status;

  /// The notes changed after it was made.
  final bool stale;

  /// Set once [status] is [SummaryStatus.ready], with the lists below.
  final Bilingual? summary;
  final List<Bilingual> decisions;
  final List<SummaryActionItem> actionItems;
  final List<SummaryAmount> amounts;

  /// The summary written out as minutes (both languages, then the resolutions), to copy into the draft.
  final String? minutesText;

  /// Why it was declined or failed, in the reader's language.
  final String? problem;
}

/// The AI summary of one meeting's notes (platform `GET|POST meetings/{id}/minutes/summary`).
abstract interface class MinutesSummaries {
  /// The summary of [meetingId]'s notes, or null when nobody has asked for one yet.
  Future<Result<MinutesSummary?>> find(String groupId, String meetingId);

  /// Asks for one. It is made in the background: the answer is usually [SummaryStatus.queued]. Asking again with the
  /// same notes gives back the summary already made, at no cost.
  Future<Result<MinutesSummary>> request(String groupId, String meetingId);
}
