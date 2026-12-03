import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:material_ui/material_ui.dart';

/// What a screen shows when loading failed: why, in the user's language, and "Try again" when that might help.
///
/// The button shows only when [onRetry] is set and the failure is retryable: trying again after a 403 would only fail
/// the same way. Screen readers announce the error as soon as it appears.
class ErrorView extends StatelessWidget {
  const new({required this.failure, super.key, this.onRetry});

  final Failure failure;

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return EmptyView(
      icon: Icons.error_outline,
      title: l10n.errorTitle,
      message: failure.localizedMessage(l10n),
      actionLabel: l10n.retry,
      onAction: failure.isRetryable ? onRetry : null,
      announce: true,
    );
  }
}
