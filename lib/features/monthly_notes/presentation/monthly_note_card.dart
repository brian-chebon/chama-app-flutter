import 'dart:async';

import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/monthly_notes/domain/monthly_notes.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The member's latest note on a month, on home (the platform's SPEC §20c): the AI's few sentences, and the figures
/// from the books they were written from, so the member can check one against the other. Nothing shows while it
/// loads, if it fails, or before the first note: home has the numbers either way.
///
/// It takes the request already under way, so home asks for the note at the same time as its own numbers.
class MonthlyNoteCard extends StatefulWidget {
  const new({required this.notes, super.key});

  /// The member's notes, newest first (MonthlyNotesRepository.mine).
  final Future<Result<List<MonthlyNote>>> notes;

  @override
  State<MonthlyNoteCard> createState() => _MonthlyNoteCardState();
}

class _MonthlyNoteCardState extends State<MonthlyNoteCard> {
  MonthlyNote? _note;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final note = switch (await widget.notes) {
      Ok(:final value) => value.where((n) => n.ready && n.note != null).firstOrNull,
      Err() => null,
    };
    if (mounted) {
      setState(() {
        _note = note;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final note = _note;
    if (note == null) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final month = DateFormat.yMMMM(l10n.localeName).format(note.monthStart);

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(l10n.monthlyNoteTitle(month), style: theme.textTheme.titleMedium),
            Text(note.note!),
            Theme(
              // The tile's own dividers would draw lines inside the card.
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: Text(l10n.monthlyNoteFigures, style: theme.textTheme.labelLarge),
                children: [
                  for (final fact in note.facts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $fact', style: theme.textTheme.bodySmall),
                    ),
                  const SizedBox(height: 4),
                  Text(l10n.monthlyNoteFiguresWin, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
