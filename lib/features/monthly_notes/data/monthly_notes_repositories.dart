import 'package:chama_ledger/core/demo/fake_repository.dart';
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

/// The demo's note on last month, made from the demo's own figures (DemoData) without AI.
final class FakeMonthlyNotesRepository extends FakeRepository implements MonthlyNotesRepository {
  new({DateTime Function()? now, super.latency}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  @override
  Future<Result<List<MonthlyNote>>> mine(String groupId) => respond(() {
    final today = _now();
    final last = DateTime(today.year, today.month - 1);
    final month = '${last.year}-${last.month.toString().padLeft(2, '0')}';
    final name = DateFormat.yMMMM('en').format(last);
    final facts = [
      'Savings: KES 12,000.00 at the start of $name, KES 1,000.00 paid in, KES 0.00 taken out, KES 13,000.00 at the end.',
      'Monthly savings: up to date at the end of $name.',
      'Next loan instalment: KES 1,750.00, due on 5 ${DateFormat.yMMMM('en').format(DateTime(today.year, today.month))}.',
    ];
    return Ok([
      MonthlyNote(
        id: 'demo-note-$month',
        month: month,
        ready: true,
        note:
            'Demo note, made without AI. You saved KES 1,000.00 in $name, so your savings are KES 13,000.00 and you '
            'are up to date. Your next loan instalment is KES 1,750.00, due on the 5th.',
        facts: facts,
      ),
    ]);
  });
}
