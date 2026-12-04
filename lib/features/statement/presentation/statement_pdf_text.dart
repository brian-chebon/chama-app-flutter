import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:chama_ledger/features/statement/presentation/entry_type_label.dart';
import 'package:intl/intl.dart';

/// [statement] as its PDF shows it, in [l10n]'s language, made on [madeOn].
StatementPdfDocument statementPdfDocument(
  Statement statement, {
  required String groupName,
  required AppLocalizations l10n,
  required DateTime madeOn,
}) {
  final date = DateFormat.yMMMd(l10n.localeName);
  String money(Money amount) => amount.format(locale: l10n.localeName);

  return StatementPdfDocument(
    title: l10n.statementPdfTitle(groupName),
    headerLines: [
      l10n.statementMember(statement.memberName, statement.memberNo),
      l10n.statementPeriod(date.format(statement.from), date.format(statement.to)),
    ],
    columns: [l10n.statementPdfDate, l10n.statementPdfDetails, l10n.statementPdfAmount, l10n.statementPdfBalance],
    sections: [
      for (final account in statement.accounts)
        StatementPdfSection(
          name: account.name,
          opening: (l10n.statementOpening, money(account.opening)),
          rows: [
            for (final line in account.lines)
              [date.format(line.date), line.type.label(l10n), money(line.amount), money(line.balance)],
          ],
          totals: [
            (l10n.statementMoneyIn, money(account.moneyIn)),
            (l10n.statementMoneyOut, money(account.moneyOut)),
            (l10n.statementClosing, money(account.closing)),
          ],
        ),
    ],
    footer: l10n.statementPdfMadeOn(date.format(madeOn)),
  );
}

/// "statement-0002-2026-01-01-2026-12-03.pdf", as the platform names its own statement PDFs.
String statementFileName(Statement statement) {
  final day = DateFormat('yyyy-MM-dd');
  return 'statement-${statement.memberNo}-${day.format(statement.from)}-${day.format(statement.to)}.pdf';
}
