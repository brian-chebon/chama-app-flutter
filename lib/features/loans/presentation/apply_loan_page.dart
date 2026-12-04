import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:chama_ledger/features/loans/presentation/loan_labels.dart';
import 'package:chama_ledger/features/loans/presentation/loans_cubits.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Applying for a loan: product, amount, a check against the limit with the schedule, then guarantors.
class ApplyLoanPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    if (groups case GroupsLoaded(:final selected)) {
      return BlocProvider(
        key: ValueKey(selected.group.id),
        create: (context) {
          final cubit = ApplyLoanCubit(getIt<LoansRepository>(), selected.group.id);
          unawaited(cubit.load());
          return cubit;
        },
        child: _ApplyView(me: selected),
      );
    }
    return const Scaffold(body: LoadingView());
  }
}

class _ApplyView extends StatefulWidget {
  const new({required this.me});

  final Membership me;

  @override
  State<_ApplyView> createState() => _ApplyViewState();
}

class _ApplyViewState extends State<_ApplyView> {
  final _amount = TextEditingController();
  final _purpose = TextEditingController();
  final _pledges = <String, TextEditingController>{};
  String? _amountError;

  @override
  void dispose() {
    _amount.dispose();
    _purpose.dispose();
    for (final c in _pledges.values) {
      c.dispose();
    }
    super.dispose();
  }

  Money? _parse(String text) {
    try {
      final money = Money.parse(text.replaceAll(',', '').trim());
      return money.minor > 0 ? money : null;
    } on FormatException {
      return null;
    }
  }

  Money? _principal() {
    final money = _parse(_amount.text);
    setState(() => _amountError = money == null ? context.l10n.treasurerAmountInvalid : null);
    return money;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BlocConsumer<ApplyLoanCubit, ApplyLoanState>(
      listenWhen: (previous, current) =>
          current is ApplyLoanReady && (current.applied != null || current.error != null),
      listener: (context, state) {
        if (state case ApplyLoanReady(:final applied?)) {
          context.pushReplacement(Routes.loan(applied.id));
        } else if (state case ApplyLoanReady(:final error?)) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(error.localizedMessage(l10n))));
        }
      },
      builder: (context, state) => Scaffold(
        appBar: AppBar(title: Text(l10n.loansApply)),
        body: switch (state) {
          ApplyLoanLoading() => const LoadingView(),
          ApplyLoanFailed(:final failure) => ErrorView(failure: failure, onRetry: context.read<ApplyLoanCubit>().load),
          final ApplyLoanReady ready => _form(context, ready),
        },
      ),
    );
  }

  Widget _form(BuildContext context, ApplyLoanReady ready) {
    final l10n = context.l10n;
    final cubit = context.read<ApplyLoanCubit>();
    final product = ready.products.firstWhere((p) => p.id == ready.productId);
    final quote = ready.quote;
    final others = [
      for (final m in ready.members)
        if (m.id != widget.me.id) m,
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          initialValue: ready.productId,
          decoration: InputDecoration(labelText: l10n.loanProduct),
          items: [for (final p in ready.products) DropdownMenuItem(value: p.id, child: Text(p.name))],
          onChanged: (id) => id == null ? null : cubit.selectProduct(id),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.loansProductTerms(
            percent(product.rateBp),
            product.interestMethod.label(l10n),
            product.termMonths,
            product.guarantorsRequired,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.treasurerAmount, errorText: _amountError),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _purpose,
          maxLength: 200,
          decoration: InputDecoration(labelText: l10n.loanPurpose),
        ),
        OutlinedButton(
          onPressed: ready.busy
              ? null
              : () {
                  if (_principal() case final principal?) {
                    unawaited(cubit.check(principal));
                  }
                },
          child: Text(l10n.loanCheck),
        ),
        if (quote != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.loanQuoteLimit(quote.limit.format(), quote.freeSavings.format())),
                  Text(l10n.loanQuoteNet(quote.net.format(), quote.fee.format())),
                  Text(
                    l10n.loanQuoteRepay(
                      quote.schedule.rows.length,
                      (quote.schedule.installment ?? quote.schedule.rows.first.payment).format(),
                      quote.schedule.totalInterest.format(),
                    ),
                  ),
                  for (final problem in quote.problems)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                ],
              ),
            ),
          ),
        ],
        if (product.guarantorsRequired > 0) ...[
          const SizedBox(height: 16),
          Text(l10n.loanGuarantorsNeeded(product.guarantorsRequired), style: Theme.of(context).textTheme.titleSmall),
          for (final m in others)
            Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _pledges.containsKey(m.id),
                    title: Text('${m.memberNo} ${m.name}'),
                    onChanged: (on) => setState(() {
                      if (on ?? false) {
                        _pledges[m.id] = TextEditingController();
                      } else {
                        _pledges.remove(m.id)?.dispose();
                      }
                    }),
                  ),
                ),
                if (_pledges[m.id] case final controller?)
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: controller,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.loanPledge),
                    ),
                  ),
              ],
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: ready.busy || (quote != null && !quote.eligible)
              ? null
              : () {
                  final principal = _principal();
                  if (principal == null) {
                    return;
                  }
                  final pledges = <Pledge>[
                    for (final MapEntry(:key, :value) in _pledges.entries)
                      if (_parse(value.text) case final amount?) (memberId: key, amount: amount),
                  ];
                  unawaited(
                    cubit.apply(
                      principal: principal,
                      guarantors: pledges,
                      purpose: _purpose.text.trim().isEmpty ? null : _purpose.text.trim(),
                    ),
                  );
                },
          child: Text(l10n.loanSaveApplication),
        ),
      ],
    );
  }
}
