import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// A skeleton of a list while it loads (SPEC §8): placeholder rows that pulse gently.
///
/// - The rows hold still when the phone asks for less motion (Settings → Accessibility → Remove animations).
/// - One fade animates the whole skeleton, which is cheap on a low-end phone (CLAUDE.md rule 6).
/// - Screen readers hear "Loading" once, not the empty shapes.
class LoadingView extends StatefulWidget {
  const new({super.key, this.rows = 6});

  /// How many placeholder rows to draw.
  final int rows;

  @override
  State<LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<LoadingView> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.4,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;

    return Semantics(
      label: context.l10n.loading,
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: _pulse,
          child: ListView.builder(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            itemCount: widget.rows,
            itemBuilder: (context, _) => _SkeletonRow(color: color),
          ),
        ),
      ),
    );
  }
}

/// A grey circle and two grey lines, the shape of a list tile.
class _SkeletonRow extends StatelessWidget {
  const new({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          _Block(color: color, width: 40, height: 40, radius: 20),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(widthFactor: 0.6, child: _Block(color: color, height: 14)),
                const SizedBox(height: 8),
                FractionallySizedBox(widthFactor: 0.35, child: _Block(color: color, height: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const new({required this.color, required this.height, this.width, this.radius = 4});

  final Color color;
  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
      ),
    );
  }
}
