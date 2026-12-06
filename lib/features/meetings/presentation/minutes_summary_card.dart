import 'dart:async';

import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/meetings/domain/minutes_summary.dart';
import 'package:chama_ledger/features/meetings/presentation/minutes_summary_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The AI summary of the draft notes, for an official (platform SPEC §20b): ask for it, read it in either language, and
/// copy it for the minutes, which are edited and published on the web. It is a suggestion, never the record.
class MinutesSummaryCard extends StatefulWidget {
  const new({super.key});

  @override
  State<MinutesSummaryCard> createState() => _MinutesSummaryCardState();
}

class _MinutesSummaryCardState extends State<MinutesSummaryCard> {
  /// The language shown; null follows the app's.
  String? _language;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cubit = context.read<MinutesSummaryCubit>();
    final state = context.watch<MinutesSummaryCubit>().state;
    final summary = state.summary;
    final language = _language ?? (l10n.localeName.startsWith('sw') ? 'sw' : 'en');
    final busy = state.asking || summary?.status == SummaryStatus.queued;

    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.meetingAiTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(l10n.meetingAiHelp, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            if (state.error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(error.localizedMessage(l10n), style: TextStyle(color: theme.colorScheme.error)),
              ),
            if (state.loading)
              const LinearProgressIndicator()
            else if (busy) ...[
              Row(
                children: [
                  const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(l10n.meetingAiMaking)),
                ],
              ),
              if (state.stalled)
                TextButton(onPressed: () => unawaited(cubit.load()), child: Text(l10n.meetingAiCheckAgain)),
            ] else ...[
              if (summary != null && summary.status == SummaryStatus.ready)
                _Summary(summary: summary, language: language, onLanguage: (code) => setState(() => _language = code))
              else if (summary?.problem case final problem?)
                Text(problem, style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (summary?.minutesText case final text? when summary?.status == SummaryStatus.ready)
                    FilledButton.icon(
                      onPressed: () => unawaited(_copy(context, text)),
                      icon: const Icon(Icons.copy),
                      label: Text(l10n.meetingAiCopy),
                    ),
                  if (summary == null)
                    FilledButton.icon(
                      onPressed: () => unawaited(cubit.ask()),
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(l10n.meetingAiAsk),
                    )
                  else if (summary.stale || summary.status != SummaryStatus.ready)
                    OutlinedButton(onPressed: () => unawaited(cubit.ask()), child: Text(l10n.meetingAiAgain)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.l10n.meetingAiCopied;
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(copied)));
  }
}

class _Summary extends StatelessWidget {
  const new({required this.summary, required this.language, required this.onLanguage});

  final MinutesSummary summary;
  final String language;
  final ValueChanged<String> onLanguage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    String say(Bilingual text) => text.inLanguage(language);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.stale)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Chip(avatar: const Icon(Icons.history, size: 18), label: Text(l10n.meetingAiStale)),
          ),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'en', label: Text(l10n.meetingAiEnglish)),
            ButtonSegment(value: 'sw', label: Text(l10n.meetingAiSwahili)),
          ],
          selected: {language},
          onSelectionChanged: (choice) => onLanguage(choice.single),
        ),
        const SizedBox(height: 12),
        if (summary.summary case final text?) Text(say(text)),
        if (summary.decisions.isNotEmpty) ...[
          _Label(l10n.meetingAiDecisions),
          for (final decision in summary.decisions) Text('• ${say(decision)}'),
        ],
        if (summary.actionItems.isNotEmpty) ...[
          _Label(l10n.meetingAiActions),
          for (final item in summary.actionItems)
            Text(
              [
                '• ${say(item.task)}',
                if (item.owner.isNotEmpty || item.due.isNotEmpty)
                  '(${[if (item.owner.isNotEmpty) item.owner, if (item.due.isNotEmpty) l10n.meetingAiDue(item.due)].join(', ')})',
              ].join(' '),
            ),
        ],
        if (summary.amounts.isNotEmpty) ...[
          _Label(l10n.meetingAiAmounts),
          for (final amount in summary.amounts)
            Text('• ${amount.amount.format(locale: l10n.localeName)}: ${say(amount.about)}'),
        ],
        const SizedBox(height: 4),
        Text(l10n.meetingAiCheck, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}
