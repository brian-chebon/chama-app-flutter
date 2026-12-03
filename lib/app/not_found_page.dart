import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shown for a path the app doesn't know, with a way home.
class NotFoundPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: EmptyView(
        icon: Icons.link_off,
        title: l10n.notFoundTitle,
        message: l10n.notFoundMessage,
        actionLabel: l10n.goHome,
        onAction: () => context.go(Routes.home),
      ),
    );
  }
}
