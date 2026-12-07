import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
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

/// One loan: its terms, guarantors, the decision, the schedule and the repayments, with the next steps this person
/// may take. Paying out and recording repayments are the treasurer's, on the web.
class LoanPage extends StatelessWidget {
  const new({required this.loanId, super.key});

  final String loanId;

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    if (groups case GroupsLoaded(:final selected)) {
      return BlocProvider(
        key: ValueKey('${selected.group.id}/$loanId'),
        create: (context) {
          final cubit = LoanCubit(getIt<LoansRepository>(), selected.group.id, loanId);
          unawaited(cubit.load());
          return cubit;
        },
        child: _LoanView(me: selected),
      );
    }
    return const Scaffold(body: LoadingView());
  }
}

class _LoanView extends StatelessWidget {
  const new({required this.me});

  final Membership me;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BlocConsumer<LoanCubit, LoanState>(
      listenWhen: (previous, current) => current is LoanReady && current.error != null,
      listener: (context, state) {
        if (state case LoanReady(:final error?)) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(error.localizedMessage(l10n))));
        }
      },
      builder: (context, state) => Scaffold(
        appBar: AppBar(title: Text(l10n.loanTitle)),
        body: switch (state) {
          LoanLoading() => const LoadingView(),
          LoanFailed(:final failure) => ErrorView(failure: failure, onRetry: context.read<LoanCubit>().load),
          LoanReady(:final loan, :final busy) => _LoanBody(loan: loan, me: me, busy: busy),
        },
      ),
    );
  }
}

class _LoanBody extends StatelessWidget {
  const new({required this.loan, required this.me, required this.busy});

  final Loan loan;
  final Membership me;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cubit = context.read<LoanCubit>();
    final mine = loan.memberId == me.id;
    final pledge = loan.pendingPledgeOf(me.id);
    final official = me.role.isOfficial && !mine;
    final pending = loan.approval?.status == 'pending';
    final localizations = MaterialLocalizations.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('${loan.memberNo} ${loan.memberName}', style: theme.textTheme.titleMedium),
        Text('${loan.productName}${loan.purpose == null ? '' : ' · ${loan.purpose}'}'),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Chip(label: Text(loan.status.label(l10n))),
        ),
        const SizedBox(height: 8),
        _Terms(
          rows: [
            (l10n.loanPrincipal, loan.principal.format()),
            (l10n.loanFee, loan.fee.format()),
            (l10n.loanNet, loan.net.format()),
            (l10n.loanInterest, '${percent(loan.rateBp)} ${loan.interestMethod.label(l10n)}'),
            (l10n.loanTerm, l10n.loanMonths(loan.termMonths)),
            (l10n.loanLatePenalty, l10n.loanPenaltyAfter(percent(loan.penaltyBp), loan.graceDays)),
            if (loan.outstanding case final owed?) (l10n.loanStillOwed, owed.format()),
          ],
        ),
        if (loan.guarantors.isNotEmpty) ...[
          _Section(l10n.loanGuarantors),
          for (final g in loan.guarantors)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${g.memberNo} ${g.name}'),
              subtitle: Text(switch (g.status) {
                GuaranteeStatus.pending => l10n.loanGuarantorPending,
                GuaranteeStatus.accepted => l10n.loanGuarantorAccepted,
                GuaranteeStatus.declined => l10n.loanGuarantorDeclined,
              }),
              trailing: Text(g.amount.format()),
            ),
        ],
        if (loan.approval case final approval?) ...[
          _Section(l10n.loanDecision),
          Text(l10n.loanRecommendedBy(approval.makerName, approval.reason)),
          if (approval.checkerName case final checker?)
            Text(
              approval.status == 'approved' ? l10n.loanApprovedBy(checker) : l10n.loanRejectedBy(checker),
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
        ],
        if (loan.installments.isNotEmpty) ...[
          _Section(l10n.loanSchedule),
          for (final i in loan.installments)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(child: Text('${i.number}')),
              title: Text('${localizations.formatMediumDate(i.dueOn)} · ${(i.principal + i.interest).format()}'),
              subtitle: Text(l10n.loanInstallmentSplit(i.principal.format(), i.interest.format())),
              trailing: i.paidOn != null
                  ? Icon(Icons.check_circle, color: theme.colorScheme.primary, semanticLabel: l10n.loanPaid)
                  : Text(i.owed.format()),
            ),
        ],
        if (loan.repayments.isNotEmpty) ...[
          _Section(l10n.loanRepayments),
          for (final r in loan.repayments)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(r.amount.format()),
              subtitle: Text(localizations.formatMediumDate(r.receivedOn)),
            ),
        ],
        const SizedBox(height: 24),
        if (busy) const LinearProgressIndicator(),
        if (pledge != null) ...[
          Text(l10n.loanAskedToGuarantee(pledge.amount.format())),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: busy ? null : () => unawaited(cubit.guarantee(accept: true)),
                  child: Text(l10n.loanAccept),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : () => unawaited(cubit.guarantee(accept: false)),
                  child: Text(l10n.loanDecline),
                ),
              ),
            ],
          ),
        ],
        if (mine && loan.status.isRepayable && (loan.outstanding?.isPositive ?? false))
          FilledButton.icon(
            icon: const Icon(Icons.phone_android),
            label: Text(l10n.payByMpesa),
            onPressed: busy ? null : () => unawaited(_pay(context, cubit)),
          ),
        if (mine && loan.status == LoanStatus.draft)
          FilledButton(onPressed: busy ? null : () => unawaited(cubit.submit()), child: Text(l10n.loanSubmit)),
        if (official && loan.status == LoanStatus.submitted && loan.approval == null)
          FilledButton(
            onPressed: busy ? null : () => unawaited(_recommend(context, cubit)),
            child: Text(l10n.loanRecommend),
          ),
        if (official && loan.status == LoanStatus.submitted && pending && loan.approval!.makerId != me.id)
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: busy ? null : () => unawaited(cubit.decide(approve: true)),
                  child: Text(l10n.loanApprove),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : () => unawaited(cubit.decide(approve: false)),
                  child: Text(l10n.loanReject),
                ),
              ),
            ],
          ),
        if ((mine || me.role.isOfficial) && loan.status.isCancellable)
          TextButton(onPressed: busy ? null : () => unawaited(cubit.cancel()), child: Text(l10n.loanWithdraw)),
      ],
    );
  }

  /// Opens the M-Pesa repayment, up to what is still owed, and reloads the loan when the person comes back.
  Future<void> _pay(BuildContext context, LoanCubit cubit) async {
    await context.push(
      Routes.payLoan(loan.id, owed: loan.outstanding!, title: context.l10n.payLoanTitle(loan.productName)),
    );
    await cubit.load();
  }

  Future<void> _recommend(BuildContext context, LoanCubit cubit) async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.loanRecommend),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: l10n.loanRecommendWhy),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(l10n.loanRecommend),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason != null && reason.isNotEmpty) {
      await cubit.recommend(reason);
    }
  }
}

class _Section extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 4),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
  );
}

class _Terms extends StatelessWidget {
  const new({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(label),
                  Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
