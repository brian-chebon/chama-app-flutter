import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The home screen. For now the product name and what it does; the Home task (SPEC §3.2) brings balances, the next
/// contribution due and recent activity.
class HomePage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: l10n.signOut,
            onPressed: () => context.read<AuthBloc>().add(const AuthSignOutRequested()),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.appTagline, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
      ),
    );
  }
}
