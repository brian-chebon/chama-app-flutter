import 'dart:async';

import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/ask/domain/ask.dart';
import 'package:chama_ledger/features/ask/presentation/ask_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Ask the records (the platform's SPEC §20a): a member asks about the constitution, by-laws or minutes, and reads the
/// answer with the passages it quotes, so they can check it. Only they see their questions.
class AskPage extends StatefulWidget {
  const new({super.key});

  @override
  State<AskPage> createState() => _AskPageState();
}

class _AskPageState extends State<AskPage> {
  final _question = TextEditingController();

  /// The platform's limit.
  static const _maxLength = 500;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (await context.read<AskCubit>().ask(_question.text) && mounted) {
      _question.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.askTitle)),
      body: BlocBuilder<AskCubit, AskState>(
        builder: (context, state) {
          if (state.loading && state.questions.isEmpty) {
            return const LoadingView();
          }
          if (state.loadError case final failure? when state.questions.isEmpty) {
            return ErrorView(failure: failure, onRetry: () => unawaited(context.read<AskCubit>().load()));
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l10n.askIntro, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _question,
                maxLength: _maxLength,
                minLines: 2,
                maxLines: 5,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  labelText: l10n.askQuestionLabel,
                  hintText: l10n.askHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (state.error case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    error.localizedMessage(l10n),
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: state.asking || state.waiting ? null : () => unawaited(_send()),
                  icon: const Icon(Icons.send),
                  label: Text(l10n.askSend),
                ),
              ),
              const SizedBox(height: 8),
              Text(l10n.askCheckQuotes, style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
              for (final question in state.questions) _QuestionCard(question: question, stalled: state.stalled),
            ],
          );
        },
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const new({required this.question, required this.stalled});

  final RecordsQuestion question;
  final bool stalled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(question.question, style: theme.textTheme.titleSmall),
            switch (question.status) {
              AskStatus.queued when stalled => Row(
                children: [
                  Expanded(child: Text(l10n.askStillWorking)),
                  TextButton(onPressed: context.read<AskCubit>().checkAgain, child: Text(l10n.askCheckAgain)),
                ],
              ),
              AskStatus.queued => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [Text(l10n.askLooking), const LinearProgressIndicator()],
              ),
              AskStatus.refused || AskStatus.failed => Text(
                question.problem ?? l10n.failureServer,
                style: TextStyle(color: theme.colorScheme.error),
              ),
              AskStatus.ready => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  SelectableText(question.answer ?? ''),
                  if (question.quotes.isNotEmpty) Text(l10n.askFromRecords, style: theme.textTheme.labelMedium),
                  for (final quote in question.quotes) _Quote(quote: quote),
                  if (question.recordsLeftOut > 0) Text(l10n.askLeftOut, style: theme.textTheme.bodySmall),
                ],
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// A quoted passage with the record it came from.
class _Quote extends StatelessWidget {
  const new({required this.quote});

  final RecordQuote quote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsetsDirectional.only(start: 12),
      decoration: BoxDecoration(
        border: BorderDirectional(start: BorderSide(color: theme.colorScheme.outlineVariant, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(quote.text, style: theme.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
          Text(quote.title, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
