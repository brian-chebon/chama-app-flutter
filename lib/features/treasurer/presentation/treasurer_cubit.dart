import 'dart:async';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/treasurer/domain/treasurer.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'treasurer_cubit.freezed.dart';

@freezed
sealed class TreasurerState with _$TreasurerState {
  const factory loading() = TreasurerLoading;

  const factory ready({
    required CashBook book,
    required List<QueuedCash> queue,

    /// The schedule new payments go to; null when the group has none.
    String? scheduleId,
    @Default(false) bool syncing,

    /// The last manual sync, to say what it did.
    SyncOutcome? lastSync,
  }) = TreasurerReady;

  const factory failed(Failure failure) = TreasurerFailed;
}

/// The treasurer's cash screen for one group (app SPEC §3, item 8): pick a member, record, and watch the queue go out.
class TreasurerCubit extends Cubit<TreasurerState> {
  new(this._repository, this.groupId) : super(const TreasurerState.loading());

  final TreasurerRepository _repository;
  final String groupId;
  StreamSubscription<List<QueuedCash>>? _queue;

  Future<void> load() async {
    emit(const TreasurerState.loading());
    switch (await _repository.book(groupId)) {
      case Ok(:final value):
        emit(TreasurerState.ready(book: value, queue: const [], scheduleId: value.schedules.firstOrNull?.id));
        await _queue?.cancel();
        _queue = _repository.watchQueue(groupId).listen((queue) {
          if (state case final TreasurerReady ready) {
            emit(ready.copyWith(queue: queue));
          }
        });
      case Err(:final failure):
        emit(TreasurerState.failed(failure));
    }
  }

  void selectSchedule(String scheduleId) {
    if (state case final TreasurerReady ready) {
      emit(ready.copyWith(scheduleId: scheduleId));
    }
  }

  /// Queues [amount] from [memberId] against the selected schedule. False when nothing could be queued.
  Future<bool> record({required String memberId, required Money amount, required DateTime receivedOn}) async {
    if (state case TreasurerReady(:final scheduleId?) when amount.minor > 0) {
      final result = await _repository.record(
        groupId,
        memberId: memberId,
        scheduleId: scheduleId,
        amount: amount,
        receivedOn: receivedOn,
      );
      return result is Ok;
    }
    return false;
  }

  Future<void> syncNow() async {
    if (state case final TreasurerReady ready when !ready.syncing) {
      emit(ready.copyWith(syncing: true));
      final result = await _repository.syncNow(groupId);
      if (state case final TreasurerReady now) {
        switch (result) {
          case Ok(:final value):
            emit(now.copyWith(syncing: false, lastSync: value));
          case Err():
            emit(now.copyWith(syncing: false, lastSync: const SyncOutcome(sent: 0, rejected: 0, reachedServer: false)));
        }
      }
    }
  }

  Future<void> discard(String id) => _repository.discard(groupId, id);

  @override
  Future<void> close() async {
    await _queue?.cancel();
    await super.close();
  }
}
