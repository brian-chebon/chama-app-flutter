import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/meetings/domain/minutes_summary.dart';
import 'package:dio/dio.dart';

/// [MinutesSummaries] over the platform's API.
final class ApiMinutesSummaries implements MinutesSummaries {
  new(this._dio);

  final Dio _dio;

  String _path(String groupId, String meetingId) =>
      'groups/${Uri.encodeComponent(groupId)}/meetings/${Uri.encodeComponent(meetingId)}/minutes/summary';

  @override
  Future<Result<MinutesSummary?>> find(String groupId, String meetingId) async {
    final result = await guard(() async {
      final response = await _dio.get<Object?>(_path(groupId, meetingId));
      return summaryFromJson(dataOf<Map<String, dynamic>>(response));
    });
    // None asked for yet.
    return switch (result) {
      Err(failure: NotFoundFailure()) => const Ok(null),
      Ok(:final value) => Ok(value),
      Err(:final failure) => Err(failure),
    };
  }

  @override
  Future<Result<MinutesSummary>> request(String groupId, String meetingId) => guard(() async {
    final response = await _dio.post<Object?>(_path(groupId, meetingId));
    return summaryFromJson(dataOf<Map<String, dynamic>>(response));
  });

  /// A summary as the platform documents it.
  static MinutesSummary summaryFromJson(Map<String, dynamic> json) {
    Bilingual text(Object? value) {
      final map = value! as Map<String, dynamic>;
      return Bilingual(en: map['en'] as String, sw: map['sw'] as String);
    }

    final content = json['summary'] as Map<String, dynamic>?;
    final minutes = json['as_minutes'] as Map<String, dynamic>?;
    final resolutions = [for (final r in (minutes?['resolutions'] as List<Object?>?) ?? const []) r! as String];

    return MinutesSummary(
      id: json['id'] as String,
      meetingId: json['meeting_id'] as String,
      status: SummaryStatus.fromJson(json['status'] as String),
      stale: json['stale'] as bool? ?? false,
      problem: json['problem'] as String?,
      summary: content == null ? null : text(content['summary']),
      decisions: [for (final d in (content?['decisions'] as List<Object?>?) ?? const []) text(d)],
      actionItems: [
        for (final a in ((content?['action_items'] as List<Object?>?) ?? const []).cast<Map<String, dynamic>>())
          SummaryActionItem(task: text(a['task']), owner: a['owner'] as String, due: a['due'] as String),
      ],
      amounts: [
        for (final a in ((content?['amounts'] as List<Object?>?) ?? const []).cast<Map<String, dynamic>>())
          SummaryAmount(
            // Whole shillings, maybe with cents; kept exact by going through the text.
            amount: Money.parse((a['amount_kes'] as num).toString()),
            about: text(a['about']),
          ),
      ],
      minutesText: minutes == null
          ? null
          : [
              minutes['body'] as String,
              if (resolutions.isNotEmpty) ...['', for (final (i, r) in resolutions.indexed) '${i + 1}. $r'],
            ].join('\n'),
    );
  }
}

/// The demo's summaries: asking makes one a moment later ([makeAfter]), written for the demo's draft minutes. No AI is
/// involved.
final class FakeMinutesSummaries extends FakeRepository implements MinutesSummaries {
  new({this.makeAfter = const Duration(seconds: 3), DateTime Function()? now, super.latency})
    : _now = now ?? DateTime.now;

  final Duration makeAfter;
  final DateTime Function() _now;
  final _asked = <String, DateTime>{};

  @override
  Future<Result<MinutesSummary?>> find(String groupId, String meetingId) => respond(() => Ok(_summary(meetingId)));

  @override
  Future<Result<MinutesSummary>> request(String groupId, String meetingId) => respond(() {
    _asked.putIfAbsent(meetingId, _now);
    return Ok(_summary(meetingId)!);
  });

  MinutesSummary? _summary(String meetingId) {
    final asked = _asked[meetingId];
    if (asked == null) {
      return null;
    }
    if (_now().difference(asked) < makeAfter) {
      return MinutesSummary(
        id: 'demo-summary-$meetingId',
        meetingId: meetingId,
        status: SummaryStatus.queued,
        stale: false,
      );
    }
    return MinutesSummary(
      id: 'demo-summary-$meetingId',
      meetingId: meetingId,
      status: SummaryStatus.ready,
      stale: false,
      summary: const Bilingual(
        en: 'The group raised the merry-go-round contribution and set a late fee; the treasurer banks the cash.',
        sw: 'Kikundi kiliongeza mchango wa mzunguko na kuweka faini ya kuchelewa; mweka hazina ataweka pesa benki.',
      ),
      decisions: const [
        Bilingual(
          en: 'The merry-go-round contribution is KES 1,200 from next month.',
          sw: 'Mchango wa mzunguko ni KES 1,200 kuanzia mwezi ujao.',
        ),
        Bilingual(
          en: 'Members who pay after the 20th pay a KES 100 late fee.',
          sw: 'Wanachama watakaolipa baada ya tarehe 20 watalipa faini ya KES 100.',
        ),
      ],
      actionItems: const [
        SummaryActionItem(
          task: Bilingual(
            en: 'Bank the cash collected at the meeting.',
            sw: 'Kuweka benki pesa zilizokusanywa mkutanoni.',
          ),
          owner: 'Treasurer',
          due: '',
        ),
        SummaryActionItem(
          task: Bilingual(
            en: 'Send every member the new contribution dates.',
            sw: 'Kutuma kwa kila mwanachama tarehe mpya za michango.',
          ),
          owner: 'Secretary',
          due: '',
        ),
      ],
      amounts: const [
        SummaryAmount(
          amount: Money.ofMinor(120000),
          about: Bilingual(en: 'The new merry-go-round contribution.', sw: 'Mchango mpya wa mzunguko.'),
        ),
        SummaryAmount(
          amount: Money.ofMinor(10000),
          about: Bilingual(en: 'The late fee.', sw: 'Faini ya kuchelewa.'),
        ),
      ],
      minutesText:
          'The group raised the merry-go-round contribution and set a late fee; the treasurer banks the cash.\n\n'
          'Decisions:\n- The merry-go-round contribution is KES 1,200 from next month.\n'
          '- Members who pay after the 20th pay a KES 100 late fee.',
    );
  }
}
