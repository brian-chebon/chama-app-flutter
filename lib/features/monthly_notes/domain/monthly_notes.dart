import 'package:chama_ledger/core/result.dart';

/// A member's plain-language note on one month (the platform's SPEC §20c): written by the AI from [facts], figures the
/// platform worked out from the group's books. Only the member sees it.
final class MonthlyNote {
  const new({required this.id, required this.month, required this.ready, this.note, this.facts = const []});

  final String id;

  /// The month it is about, as `YYYY-MM`.
  final String month;

  /// False while it is being written, or when it couldn't be.
  final bool ready;
  final String? note;

  /// One figure a line, in English as the platform sent them.
  final List<String> facts;

  DateTime get monthStart => DateTime.parse('$month-01');
}

/// The member's monthly notes in a group (the platform's `GET monthly-notes`).
abstract interface class MonthlyNotesRepository {
  /// The last 12, newest first.
  Future<Result<List<MonthlyNote>>> mine(String groupId);
}
