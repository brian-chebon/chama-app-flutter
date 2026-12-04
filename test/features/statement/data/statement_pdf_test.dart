import 'dart:convert';
import 'dart:typed_data';

import 'package:chama_ledger/features/statement/data/pdf_statement_sharer.dart';
import 'package:chama_ledger/features/statement/data/statement_pdf.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:flutter_test/flutter_test.dart';

StatementPdfDocument _document({int lines = 12}) => StatementPdfDocument(
  title: 'Statement: Umoja Women Group',
  headerLines: const ['Neema Mfano, member 0002', 'Jan 1, 2026 to Dec 3, 2026'],
  columns: const ['Date', 'Details', 'Amount', 'Balance'],
  sections: [
    StatementPdfSection(
      name: 'Member savings',
      opening: ('Opening balance', 'KES 0.00'),
      rows: [
        for (var i = 1; i <= lines; i++) ['Jan $i, 2026', 'Contribution', 'KES 1,000.00', 'KES $i,000.00'],
      ],
      totals: const [('Money in', 'KES 12,000.00'), ('Money out', 'KES 0.00'), ('Closing balance', 'KES 12,000.00')],
    ),
  ],
  footer: 'Made on Dec 3, 2026 with Chama Ledger',
);

/// The number of pages, from the PDF's page objects.
int _pages(Uint8List pdf) => RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf)).length;

void main() {
  test('makes a one-page A4 PDF of a short statement', () async {
    final pdf = await buildStatementPdf(_document());

    expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
    expect(_pages(pdf), 1);
  });

  test('runs a long statement on over more pages', () async {
    final pdf = await buildStatementPdf(_document(lines: 400));

    expect(_pages(pdf), greaterThan(5));
  });

  test('builds the PDF in a background isolate, then shares it under its name', () async {
    final shared = <(Uint8List, String)>[];
    final sharer = PdfStatementSharer(
      sharePdf: ({required bytes, required filename}) async {
        shared.add((bytes, filename));
        return true;
      },
    );

    await sharer.share(_document(), fileName: 'statement-0002-2026-01-01-2026-12-03.pdf');

    expect(shared.single.$2, 'statement-0002-2026-01-01-2026-12-03.pdf');
    expect(latin1.decode(shared.single.$1.sublist(0, 5)), '%PDF-');
  });
}
