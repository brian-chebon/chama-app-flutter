import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/auth/presentation/app_lock_cubit.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Covers the app while [AppLockCubit] is locked. Shows the phone's prompt straight away; signing out is the way out
/// for someone whose fingerprint or PIN no longer works.
class LockScreen extends StatefulWidget {
  const new({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _unlock() : null);
  }

  Future<void> _unlock() => context.read<AppLockCubit>().unlock(reason: context.l10n.appLockReason);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<AppLockCubit>().state;
    final authenticating = state is AppLockLocked && state.authenticating;
    final failed = state is AppLockLocked && state.failed;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ExcludeSemantics(child: Icon(Icons.lock_outline, size: 48)),
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.appLockTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(l10n.appLockMessage, textAlign: TextAlign.center),
                  if (failed) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l10n.appLockFailed,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(onPressed: authenticating ? null : _unlock, child: Text(l10n.appLockUnlock)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: authenticating ? null : () => context.read<AuthBloc>().add(const AuthSignOutRequested()),
                    child: Text(l10n.signOut),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
