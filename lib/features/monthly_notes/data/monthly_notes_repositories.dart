import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/monthly_notes/domain/monthly_notes.dart';
import 'package:dio/dio.dart';
import 'package:intl/intl.dart';

/// [MonthlyNotesRepository] over the platform's `GET groups/{group}/monthly-notes`.
final class ApiMonthlyNotesRepository implements MonthlyNotesRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<MonthlyNote>>> mine(String groupId) => guard(() async {
    final rows = dataOf<List<Object?>>(await _dio.get<Object?>('groups/${Uri.encodeComponent(groupId)}/monthly-notes'));
    return [
      for (final row in rows)
        switch (row) {
          final Map<String, dynamic> n => monthlyNoteFromJson(n),
          _ => throw const FormatException('Bad note row'),
        },
    ];
  });
}

MonthlyNote monthlyNoteFromJson(Map<String, dynamic> json) => MonthlyNote(
  id: json['id'] as String,
  month: json['month'] as String,
  ready: json['status'] == 'ready',
  note: json['note'] as String?,
  facts: [for (final fact in (json['facts'] as List<Object?>?) ?? const []) fact as String],
);

/// The demo's note on last month, worded without AI from the demo's own figures (DemoData), so it agrees with home,
/// the statement and the loan: the first account's month on the statement, the arrears on home, and the next loan
/// installment.
final class FakeMonthlyNotesRepository extends FakeRepository implements MonthlyNotesRepository {
  new(this._demo, {super.latency});

  final DemoData _demo;

  @override
  Future<Result<List<MonthlyNote>>> mine(String groupId) => respond(() {
    final membership = _demo.memberships.where((m) => m.group.id == groupId).firstOrNull;
    final summary = _demo.summary(groupId);
    if (membership == null || summary == null) {
      return const Ok([]);
    }

    final today = _demo.today;
    final first = DateTime(today.year, today.month - 1);
    final statement = _demo.statement(
      groupId: groupId,
      memberId: membership.id,
      from: first,
      to: DateTime(today.year, today.month, 0),
    );
    final account = statement?.accounts.firstOrNull;
    if (account == null) {
      return const Ok([]);
    }

    String format(Money amount) => amount.format(locale: 'en');
    final month = '${first.year}-${first.month.toString().padLeft(2, '0')}';
    final name = DateFormat.yMMMM('en').format(first);
    final paidIn = account.closing - account.opening;
    final behind = summary.contributions.fold(Money.zero, (sum, c) => sum + c.arrears);
    // The second installment of the loan FakeLoansRepository pays out two months before today, with its dates.
    final installment = DemoData.myLoanSchedule.rows[1].payment;
    final disbursed = DateTime(today.year, today.month - 2, today.day);
    final dueOn = DateFormat.MMMMd('en').format(DateTime(disbursed.year, disbursed.month + 2, disbursed.day));

    final accountFact =
        '${account.name}: ${format(account.opening)} at the start of $name, ${format(paidIn)} paid in, '
        '${format(Money.zero)} taken out, ${format(account.closing)} at the end.';

    return Ok([
      MonthlyNote(
        id: 'demo-note-$month',
        month: month,
        ready: true,
        note:
            'Demo note, made without AI. You paid ${format(paidIn)} into ${account.name.toLowerCase()} in $name, '
            'so you had ${format(account.closing)} there at the end of the month. '
            '${behind.isPositive ? 'You are ${format(behind)} behind on contributions. ' : 'You are up to date. '}'
            'Your next loan installment is ${format(installment)}, due on $dueOn.',
        facts: [
          accountFact,
          if (behind.isPositive) 'Contributions: ${format(behind)} behind.' else 'Contributions: up to date.',
          'Next loan installment: ${format(installment)}, due on $dueOn.',
        ],
      ),
    ]);
  });
}
