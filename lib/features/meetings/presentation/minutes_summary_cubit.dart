import 'dart:async';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/meetings/domain/minutes_summary.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'minutes_summary_cubit.freezed.dart';

/// [summary] is null until someone asks. [asking] while a request is on its way; [stalled] when the summary is still
/// being made after the cubit stopped checking, so the screen offers to check again.
@freezed
abstract class MinutesSummaryState with _$MinutesSummaryState {
  const factory({
    @Default(true) bool loading,
    MinutesSummary? summary,
    @Default(false) bool asking,
    @Default(false) bool stalled,
    Failure? error,
  }) = _MinutesSummaryState;
}

/// The AI summary of a meeting's draft notes, for an official (platform SPEC §20b, ADR 0014).
///
/// The summary is made in the background. While it is, the cubit asks the platform every [pollEvery], for up to
/// [giveUpAfter]; a live `MinutesSummaryReady` for this meeting on the person's own channel ends the wait at once.
class MinutesSummaryCubit extends Cubit<MinutesSummaryState> {
  new(
    this._summaries,
    this.groupId,
    this.meetingId, {
    this.pollEvery = const Duration(seconds: 4),
    this.giveUpAfter = const Duration(minutes: 3),
    Future<void> Function(Duration)? wait,
    DateTime Function()? now,
    Stream<RealtimeEvent> live = const Stream.empty(),
  }) : _wait = wait ?? Future<void>.delayed,
       _now = now ?? DateTime.now,
       super(const MinutesSummaryState()) {
    _live = live
        .where((event) => event.name == 'MinutesSummaryReady' && event.string('meeting_id') == meetingId)
        .listen((_) => _onReady());
  }

  final MinutesSummaries _summaries;
  final String groupId;
  final String meetingId;
  final Duration pollEvery;
  final Duration giveUpAfter;
  final Future<void> Function(Duration) _wait;
  final DateTime Function() _now;
  late final StreamSubscription<RealtimeEvent> _live;

  /// Completed by a live event, to end the poll's wait early.
  Completer<void>? _nudge;

  /// Bumped by each new poll, so an older one stops.
  int _watch = 0;

  @override
  Future<void> close() async {
    _watch++;
    await _live.cancel();
    await super.close();
  }

  Future<void> load() async {
    emit(state.copyWith(loading: true, error: null, stalled: false));
    final result = await _summaries.find(groupId, meetingId);
    if (isClosed) {
      return;
    }
    switch (result) {
      case Ok(value: final summary):
        emit(state.copyWith(loading: false, summary: summary));
        _pollIfQueued();
      case Err(:final failure):
        emit(state.copyWith(loading: false, error: failure));
    }
  }

  /// Asks for a summary of the notes as they are saved now.
  Future<void> ask() async {
    if (state.asking) {
      return;
    }
    emit(state.copyWith(asking: true, error: null, stalled: false));
    final result = await _summaries.request(groupId, meetingId);
    if (isClosed) {
      return;
    }
    switch (result) {
      case Ok(value: final summary):
        emit(state.copyWith(asking: false, summary: summary));
        _pollIfQueued();
      case Err(:final failure):
        emit(state.copyWith(asking: false, error: failure));
    }
  }

  void _onReady() {
    if (_nudge case final nudge? when !nudge.isCompleted) {
      nudge.complete();
    } else if (!state.loading) {
      // Not polling (it gave up, or the summary was asked for on another device): fetch it now.
      unawaited(load());
    }
  }

  void _pollIfQueued() {
    if (state.summary?.status == SummaryStatus.queued) {
      unawaited(_poll());
    }
  }

  Future<void> _poll() async {
    final watch = ++_watch;
    final started = _now();
    bool watching() => !isClosed && watch == _watch && state.summary?.status == SummaryStatus.queued;

    while (watching()) {
      if (_now().difference(started) >= giveUpAfter) {
        emit(state.copyWith(stalled: true));
        return;
      }
      final nudge = _nudge = Completer<void>();
      await Future.any([_wait(pollEvery), nudge.future]);
      _nudge = null;
      if (!watching()) {
        return;
      }
      // A failed check (no signal for a moment) just waits for the next one.
      if (await _summaries.find(groupId, meetingId) case Ok(value: final latest?) when watching()) {
        emit(state.copyWith(summary: latest));
      }
    }
  }
}
