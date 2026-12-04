import 'package:chama_ledger/core/demo/demo_data.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/statement/presentation/statement_pdf_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  final demo = DemoData.seeded(today: DateTime(2026, 12, 3));
  final umoja = demo.memberships.first;
  final statement = demo.statement(groupId: umoja.group.id, memberId: umoja.id)!;

  setUpAll(() => initializeDateFormatting('sw'));

  test('names the file as the platform names its statement PDFs', () {
    expect(statementFileName(statement), 'statement-0002-2026-01-01-2026-12-03.pdf');
  });

  test("puts every string in the reader's language, ready for the isolate", () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('sw'));

    final document = statementPdfDocument(
      statement,
      groupName: 'Umoja Women Group',
      l10n: l10n,
      madeOn: DateTime(2026, 12, 3),
    );

    expect(document.title, 'Taarifa ya akaunti: Umoja Women Group');
    expect(document.headerLines, ['Neema Mfano, mwanachama namba 0002', '1 Jan 2026 hadi 3 Des 2026']);
    expect(document.columns, ['Tarehe', 'Maelezo', 'Kiasi', 'Salio']);
    expect(document.footer, 'Imetolewa tarehe 3 Des 2026 kwa Chama Ledger');

    final savings = document.sections.first;
    expect(savings.name, 'Member savings');
    expect(savings.opening, ('Salio la mwanzo', 'KES 0.00'));
    expect(savings.rows.last, ['4 Nov 2026', 'Mchango', 'KES 1,000.00', 'KES 10,500.00']);
    expect(savings.totals.last, ('Salio la mwisho', 'KES 10,500.00'));
    expect(document.sections.map((s) => s.rows.length), [11, 11]);
  });
}
