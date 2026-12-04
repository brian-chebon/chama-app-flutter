/// A statement as its PDF shows it, with every string already in the reader's language and every amount and date
/// already formatted.
///
/// The PDF is laid out in a background isolate (CLAUDE.md rule 6), and a fresh isolate has neither the app's
/// translations nor intl's date symbols. So everything that needs a locale happens before, on the main isolate, and
/// only this plain data crosses over.
final class StatementPdfDocument {
  const new({
    required this.title,
    required this.headerLines,
    required this.columns,
    required this.sections,
    required this.footer,
  });

  /// "Statement: Umoja Women Group".
  final String title;

  /// Who it is for and the dates it covers.
  final List<String> headerLines;

  /// The table's column headings: date, details, amount, balance.
  final List<String> columns;

  final List<StatementPdfSection> sections;

  /// When and by what it was made, at the foot of every page.
  final String footer;
}

/// One account: its name, its opening line, a row per statement line, and its totals.
final class StatementPdfSection {
  const new({required this.name, required this.opening, required this.rows, required this.totals});

  final String name;

  /// The opening balance as a label and an amount.
  final (String, String) opening;

  /// One row per line, with as many cells as [StatementPdfDocument.columns].
  final List<List<String>> rows;

  /// Money in, money out and the closing balance, each as a label and an amount.
  final List<(String, String)> totals;
}

/// Turns a statement into a file and hands it to the phone's share sheet (or, on the web, downloads it).
abstract interface class StatementSharer {
  Future<void> share(StatementPdfDocument document, {required String fileName});
}
