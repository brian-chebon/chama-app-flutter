import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/widgets/labelled_value.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:chama_ledger/features/statement/presentation/entry_type_label.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The person's own money in the group: savings first, then what they owe.
class BalancesCard extends StatelessWidget {
  const new({required this.balances, super.key});

  final MemberBalances balances;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    String format(Money amount) => amount.format(locale: l10n.localeName);

    return _Section(
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.homeSavings, style: theme.textTheme.titleSmall),
              Text(format(balances.savings), style: theme.textTheme.headlineMedium),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LabelledValue(label: l10n.homeLoanBalance, value: format(balances.loans)),
        if (!balances.fines.isZero)
          LabelledValue(
            label: l10n.homeFines,
            value: format(balances.fines),
            valueStyle: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error),
          ),
        if (!balances.merryGoRound.isZero)
          LabelledValue(label: l10n.homeMerryGoRound, value: format(balances.merryGoRound)),
      ],
    );
  }
}

/// Where the person stands on each regular contribution, up to today: behind, ahead, or up to date. With [onPay], each
/// one has a "Pay" button for paying it by M-Pesa.
class ContributionsCard extends StatelessWidget {
  const new({required this.contributions, this.onPay, super.key});

  final List<ContributionStanding> contributions;
  final void Function(String scheduleId)? onPay;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    String format(Money amount) => amount.format(locale: l10n.localeName);

