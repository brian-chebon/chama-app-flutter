import 'dart:async';

import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/native/sms_code_reader.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/auth/presentation/sign_in_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Sign-in (SPEC §3.1): the phone step, then the code step. Needs a [SignInBloc] and the app's [AuthBloc] above it.
class SignInPage extends StatelessWidget {
  /// [demoCode] is shown as a hint in the demo, which has no real accounts. With [smsCodeReader] (Android), the code
  /// step fills in the code from the text once the person allows it, and signs in.
  const new({super.key, this.demoCode, this.smsCodeReader});

  final String? demoCode;
  final SmsCodeReader? smsCodeReader;

  @override
  Widget build(BuildContext context) {
    final expired = context.select<AuthBloc, bool>(
      (auth) => switch (auth.state) {
        AuthSignedOut(:final expired) => expired,
        _ => false,
      },
    );

    return BlocListener<SignInBloc, SignInState>(
      listenWhen: (previous, current) => current is SignInDone,
      listener: (context, state) => context.read<AuthBloc>().add(AuthSessionCreated((state as SignInDone).session)),
      child: Scaffold(
        appBar: AppBar(title: Text(context.l10n.appTitle)),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (expired) ...[_Notice(context.l10n.failureUnauthenticated), const SizedBox(height: 16)],
                    BlocBuilder<SignInBloc, SignInState>(
                      builder: (context, state) => switch (state) {
                        SignInPhoneStep() => _PhoneStep(state),
                        SignInCodeStep() => _CodeStep(state, reader: smsCodeReader),
                        SignInDone() => const SizedBox.shrink(),
                      },
                    ),
                    if (demoCode case final code?) ...[
                      const SizedBox(height: 24),
                      _Notice(context.l10n.signInDemoHint(code), announce: false),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhoneStep extends StatefulWidget {
  const new(this.state);

  final SignInPhoneStep state;

  @override
  State<_PhoneStep> createState() => _PhoneStepState();
}

class _PhoneStepState extends State<_PhoneStep> {
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  void _submit() => context.read<SignInBloc>().add(SignInPhoneSubmitted(_phone.text));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = widget.state;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(l10n.signInTitle),
        const SizedBox(height: 8),
        Text(l10n.signInPhoneIntro),
        const SizedBox(height: 24),
        TextField(
          controller: _phone,
          enabled: !state.submitting,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ()\-.]'))],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: l10n.signInPhoneLabel,
            hintText: '07XX XXX XXX',
            errorText: state.problem == SignInProblem.invalidPhone ? l10n.signInPhoneInvalid : null,
            errorMaxLines: 4,
          ),
        ),
        if (state.failure case final failure?) ...[
          const SizedBox(height: 16),
          _Notice(failure.localizedMessage(l10n), error: true),
        ],
        const SizedBox(height: 24),
        _SubmitButton(label: l10n.signInSendCode, submitting: state.submitting, onPressed: _submit),
      ],
    );
  }
}

class _CodeStep extends StatefulWidget {
  const new(this.state, {this.reader});

  final SignInCodeStep state;
  final SmsCodeReader? reader;

  @override
  State<_CodeStep> createState() => _CodeStepState();
}

class _CodeStepState extends State<_CodeStep> {
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_listenForText());
  }

  @override
  void didUpdateWidget(_CodeStep old) {
    super.didUpdateWidget(old);
    // A new code was sent: wait for its text too.
    if (widget.state.resent && !old.state.resent) {
      unawaited(_listenForText());
    }
  }

  @override
  void dispose() {
    unawaited(widget.reader?.stop());
    _code.dispose();
    super.dispose();
  }

  /// Fills in the code from the sign-in text once the person allows it, unless they have started typing.
  Future<void> _listenForText() async {
    final code = await widget.reader?.waitForCode();
    if (code != null && mounted && _code.text.isEmpty && !widget.state.submitting) {
      _code.text = code;
      _submit();
    }
  }

  void _submit() => context.read<SignInBloc>().add(SignInCodeSubmitted(_code.text));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = widget.state;
    final bloc = context.read<SignInBloc>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(l10n.signInCodeTitle),
        const SizedBox(height: 8),
        // Masked (CLAUDE.md rule 7): enough for people to recognise their own number.
        Text(l10n.signInCodeIntro(state.phone.masked)),
        const SizedBox(height: 24),
        TextField(
          controller: _code,
          enabled: !state.submitting,
          autofocus: true,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          textInputAction: TextInputAction.done,
          // A code filled in from the SMS signs in straight away.
          onChanged: (code) => code.length == 6 ? _submit() : null,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: l10n.signInCodeLabel,
            errorText: switch (state.problem) {
              SignInProblem.incompleteCode => l10n.signInCodeIncomplete,
              SignInProblem.wrongCode => l10n.signInCodeWrong,
              SignInProblem.invalidPhone || null => null,
            },
            errorMaxLines: 4,
          ),
        ),
        if (state.failure case final failure?) ...[
          const SizedBox(height: 16),
          _Notice(failure.localizedMessage(l10n), error: true),
        ] else if (state.resent) ...[
          const SizedBox(height: 16),
          _Notice(l10n.signInCodeResent),
        ],
        const SizedBox(height: 24),
        _SubmitButton(label: l10n.signInTitle, submitting: state.submitting, onPressed: _submit),
        const SizedBox(height: 8),
        TextButton(
          onPressed: state.submitting ? null : () => bloc.add(const SignInCodeResendRequested()),
          child: Text(l10n.signInResendCode),
        ),
        TextButton(
          onPressed: state.submitting ? null : () => bloc.add(const SignInNumberChangeRequested()),
          child: Text(l10n.signInChangeNumber),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.headlineSmall));
}

/// The step's main button. While it waits, it stays labelled (so a screen reader still says what it is) and shows a
/// spinner.
class _SubmitButton extends StatelessWidget {
  const new({required this.label, required this.submitting, required this.onPressed});

  final String label;
  final bool submitting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: submitting ? null : onPressed,
    icon: submitting
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : const SizedBox.shrink(),
    label: Text(label),
  );
}

/// A short message in a tinted box. [announce] has screen readers read it as soon as it appears.
class _Notice extends StatelessWidget {
  const new(this.text, {this.error = false, this.announce = true});

  final String text;
  final bool error;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Semantics(
      liveRegion: announce,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: error ? colors.errorContainer : colors.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(text, style: TextStyle(color: error ? colors.onErrorContainer : colors.onSecondaryContainer)),
        ),
      ),
    );
  }
}
