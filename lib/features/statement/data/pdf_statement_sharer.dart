import 'package:chama_ledger/features/statement/data/statement_pdf.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

typedef SharePdf = Future<bool> Function({required Uint8List bytes, required String filename});

/// Builds the PDF in a background isolate, so a long statement doesn't freeze a budget phone's screen (CLAUDE.md rule
/// 6), then opens the share sheet through printing. On the web, where there are no isolates, `compute` runs it on the
/// page's own thread and printing downloads the file.
final class PdfStatementSharer implements StatementSharer {
  /// [sharePdf] is printing's share sheet; tests pass their own.
  new({SharePdf? sharePdf}) : _sharePdf = sharePdf ?? Printing.sharePdf;

  final SharePdf _sharePdf;

  @override
  Future<void> share(StatementPdfDocument document, {required String fileName}) async {
    final bytes = await compute(buildStatementPdf, document, debugLabel: 'statement PDF');
    await _sharePdf(bytes: bytes, filename: fileName);
  }
}

/// Records what it was asked to share: for widget tests, where printing's platform call never answers.
final class FakeStatementSharer implements StatementSharer {
  final shared = <(StatementPdfDocument, String)>[];

  /// When set, sharing fails with it.
  Exception? error;

  @override
  Future<void> share(StatementPdfDocument document, {required String fileName}) async {
    if (error case final error?) {
      throw error;
    }
    shared.add((document, fileName));
  }
}
