import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/payments/domain/payments.dart';
import 'package:chama_ledger/features/payments/presentation/pay_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Paying a contribution by M-Pesa (app SPEC §3, item 3): choose the contribution and amount, get the prompt on the
/// phone, and see how it ended. [scheduleId] preselects a contribution, as the home screen's "Pay" does.
class PayPage extends StatelessWidget {
  const new({this.scheduleId, super.key});

  final String? scheduleId;

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.payTitle)),
      body: switch (groups) {
        GroupsLoaded(:final selected) => BlocProvider(
          key: ValueKey(selected.group.id),
          create: (context) => PayCubit(getIt<PaymentsRepository>(), selected.group.id, live: getIt<Realtime>().mine()),
          child: _Pay(groupId: selected.group.id, scheduleId: scheduleId),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Pay extends StatefulWidget {
  const new({required this.groupId, this.scheduleId});

  final String groupId;
  final String? scheduleId;

  @override
  State<_Pay> createState() => _PayState();
}

class _PayState extends State<_Pay> {
  late Future<Result<GroupSummary>> _summary = _load();
  final _amount = TextEditingController();
  final _phone = TextEditingController();
  String? _scheduleId;
  String? _amountError;

  /// M-Pesa's limit for one payment (platform SPEC §10).
  static const _max = Money.ofMinor(25000000);

  @override
  void dispose() {
    _amount.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _summary = _load();
  });

  /// The person's contributions in the group, with the one asked for (or the first) chosen before the form shows.
  Future<Result<GroupSummary>> _load() async {
    final result = await getIt<GroupsRepository>().summary(widget.groupId);
    if (result case Ok(:final value) when value.contributions.isNotEmpty) {
      final contributions = value.contributions;
      _choose(contributions.firstWhere((c) => c.scheduleId == widget.scheduleId, orElse: () => contributions.first));
    }
    return result;
  }

  /// Picks [standing] and suggests what is owed on it.
  void _choose(ContributionStanding standing) {
    _scheduleId = standing.scheduleId;
    _amount.text = standing.arrears.isPositive ? standing.arrears.toDecimalString() : '';
    _amountError = null;
  }

  Money? _validAmount() {
    final amount = switch (_amount.text.trim()) {
      '' => null,
      final text => _tryParse(text),
    };
    final valid = amount != null && amount.minor % 100 == 0 && amount.isPositive && amount <= _max;
    setState(() => _amountError = valid ? null : context.l10n.payAmountInvalid);
    return valid ? amount : null;
  }

  static Money? _tryParse(String text) {
    try {
      return Money.parse(text);
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return FutureBuilder(
      future: _summary,
      builder: (context, snapshot) => switch (snapshot.data) {
        null => const LoadingView(),
        Err(:final failure) => ErrorView(failure: failure, onRetry: _reload),
        Ok(:final value) when value.contributions.isEmpty => EmptyView(
          icon: Icons.payments_outlined,
          title: l10n.payNothing,
        ),
        Ok(:final value) => BlocBuilder<PayCubit, PayState>(
          builder: (context, state) => switch (state) {
            final PayForm form => _form(context, value.contributions, form),
            final PayWaiting waiting => _Waiting(state: waiting),
            PayPaid(:final payment) => _Paid(payment: payment),
            PayFailed(:final payment) => _Failed(payment: payment),
          },
        ),
      },
    );
  }

  Widget _form(BuildContext context, List<ContributionStanding> contributions, PayForm form) {
    final l10n = context.l10n;
    final cubit = context.read<PayCubit>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          initialValue: _scheduleId,
          decoration: InputDecoration(labelText: l10n.paySchedule),
          items: [for (final c in contributions) DropdownMenuItem(value: c.scheduleId, child: Text(c.scheduleName))],
          onChanged: form.sending
              ? null
              : (id) => setState(() => _choose(contributions.firstWhere((c) => c.scheduleId == id))),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          enabled: !form.sending,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.payAmount, errorText: _amountError),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _phone,
          enabled: !form.sending,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: l10n.payPhone, helperText: l10n.payPhoneHelp),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          icon: form.sending
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.phone_android),
          label: Text(l10n.paySend),
          onPressed: form.sending
              ? null
              : () {
                  if (_validAmount() case final amount?) {
                    final phone = _phone.text.trim();
                    unawaited(
                      cubit.pay(
                        target: PaymentTarget.contribution(_scheduleId!),
                        amount: amount,
                        phone: phone.isEmpty ? null : phone,
                      ),
                    );
                  }
                },
        ),
        if (form.error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(error.localizedMessage(l10n), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
      ],
    );
  }
}

/// Paying one of the person's fines or a repayment on their loan by M-Pesa (platform SPEC §10): the amount starts at
/// what is owed, in whole shillings, and can be less. [title] says what it is, as the screen that opened it showed it.
class PayDuePage extends StatelessWidget {
  const new({required this.target, required this.owed, required this.title, super.key});

