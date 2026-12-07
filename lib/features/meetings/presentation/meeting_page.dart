import 'dart:async';

import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/live_refresh.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_cubit.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_labels.dart';
import 'package:chama_ledger/features/meetings/presentation/minutes_summary_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// One meeting (app SPEC §3, item 7): when and where, the agenda, this person's attendance and the published minutes.
/// An official also marks the attendance here, with or without signal: each mark waits in the outbox until it is sent.
class MeetingPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<MeetingCubit>().state;

    return Scaffold(
      // "Live" while marks and the meeting's status arrive by themselves (MeetingCubit listens).
      appBar: AppBar(title: Text(l10n.meetingsTitle), actions: const [LiveChip()]),
      body: switch (state) {
        MeetingLoading() => const LoadingView(),
        MeetingFailed(:final failure) => ErrorView(failure: failure, onRetry: context.read<MeetingCubit>().load),
        final MeetingReady ready => _Details(state: ready),
      },
    );
  }
}

class _Details extends StatelessWidget {
  const new({required this.state});

  final MeetingReady state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final meeting = state.meeting;
    final local = meeting.scheduledAt.toLocal();
    final minutes = meeting.minutes;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(meeting.title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          [
            '${localizations.formatFullDate(local)}, ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}',
            ?meeting.location,
          ].join(' · '),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            Chip(label: Text(meeting.status.label(l10n))),
            if (meeting.myAttendance case final mine?) Chip(label: Text(l10n.meetingYou(mine.label(l10n)))),
          ],
        ),
        if (meeting.live case final live?) _LiveBoardCard(live: live, marked: meeting.marked),
        if (meeting.status == MeetingStatus.held)
          Text(
            l10n.meetingCounts(
              meeting.counts[AttendanceStatus.present] ?? 0,
              meeting.counts[AttendanceStatus.late] ?? 0,
              meeting.counts[AttendanceStatus.absent] ?? 0,
              meeting.counts[AttendanceStatus.apology] ?? 0,
            ),
          ),
        if (meeting.agenda case final agenda?) ...[_Heading(l10n.meetingAgenda), Text(agenda)],
        if (state.members.isNotEmpty) ...[
          _Heading(l10n.meetingAttendance),
          Text(l10n.meetingMarkHelp, style: theme.textTheme.bodySmall),
          if (state.error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error.localizedMessage(l10n), style: TextStyle(color: theme.colorScheme.error)),
            ),
          for (final member in state.members) _Roll(member: member, state: state),
        ],
        _Heading(l10n.meetingMinutes),
        if (minutes == null)
          Text(l10n.meetingNoMinutes)
        else ...[
          if (minutes.status != 'published') Text(l10n.meetingMinutesDraft, style: theme.textTheme.bodySmall),
          Text(minutes.body),
          if (minutes.resolutions.isNotEmpty) ...[
            _Heading(l10n.meetingResolutions),
            for (final (i, r) in minutes.resolutions.indexed) Text('${i + 1}. $r'),
          ],
          // Officials can have the draft summarised by AI while it can still change (platform SPEC §20b).
          if (context.read<MeetingCubit>().official &&
              minutes.status != 'published' &&
              meeting.status != MeetingStatus.cancelled &&
              minutes.body.trim().isNotEmpty)
            const MinutesSummaryCard(),
        ],
      ],
    );
  }
}

/// One member's line on the official's attendance list.
class _Roll extends StatelessWidget {
  const new({required this.member, required this.state});

  final MeetingMember member;
  final MeetingReady state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = state.marks[member.id];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('${member.memberNo} ${member.name}')),
              if (state.queued.contains(member.id))
                Icon(Icons.cloud_upload_outlined, size: 18, semanticLabel: l10n.meetingMarkQueued),
            ],
          ),
          const SizedBox(height: 4),
          SegmentedButton<AttendanceStatus>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: [for (final s in AttendanceStatus.values) ButtonSegment(value: s, label: Text(s.label(l10n)))],
            selected: {?status},
            onSelectionChanged: (selected) {
              if (selected.isNotEmpty) {
                unawaited(context.read<MeetingCubit>().mark(member.id, selected.single));
              }
            },
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );
}

/// The live board (platform SPEC §9): marks and the day's money, rising as officials mark and the treasurer records.
class _LiveBoardCard extends StatelessWidget {
  const new({required this.live, required this.marked});

  final LiveBoard live;
  final int marked;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.meetingLiveTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(l10n.meetingLiveMarked(marked, live.members)),
            Text(l10n.meetingLiveCollected(live.collected.format(locale: l10n.localeName), live.payments)),
          ],
        ),
      ),
    );
  }
}
