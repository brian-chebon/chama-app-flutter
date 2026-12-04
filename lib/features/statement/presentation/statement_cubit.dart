import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/statement/domain/statement.dart';
import 'package:chama_ledger/features/statement/domain/statement_pdf_document.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'statement_cubit.freezed.dart';

@freezed
sealed class StatementState with _$StatementState {
  const factory loading() = StatementLoading;

  /// [sharing] while the PDF is being made and shared. [shareFailed] when that last failed, so the screen can say so.
  const factory loaded(Statement statement, {@Default(false) bool sharing, @Default(false) bool shareFailed}) =
      StatementLoaded;

  const factory failed(Failure failure) = StatementFailed;
}

/// One member's statement (SPEC §3.4) for a date range, and sharing it as a PDF. With no range it shows the
/// platform's default: this year so far.
class StatementCubit extends Cubit<StatementState> {
  new(this._repository, {required this._sharer}) : super(const StatementState.loading());

  final StatementRepository _repository;
  final StatementSharer _sharer;

  Membership? _membership;
  DateTime? _from;
  DateTime? _to;

  /// Counts requests, so an answer that arrives after a newer request (the person picked other dates meanwhile) is
  /// dropped instead of replacing the newer one.
  var _request = 0;

  /// Loads [membership]'s statement from [from] to [to], both inclusive.
  Future<void> load(Membership membership, {DateTime? from, DateTime? to}) async {
    _membership = membership;
    _from = from;
    _to = to;
    final request = ++_request;
    emit(const StatementState.loading());

    final result = await _repository.memberStatement(
      groupId: membership.group.id,
      memberId: membership.id,
      from: from,
      to: to,
    );
    if (request != _request) {
      return;
    }

    emit(switch (result) {
      Ok(:final value) => StatementState.loaded(value),
      Err(:final failure) => StatementState.failed(failure),
    });
  }

  /// Shows the statement from [from] to [to] instead.
  Future<void> changeDates(DateTime from, DateTime to) async {
    if (_membership case final membership?) {
      await load(membership, from: from, to: to);
    }
  }

  /// Shares the statement on screen as [document], a PDF named [fileName]. Ignored while one is already being shared.
  Future<void> share(StatementPdfDocument document, {required String fileName}) async {
    if (state case StatementLoaded(sharing: false) && final loaded) {
      emit(loaded.copyWith(sharing: true, shareFailed: false));
      var failed = false;
      try {
        await _sharer.share(document, fileName: fileName);
      } on Object {
        // Out of storage, or a share sheet the system refused: the statement stays, and the person can try again.
        failed = true;
      }

      // Unless other dates were picked meanwhile.
      if (state case StatementLoaded(:final statement) when statement == loaded.statement) {
        emit(loaded.copyWith(shareFailed: failed));
      }
    }
  }

  /// Loads the same statement again, after a failure.
  Future<void> retry() async {
    if (_membership case final membership?) {
      await load(membership, from: _from, to: _to);
    }
  }
}
