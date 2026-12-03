import 'package:material_ui/material_ui.dart';

/// A centred icon, title and message, with an optional button: an empty list, a missing page, or (through `ErrorView`)
/// a failure.
///
/// It scrolls instead of overflowing at 200% text (CLAUDE.md rule 5). The icon is decorative, so screen readers hear
/// only the words, and the title is marked as a heading.
class EmptyView extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    super.key,
    this.message,
    this.actionLabel,
    this.onAction,
    this.announce = false,
  });

  final IconData icon;

  final String title;

  final String? message;

  /// The button's text. The button shows only when [onAction] is set too.
  final String? actionLabel;

  final VoidCallback? onAction;

  /// Whether screen readers read the title out as soon as it appears, as they should for an error.
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final label = actionLabel;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 48, color: muted)),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                liveRegion: announce,
                child: Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
              ),
              if (message case final message?) ...[
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ],
              if (label != null && onAction != null) ...[
                const SizedBox(height: 24),
                FilledButton.tonal(onPressed: onAction, child: Text(label)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
