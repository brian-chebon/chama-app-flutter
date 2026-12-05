import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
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

/// The loans of the selected group (app SPEC §3, item 5): what waits on this person first, then their own loans, then
/// the products on offer.
class LoansPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groups = context.watch<GroupsCubit>().state;

    if (groups case GroupsLoaded(:final selected)) {
      return BlocProvider(
        key: ValueKey(selected.group.id),
        create: (context) {
          final cubit = LoansCubit(getIt<LoansRepository>(), selected.group.id);
          unawaited(cubit.load());
          return cubit;
        },
        child: _LoansView(me: selected),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.loansTitle)),
      body: const LoadingView(),
    );
  }
}

class _LoansView extends StatelessWidget {
  const new({required this.me});

  final Membership me;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.loansTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final cubit = context.read<LoansCubit>();
          await context.push(Routes.applyLoan);
          await cubit.load();
        },
        icon: const Icon(Icons.add),
        label: Text(l10n.loansApply),
      ),
      body: BlocBuilder<LoansCubit, LoansState>(
        builder: (context, state) => switch (state) {
          LoansLoading() => const LoadingView(),
          LoansFailed(:final failure) => ErrorView(failure: failure, onRetry: context.read<LoansCubit>().load),
          LoansReady(:final products, :final loans) => RefreshIndicator(
            onRefresh: context.read<LoansCubit>().load,
            child: _LoansList(me: me, products: products, loans: loans),
          ),
        },
      ),
    );
  }
}

class _LoansList extends StatelessWidget {
  const new({required this.me, required this.products, required this.loans});

  final Membership me;
  final List<LoanProduct> products;
  final List<Loan> loans;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final asked = [
      for (final l in loans)
        if (l.pendingPledgeOf(me.id) != null) l,
    ];
    final toDecide = me.role.isOfficial
        ? [
            for (final l in loans)
              if (l.status == LoanStatus.submitted && l.memberId != me.id) l,
          ]
        : const <Loan>[];
    final mine = [
      for (final l in loans)
        if (l.memberId == me.id) l,
    ];

    if (asked.isEmpty && toDecide.isEmpty && mine.isEmpty && products.isEmpty) {
      return ListView(
        children: [EmptyView(icon: Icons.account_balance_outlined, title: l10n.loansEmpty)],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        if (asked.isNotEmpty || toDecide.isNotEmpty) ...[
          _Header(l10n.loansWaitingForYou),
          for (final loan in asked)
            _LoanTile(loan: loan, subtitle: l10n.loansAskedToGuarantee(loan.pendingPledgeOf(me.id)!.amount.format())),
          for (final loan in toDecide) _LoanTile(loan: loan, subtitle: l10n.loansToDecide),
        ],
        _Header(l10n.loansMine),
        if (mine.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(l10n.loansNoneYet))
        else
          for (final loan in mine)
            _LoanTile(
              loan: loan,
              subtitle: switch (loan.outstanding) {
                final owed? when loan.status == LoanStatus.active => l10n.loansStillOwed(owed.format()),
                _ => loan.productName,
              },
            ),
        if (me.role.isOfficial) ...[
          _Header(l10n.loansAllInGroup),
          for (final loan in loans)
            if (loan.memberId != me.id) _LoanTile(loan: loan, subtitle: '${loan.memberNo} ${loan.memberName}'),
        ],
        _Header(l10n.loansProducts),
        for (final p in products)
          ListTile(
            title: Text(p.name),
            subtitle: Text(
              l10n.loansProductTerms(
                percent(p.rateBp),
                p.interestMethod.label(l10n),
                p.termMonths,
                p.guarantorsRequired,
              ),
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
  );
}

class _LoanTile extends StatelessWidget {
  const new({required this.loan, required this.subtitle});

  final Loan loan;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return ListTile(
      title: Text('${loan.productName} · ${loan.principal.format()}'),
      // The status sits under the details rather than beside them: "Waiting for a decision" left the title no room
      // on a 360 dp phone, and none at all with large text.
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subtitle),
          const SizedBox(height: 4),
          Chip(label: Text(loan.status.label(l10n)), visualDensity: VisualDensity.compact),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final cubit = context.read<LoansCubit>();
        await context.push(Routes.loan(loan.id));
        await cubit.load();
      },
    );
  }
}
