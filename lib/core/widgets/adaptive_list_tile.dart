import 'package:material_ui/material_ui.dart';

/// A [ListTile] whose [trailing] (an amount, a picker) moves under the title once the text is larger than 130%. Beside
/// the title on a 360 dp phone at 200%, it would squeeze the title to nothing, or not fit at all (SPEC §8).
class AdaptiveListTile extends StatelessWidget {
  const new({required this.title, super.key, this.subtitle, this.trailing, this.onTap});

  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Above this text scale the trailing widget goes under the title.
  static const stackAbove = 1.3;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    final stacked = trailing != null && MediaQuery.textScalerOf(context).scale(1) > stackAbove;
    if (!stacked) {
      return ListTile(title: title, subtitle: subtitle, trailing: trailing, onTap: onTap);
    }

    return ListTile(
      title: title,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?subtitle,
          Padding(padding: const EdgeInsets.only(top: 4), child: trailing),
        ],
      ),
      onTap: onTap,
    );
  }
}
