import 'dart:async';

import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/settings/presentation/close_account_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Closing the account (SPEC §3.12): what it means, then a code texted to the person's phone to confirm. Closed, the
/// app signs out; the platform has already revoked every phone's session.
class CloseAccountPage extends StatefulWidget {
  const new({super.key});

  @override
  State<CloseAccountPage> createState() => _CloseAccountPageState();
}

class _CloseAccountPageState extends State<CloseAccountPage> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final danger = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(theme.colorScheme.error),
      foregroundColor: WidgetStatePropertyAll(theme.colorScheme.onError),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.closeAccountTitle)),
      body: BlocConsumer<CloseAccountCubit, CloseAccountState>(
        listener: (context, state) {
          if (state is CloseAccountClosed) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.closeAccountDone)));
            context.read<AuthBloc>().add(const AuthAccountClosed());
          }
        },
        builder: (context, state) {
          final cubit = context.read<CloseAccountCubit>();
          final failure = state.failure;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l10n.closeAccountExplain, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text(l10n.closeAccountRefused, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 24),
              if (state is CloseAccountCodeSent) ...[
                Text(l10n.closeAccountCodeSent),
                const SizedBox(height: 8),
                TextField(
                  controller: _code,
                  decoration: InputDecoration(labelText: l10n.closeAccountCodeLabel),
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  enabled: !state.busy,
                ),
              ],
              if (failure != null) ...[
                const SizedBox(height: 16),
                Text(
                  failure.localizedMessage(l10n),
                  style: TextStyle(color: theme.colorScheme.error),
                  semanticsLabel: failure.localizedMessage(l10n),
                ),
              ],
              const SizedBox(height: 24),
              switch (state) {
                CloseAccountCodeSent(:final busy) => FilledButton(
                  style: danger,
                  onPressed: busy ? null : () => unawaited(cubit.confirm(_code.text)),
                  child: Text(l10n.closeAccountConfirm),
                ),
                CloseAccountIntro(:final busy) => FilledButton(
                  onPressed: busy ? null : () => unawaited(cubit.sendCode()),
                  child: Text(l10n.closeAccountSendCode),
                ),
                CloseAccountClosed() => const SizedBox.shrink(),
              },
              if (state is CloseAccountCodeSent)
                TextButton(
                  onPressed: state.busy ? null : () => unawaited(cubit.sendCode()),
                  child: Text(l10n.closeAccountSendAgain),
                ),
            ],
          );
        },
      ),
    );
  }
}
