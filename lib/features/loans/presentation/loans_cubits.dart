import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/loans/domain/loans.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'loans_cubits.freezed.dart';

@freezed
sealed class LoansState with _$LoansState {
  const factory loading() = LoansLoading;

  const factory ready({required List<LoanProduct> products, required List<Loan> loans}) = LoansReady;

  const factory failed(Failure failure) = LoansFailed;
}

/// The loans screen for one group: the products on offer and the loans this person may see.
class LoansCubit extends Cubit<LoansState> {
  new(this._repository, this.groupId) : super(const LoansState.loading());

  final LoansRepository _repository;
  final String groupId;

  Future<void> load() async {
    emit(const LoansState.loading());
    final (products, loans) = (await _repository.products(groupId), await _repository.loans(groupId));
    switch ((products, loans)) {
      case (Ok(value: final p), Ok(value: final l)):
        emit(LoansState.ready(products: p, loans: l));
      case (Err(:final failure), _) || (_, Err(:final failure)):
        emit(LoansState.failed(failure));
    }
  }
}

@freezed
sealed class LoanState with _$LoanState {
  const factory loading() = LoanLoading;

  /// [error] is the last refused step, to show once; [busy] while a step is on its way.
  const factory ready({required Loan loan, @Default(false) bool busy, Failure? error}) = LoanReady;

  const factory failed(Failure failure) = LoanFailed;
}

/// One loan and the next steps this person may take on it.
class LoanCubit extends Cubit<LoanState> {
  new(this._repository, this.groupId, this.loanId) : super(const LoanState.loading());

  final LoansRepository _repository;
  final String groupId;
  final String loanId;

  Future<void> load() async {
    emit(const LoanState.loading());
    switch (await _repository.loan(groupId, loanId)) {
      case Ok(:final value):
        emit(LoanState.ready(loan: value));
      case Err(:final failure):
        emit(LoanState.failed(failure));
    }
  }

  Future<void> guarantee({required bool accept}) => _step(() => _repository.guarantee(groupId, loanId, accept: accept));

  Future<void> submit() => _step(() => _repository.submit(groupId, loanId));

  Future<void> cancel() => _step(() => _repository.cancel(groupId, loanId));

  Future<void> recommend(String reason) => _step(() => _repository.recommend(groupId, loanId, reason: reason));

  Future<void> decide({required bool approve, String? note}) =>
      _step(() => _repository.decide(groupId, loanId, approve: approve, note: note));

  Future<void> _step(Future<Result<Loan>> Function() step) async {
    if (state case final LoanReady ready when !ready.busy) {
      emit(ready.copyWith(busy: true, error: null));
      switch (await step()) {
        case Ok(:final value):
          // The list view lacks the schedule; reload when a step's answer is the short form.
          emit(LoanState.ready(loan: value));
        case Err(:final failure):
          emit(ready.copyWith(busy: false, error: failure));
      }
    }
  }
}

@freezed
sealed class ApplyLoanState with _$ApplyLoanState {
  const factory loading() = ApplyLoanLoading;

  const factory ready({
    required List<LoanProduct> products,
    required List<GroupMember> members,
    required String productId,
    LoanQuote? quote,
    @Default(false) bool busy,
    Failure? error,

    /// Set once the application is saved, to move to it.
    Loan? applied,
  }) = ApplyLoanReady;

  const factory failed(Failure failure) = ApplyLoanFailed;
}

/// Applying for a loan: pick a product and an amount, check it, name guarantors, save it as a draft.
class ApplyLoanCubit extends Cubit<ApplyLoanState> {
  new(this._repository, this.groupId) : super(const ApplyLoanState.loading());

  final LoansRepository _repository;
  final String groupId;

  Future<void> load() async {
    emit(const ApplyLoanState.loading());
    final (products, members) = (await _repository.products(groupId), await _repository.members(groupId));
    switch ((products, members)) {
      case (Ok(value: final p), Ok(value: final m)) when p.isNotEmpty:
        emit(ApplyLoanState.ready(products: p, members: m, productId: p.first.id));
      case (Ok(), Ok()):
        emit(const ApplyLoanState.failed(NotFoundFailure()));
      case (Err(:final failure), _) || (_, Err(:final failure)):
        emit(ApplyLoanState.failed(failure));
    }
  }

  void selectProduct(String productId) {
    if (state case final ApplyLoanReady ready) {
      emit(ready.copyWith(productId: productId, quote: null, error: null));
    }
  }

  Future<void> check(Money principal) async {
    if (state case final ApplyLoanReady ready when !ready.busy) {
      emit(ready.copyWith(busy: true, error: null));
      final result = await _repository.quote(groupId, productId: ready.productId, principal: principal);
      if (state case final ApplyLoanReady now) {
        emit(switch (result) {
          Ok(:final value) => now.copyWith(busy: false, quote: value),
          Err(:final failure) => now.copyWith(busy: false, error: failure),
        });
      }
    }
  }

  Future<void> apply({required Money principal, required List<Pledge> guarantors, String? purpose}) async {
    if (state case final ApplyLoanReady ready when !ready.busy) {
      emit(ready.copyWith(busy: true, error: null));
      final result = await _repository.apply(
        groupId,
        productId: ready.productId,
        principal: principal,
        guarantors: guarantors,
        purpose: purpose,
      );
      if (state case final ApplyLoanReady now) {
        emit(switch (result) {
          Ok(:final value) => now.copyWith(busy: false, applied: value),
          Err(:final failure) => now.copyWith(busy: false, error: failure),
        });
      }
    }
  }
}