  final PaymentTarget target;
  final Money owed;
  final String title;

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.payTitle)),
      body: switch (groups) {
        GroupsLoaded(:final selected) => BlocProvider(
          key: ValueKey('${selected.group.id}/${target.id}'),
          create: (context) => PayCubit(getIt<PaymentsRepository>(), selected.group.id, live: getIt<Realtime>().mine()),
          child: BlocBuilder<PayCubit, PayState>(
            builder: (context, state) => switch (state) {
              final PayForm form => _DueForm(target: target, owed: owed, title: title, form: form),
              final PayWaiting waiting => _Waiting(state: waiting),
              PayPaid(:final payment) => _Paid(payment: payment),
              PayFailed(:final payment) => _Failed(payment: payment),
            },
          ),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _DueForm extends StatefulWidget {
  const new({required this.target, required this.owed, required this.title, required this.form});

  final PaymentTarget target;
  final Money owed;
  final String title;
  final PayForm form;

  @override
  State<_DueForm> createState() => _DueFormState();
}

class _DueFormState extends State<_DueForm> {
  /// The most one prompt can pay: what is owed, but never past M-Pesa's limit.
  late final Money _cap = widget.owed <= _PayState._max ? widget.owed : _PayState._max;

  // M-Pesa takes whole shillings: suggest the most it can take, rounded down.
  late final _amount = TextEditingController(text: Money.ofMinor(_cap.minor - _cap.minor % 100).toDecimalString());
  final _phone = TextEditingController();
  String? _amountError;

  @override
  void dispose() {
    _amount.dispose();
    _phone.dispose();
    super.dispose();
  }

  Money? _validAmount() {
    final amount = _PayState._tryParse(_amount.text.trim());
    final valid = amount != null && amount.minor % 100 == 0 && amount.isPositive && amount <= _cap;
    setState(
      () =>
          _amountError = valid ? null : context.l10n.payDueAmountInvalid(_cap.format(locale: context.l10n.localeName)),
    );
    return valid ? amount : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<PayCubit>();
    final form = widget.form;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
        Text(l10n.payDueOwed(widget.owed.format(locale: l10n.localeName))),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          enabled: !form.sending,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.payAmount, errorText: _amountError),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _phone,
          enabled: !form.sending,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: l10n.payPhone, helperText: l10n.payPhoneHelp),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          icon: form.sending
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.phone_android),
          label: Text(l10n.paySend),
          onPressed: form.sending
              ? null
              : () {
                  if (_validAmount() case final amount?) {
                    final phone = _phone.text.trim();
                    unawaited(cubit.pay(target: widget.target, amount: amount, phone: phone.isEmpty ? null : phone));
                  }
                },
        ),
        if (form.error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(error.localizedMessage(l10n), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
      ],
    );
  }
}

/// The prompt is on the phone: what to do there, and what to do when M-Pesa is slow.
class _Waiting extends StatelessWidget {
  const new({required this.state});

  final PayWaiting state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<PayCubit>();
    final payment = state.payment;

    return _Outcome(
      icon: Icons.phone_android,
      title: l10n.payWaitingTitle,
      lines: [
        l10n.payWaitingBody(payment.amount.format(locale: l10n.localeName), payment.targetName),
        if (state.slow) l10n.paySlow,
      ],
      actions: [
        if (state.slow)
          FilledButton(
            onPressed: state.checking ? null : () => unawaited(cubit.checkStatus()),
            child: Text(l10n.payCheckStatus),
          )
        else
          const Center(child: CircularProgressIndicator()),
        TextButton(onPressed: cubit.stopWaiting, child: Text(l10n.payStopWaiting)),
        Text(l10n.payStopWaitingNote, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _Paid extends StatelessWidget {
  const new({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return _Outcome(
      icon: Icons.check_circle,
      color: Theme.of(context).colorScheme.primary,
      title: l10n.payPaidTitle,
      lines: [
        l10n.payPaidBody((payment.paidAmount ?? payment.amount).format(locale: l10n.localeName), payment.targetName),
        switch (payment.receipt) {
          final receipt? => l10n.payReceipt(receipt),
          null => l10n.payReceiptLater,
        },
      ],
      actions: [
        FilledButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(l10n.payDone)),
        TextButton(onPressed: context.read<PayCubit>().startOver, child: Text(l10n.payAnother)),
      ],
    );
  }
}

class _Failed extends StatelessWidget {
  const new({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return _Outcome(
      icon: Icons.error_outline,
      color: Theme.of(context).colorScheme.error,
      title: l10n.payFailedTitle,
      lines: [payment.resultDescription ?? l10n.payFailedUnknown],
      actions: [FilledButton(onPressed: context.read<PayCubit>().startOver, child: Text(l10n.payTryAgain))],
    );
  }
}

/// A centred icon, title and lines, with the next steps under them. The title is a live region, so a screen reader
/// announces when the payment ends.
class _Outcome extends StatelessWidget {
  const new({required this.icon, required this.title, required this.lines, required this.actions, this.color});

  final IconData icon;
  final Color? color;
  final String title;
  final List<String> lines;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(icon, size: 64, color: color ?? theme.colorScheme.primary),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        ),
        const SizedBox(height: 8),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(line, textAlign: TextAlign.center),
          ),
        const SizedBox(height: 16),
        for (final action in actions) Padding(padding: const EdgeInsets.only(bottom: 8), child: action),
      ],
    );
  }
}
