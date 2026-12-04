import 'dart:typed_data';

import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Lays out [document] as an A4 PDF: a header, then each account with its lines in a table that runs on over as many
/// pages as it needs, and "page/pages" with the footer on every page.
///
/// Top-level and free of Flutter, so it can run in a background isolate.
Future<Uint8List> buildStatementPdf(StatementPdfDocument document) {
  final pdf = pw.Document(title: document.title, creator: 'Chama Ledger')
    ..addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(document.footer, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
            pw.Text(
              '${context.pageNumber}/${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
          ],
        ),
        build: (context) => [
          pw.Header(level: 0, text: document.title),
          for (final line in document.headerLines) pw.Text(line),
          pw.SizedBox(height: 12),
          for (final section in document.sections) ..._section(document, section),
        ],
      ),
    );

  return pdf.save();
}

List<pw.Widget> _section(StatementPdfDocument document, StatementPdfSection section) => [
  pw.Header(text: section.name),
  _labelled(section.opening),
  pw.SizedBox(height: 4),
  pw.TableHelper.fromTextArray(
    headers: document.columns,
    data: section.rows,
    headerStyle: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
    cellStyle: const pw.TextStyle(fontSize: 9),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
    cellAlignments: {2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
    headerAlignments: {2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
    columnWidths: {
      0: const pw.FixedColumnWidth(80),
      1: const pw.FlexColumnWidth(),
      2: const pw.FixedColumnWidth(90),
      3: const pw.FixedColumnWidth(90),
    },
  ),
  pw.SizedBox(height: 4),
  for (final total in section.totals) _labelled(total),
  pw.SizedBox(height: 16),
];

pw.Widget _labelled((String, String) pair) =>
    pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text(pair.$1), pw.Text(pair.$2)]);
