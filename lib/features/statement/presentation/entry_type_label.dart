import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:material_ui/material_ui.dart';

/// What a statement line is, in the person's language, with an icon. The platform's own description stays English, so
/// the app names the line from its type instead.
extension EntryTypeLabel on EntryType {
  String label(AppLocalizations l10n) => switch (this) {
    EntryType.contribution => l10n.entryContribution,
    EntryType.fineCharged => l10n.entryFineCharged,
    EntryType.finePaid => l10n.entryFinePaid,
    EntryType.loanDisbursed => l10n.entryLoanDisbursed,
    EntryType.processingFee => l10n.entryProcessingFee,
    EntryType.loanRepayment => l10n.entryLoanRepayment,
    EntryType.mgrContribution => l10n.entryMgrContribution,
    EntryType.mgrPayout => l10n.entryMgrPayout,
    EntryType.unmatchedReceipt => l10n.entryUnmatchedReceipt,
    EntryType.receiptAllocated => l10n.entryReceiptAllocated,
    EntryType.mpesaCharges => l10n.entryMpesaCharges,
    EntryType.openingBalance => l10n.entryOpeningBalance,
    EntryType.expense => l10n.entryExpense,
    EntryType.reversal => l10n.entryReversal,
    EntryType.other => l10n.entryOther,
  };

  IconData get icon => switch (this) {
    EntryType.contribution || EntryType.openingBalance => Icons.savings_outlined,
    EntryType.fineCharged || EntryType.finePaid => Icons.gavel_outlined,
    EntryType.loanDisbursed || EntryType.processingFee || EntryType.loanRepayment => Icons.account_balance_outlined,
    EntryType.mgrContribution || EntryType.mgrPayout => Icons.autorenew,
    EntryType.unmatchedReceipt || EntryType.receiptAllocated || EntryType.mpesaCharges => Icons.phone_android,
    EntryType.expense => Icons.receipt_long_outlined,
    EntryType.reversal => Icons.undo,
    EntryType.other => Icons.more_horiz,
  };
}