    return _Section(
      title: l10n.homeContributionsTitle,
      children: [
        for (final standing in contributions)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The words are read as one item; the Pay button stays a separate target.
                Expanded(
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(standing.scheduleName, style: theme.textTheme.titleSmall),
                        Text(
                          l10n.homeContributionPaid(format(standing.paid), format(standing.expected)),
                          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                        ),
                        const SizedBox(height: 4),
                        switch (standing) {
                          ContributionStanding(:final arrears) when arrears.isPositive => _Status(
                            icon: Icons.warning_amber_rounded,
                            text: l10n.homeContributionArrears(format(arrears)),
                            color: theme.colorScheme.error,
                          ),
                          ContributionStanding(:final advance) when advance.isPositive => _Status(
                            icon: Icons.trending_up,
                            text: l10n.homeContributionAdvance(format(advance)),
                            color: theme.colorScheme.primary,
                          ),
                          _ => _Status(
                            icon: Icons.check_circle_outline,
                            text: l10n.homeContributionUpToDate,
                            color: theme.colorScheme.primary,
                          ),
                        },
                        if ((standing.nextDueOn, standing.nextDueAmount) case (final on?, final amount?))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              l10n.homeNextDue(format(amount), MaterialLocalizations.of(context).formatMediumDate(on)),
                              style: theme.textTheme.bodySmall?.copyWith(color: muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (onPay case final pay?)
                  Semantics(
                    button: true,
                    label: l10n.payFor(standing.scheduleName),
                    excludeSemantics: true,
                    child: TextButton.icon(
                      icon: const Icon(Icons.phone_android, size: 18),
                      label: Text(l10n.homePay),
                      onPressed: () => pay(standing.scheduleId),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The approvals badge for officials (SPEC §3.2): requests another official made, waiting for a second. Loans are
/// decided in the app ([onOpenLoans]); the other kinds on the web for now.
class ApprovalsCard extends StatelessWidget {
  const new({required this.waiting, this.onOpenLoans, super.key});

  final ApprovalsWaiting waiting;
  final VoidCallback? onOpenLoans;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return _Section(
      title: l10n.homeApprovalsTitle(waiting.total),
      children: [
        Text(l10n.homeApprovalsHelp, style: Theme.of(context).textTheme.bodySmall),
        for (final MapEntry(key: kind, value: count) in waiting.byKind.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Badge(label: Text('$count'), child: Icon(_icon(kind))),
            title: Text(_label(kind, l10n)),
            subtitle: kind == ApprovalKind.loanApproval && onOpenLoans != null ? null : Text(l10n.homeApprovalsOnWeb),
            trailing: kind == ApprovalKind.loanApproval && onOpenLoans != null ? const Icon(Icons.chevron_right) : null,
            onTap: kind == ApprovalKind.loanApproval ? onOpenLoans : null,
          ),
      ],
    );
  }

  static IconData _icon(ApprovalKind kind) => switch (kind) {
    ApprovalKind.loanApproval => Icons.account_balance,
    ApprovalKind.receiptAllocation => Icons.call_split,
    ApprovalKind.issueResolution => Icons.rule,
    ApprovalKind.mgrPayout => Icons.autorenew,
    ApprovalKind.fineWaiver => Icons.money_off,
    ApprovalKind.other => Icons.pending_actions,
  };

  static String _label(ApprovalKind kind, AppLocalizations l10n) => switch (kind) {
    ApprovalKind.loanApproval => l10n.approvalLoan,
    ApprovalKind.receiptAllocation => l10n.approvalReceipt,
    ApprovalKind.issueResolution => l10n.approvalIssue,
    ApprovalKind.mgrPayout => l10n.approvalMgr,
    ApprovalKind.fineWaiver => l10n.approvalFine,
    ApprovalKind.other => l10n.approvalOther,
  };
}

/// The whole group's money, for officials (SPEC §3.2). Funds the group doesn't use, and receipts when none wait to be
/// matched, are left out.
class GroupTotalsCard extends StatelessWidget {
  const new({required this.totals, super.key});

  final GroupTotals totals;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    String format(Money amount) => amount.format(locale: l10n.localeName);

    return _Section(
      title: l10n.homeGroupTotalsTitle,
      children: [
        LabelledValue(
          label: l10n.homeActiveMembers,
          value: NumberFormat.decimalPattern(l10n.localeName).format(totals.activeMembers),
        ),
        LabelledValue(label: l10n.homeGroupSavings, value: format(totals.savings)),
        LabelledValue(label: l10n.homeCashAtHand, value: format(totals.cashAtHand)),
        LabelledValue(label: l10n.homeMpesa, value: format(totals.mpesa)),
        LabelledValue(label: l10n.homeLoansOutstanding, value: format(totals.loansOutstanding)),
        if (!totals.welfareFund.isZero) LabelledValue(label: l10n.homeWelfareFund, value: format(totals.welfareFund)),
        if (totals.unallocatedReceipts.isPositive)
          LabelledValue(
            label: l10n.homeUnallocatedReceipts,
            value: format(totals.unallocatedReceipts),
            valueStyle: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error),
          ),
      ],
    );
  }
}

/// The person's newest statement lines, newest first, and the way to the full statement.
class RecentActivityCard extends StatelessWidget {
  const new({required this.lines, required this.days, required this.onSeeStatement, super.key});

  final List<AccountLine> lines;

  /// How far back the lines go, for the empty message.
  final int days;

  final VoidCallback onSeeStatement;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final date = DateFormat.MMMd(l10n.localeName);

    return _Section(
      title: l10n.homeRecentTitle,
      children: [
        if (lines.isEmpty) Text(l10n.homeRecentEmpty(days), style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
        for (final (:account, :line) in lines)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(child: Icon(line.type.icon, color: muted)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      // Stretched, so the amount sits at the right edge like the other cards' amounts.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LabelledValue(
                          label: line.type.label(l10n),
                          value: line.amount.format(locale: l10n.localeName),
                          valueStyle: theme.textTheme.bodyLarge,
                          mergeSemantics: false,
                        ),
                        Text(
                          '${date.format(line.date)} · $account',
                          style: theme.textTheme.bodySmall?.copyWith(color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(onPressed: onSeeStatement, child: Text(l10n.homeSeeStatement)),
        ),
      ],
    );
  }
}

/// A status line with a decorative icon, such as "KES 500.00 in arrears".
class _Status extends StatelessWidget {
  const new({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ExcludeSemantics(child: Icon(icon, size: 20, color: color)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color)),
        ),
      ],
    );
  }
}

/// A card with an optional heading, which screen readers can jump between.
class _Section extends StatelessWidget {
  const new({required this.children, this.title});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title case final title?) ...[
              Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
              const SizedBox(height: 8),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}
