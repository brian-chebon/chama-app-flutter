import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/loans/loan_schedule.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';

/// A rate in basis points as people say it: 150 → "1.5%".
String percent(int bp) => '${(bp / 100).toStringAsFixed(bp % 100 == 0 ? 0 : 2).replaceFirst(RegExp(r'0$'), '')}%';

extension LoanStatusLabel on LoanStatus {
  String label(AppLocalizations l10n) => switch (this) {
    LoanStatus.draft => l10n.loanStatusDraft,
    LoanStatus.submitted => l10n.loanStatusSubmitted,
    LoanStatus.approved => l10n.loanStatusApproved,
    LoanStatus.rejected => l10n.loanStatusRejected,
    LoanStatus.cancelled => l10n.loanStatusCancelled,
    LoanStatus.active => l10n.loanStatusActive,
    LoanStatus.repaid => l10n.loanStatusRepaid,
    LoanStatus.defaulted => l10n.loanStatusDefaulted,
    LoanStatus.writtenOff => l10n.loanStatusWrittenOff,
  };
}

extension InterestMethodLabel on InterestMethod {
  String label(AppLocalizations l10n) => switch (this) {
    InterestMethod.flat => l10n.loanInterestFlat,
    InterestMethod.reducing => l10n.loanInterestReducing,
  };
}
