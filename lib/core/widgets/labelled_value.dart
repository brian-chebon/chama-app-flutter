import 'package:material_ui/material_ui.dart';

/// A label on the left and its value, usually an amount, on the right: "Loan balance ... KES 0.00".
///
/// When both don't fit on one line, as at 200% text on a small phone, the value moves under the label instead of
/// overflowing (CLAUDE.md rule 5). Screen readers hear the pair as one item: "Loan balance, KES 0.00".
class LabelledValue extends StatelessWidget {
  const new({
    required this.label,
    required this.value,
    super.key,
    this.valueStyle,
    this.labelStyle,
    this.mergeSemantics = true,
  });

  final String label;
  final String value;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;

  /// False when the row sits inside a larger item that merges its own semantics, such as a statement line with its
  /// date: a nested `MergeSemantics` would split that item in two for screen readers.
  final bool mergeSemantics;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        children: [
          Text(label, style: labelStyle),
          Text(value, style: valueStyle ?? Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );

    return mergeSemantics ? MergeSemantics(child: row) : row;
  }
}
