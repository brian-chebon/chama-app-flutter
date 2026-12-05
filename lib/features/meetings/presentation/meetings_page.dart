import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:chama_ledger/features/meetings/presentation/meeting_labels.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The group's meetings: what comes next, then the past ones with this person's attendance (app SPEC §3, item 7).
class MeetingsPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.meetingsTitle)),
      body: switch (groups) {
        GroupsLoaded(:final selected) => _Meetings(key: ValueKey(selected.group.id), groupId: selected.group.id),
        _ => const LoadingView(),
      },
    );
  }
}

class _Meetings extends StatefulWidget {
  const new({required this.groupId, super.key});

  final String groupId;

  @override
  State<_Meetings> createState() => _MeetingsState();
}

class _MeetingsState extends State<_Meetings> {
  late Future<Result<List<Meeting>>> _meetings = getIt<MeetingsRepository>().meetings(widget.groupId);

  Future<void> _reload() async {
    final next = getIt<MeetingsRepository>().meetings(widget.groupId);
    setState(() {
      _meetings = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return FutureBuilder(
      future: _meetings,
      builder: (context, snapshot) => switch (snapshot.data) {
        null => const LoadingView(),
        Err(:final failure) => ErrorView(failure: failure, onRetry: () => unawaited(_reload())),
        Ok(:final value) when value.isEmpty => EmptyView(icon: Icons.event, title: l10n.meetingsNone),
        Ok(:final value) => RefreshIndicator(onRefresh: _reload, child: _list(context, value)),
      },
    );
  }

  Widget _list(BuildContext context, List<Meeting> meetings) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final upcoming = [
      for (final m in meetings.reversed)
        if (m.isOpen && m.scheduledAt.isAfter(now.subtract(const Duration(days: 1)))) m,
    ];
    final past = [
      for (final m in meetings)
        if (!upcoming.contains(m)) m,
    ];

    return ListView(
      children: [
        if (upcoming.isNotEmpty) _heading(context, l10n.meetingsUpcoming),
        for (final m in upcoming) _tile(context, m),
        if (past.isNotEmpty) _heading(context, l10n.meetingsPast),
        for (final m in past) _tile(context, m),
      ],
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
  );

  Widget _tile(BuildContext context, Meeting meeting) {
    final l10n = context.l10n;
    final localizations = MaterialLocalizations.of(context);
    final local = meeting.scheduledAt.toLocal();

    return ListTile(
      leading: const Icon(Icons.event),
      title: Text(meeting.title),
      subtitle: Text(
        [
          '${localizations.formatMediumDate(local)}, ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}',
          if (meeting.myAttendance case final mine?) mine.label(l10n),
          if (meeting.status != MeetingStatus.scheduled) meeting.status.label(l10n),
        ].join(' · '),
      ),
      trailing: meeting.minutes?.status == 'published'
          ? Icon(Icons.description_outlined, semanticLabel: l10n.meetingMinutes)
          : null,
      onTap: () => unawaited(context.push(Routes.meeting(meeting.id))),
    );
  }
}
