import 'dart:async';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/ask/domain/ask.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// [questions] newest first. [asking] while a question is on its way; [stalled] when an answer is still being made
/// after the cubit stopped checking, so the screen offers to check again. [loadError] is a list that couldn't be
/// fetched; [error] a question the platform didn't take (AI off, the month's allowance used, nothing to answer from).
final class AskState {
  const new({
    this.loading = true,
    this.questions = const [],
    this.asking = false,
    this.stalled = false,
    this.loadError,
    this.error,
  });

  final bool loading;
  final List<RecordsQuestion> questions;
  final bool asking;
  final bool stalled;
  final Failure? loadError;
  final Failure? error;

  /// One question at a time: the platform answers in order, and the group pays for each.
  bool get waiting => questions.any((q) => q.status == AskStatus.queued);

  AskState copyWith({
    bool? loading,
    List<RecordsQuestion>? questions,
    bool? asking,
    bool? stalled,
    Failure? Function()? loadError,
    Failure? Function()? error,
  }) => AskState(
    loading: loading ?? this.loading,
    questions: questions ?? this.questions,
    asking: asking ?? this.asking,
    stalled: stalled ?? this.stalled,
    loadError: loadError == null ? this.loadError : loadError(),
    error: error == null ? this.error : error(),
  );
}

/// The person's questions to the group's records (platform SPEC §20a, ADR 0015).
///
/// An answer is made in the background. While one is, the cubit asks the platform every [pollEvery], for up to
/// [giveUpAfter]; a live `AiAnswerReady` on the person's own channel ends the wait at once.
class AskCubit extends Cubit<AskState> {
  new(
    this._ask,
    this.groupId, {
    this.pollEvery = const Duration(seconds: 3),
    this.giveUpAfter = const Duration(minutes: 3),
    Future<void> Function(Duration)? wait,
    DateTime Function()? now,
    Stream<RealtimeEvent> live = const Stream.empty(),
  }) : _wait = wait ?? Future<void>.delayed,
       _now = now ?? DateTime.now,
       super(const AskState()) {
    _live = live.where((event) => event.name == 'AiAnswerReady').listen((_) => _onReady());
  }

  final AskRepository _ask;
  final String groupId;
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
    emit(state.copyWith(loading: true, loadError: () => null, stalled: false));
    final result = await _ask.mine(groupId);
    if (isClosed) {
      return;
    }
    switch (result) {
      case Ok(value: final questions):
        emit(state.copyWith(loading: false, questions: questions));
        _pollIfWaiting();
      case Err(:final failure):
        emit(state.copyWith(loading: false, loadError: () => failure));
    }
  }

  /// Sends [question]; true when it was taken, so the screen can clear the field.
  Future<bool> ask(String question) async {
    final text = question.trim();
    if (state.asking || state.waiting || text.length < 3) {
      return false;
    }
    emit(state.copyWith(asking: true, error: () => null, stalled: false));
    final result = await _ask.ask(groupId, text);
    if (isClosed) {
      return false;
    }
    switch (result) {
      case Ok(value: final asked):
        emit(state.copyWith(asking: false, questions: [asked, ...state.questions]));
        _pollIfWaiting();
        return true;
      case Err(:final failure):
        emit(state.copyWith(asking: false, error: () => failure));
        return false;
    }
  }

  /// After the cubit stopped checking: look again, and keep looking.
  void checkAgain() {
    emit(state.copyWith(stalled: false));
    _pollIfWaiting(now: true);
  }

  void _onReady() {
    if (_nudge case final nudge? when !nudge.isCompleted) {
      nudge.complete();
    } else if (!state.loading) {
      // Not polling (it gave up, or the question was asked on another device): fetch them now.
      unawaited(load());
    }
  }

  void _pollIfWaiting({bool now = false}) {
    if (state.waiting) {
      unawaited(_poll(now: now));
    }
  }

  Future<void> _poll({bool now = false}) async {
    final watch = ++_watch;
    final started = _now();
    bool watching() => !isClosed && watch == _watch && state.waiting;
    var skipWait = now;

    while (watching()) {
      if (_now().difference(started) >= giveUpAfter) {
        emit(state.copyWith(stalled: true));
        return;
      }
      if (!skipWait) {
        final nudge = _nudge = Completer<void>();
        await Future.any([_wait(pollEvery), nudge.future]);
        _nudge = null;
      }
      skipWait = false;
      if (!watching()) {
        return;
      }
      for (final waiting in state.questions.where((q) => q.status == AskStatus.queued).toList()) {
        // A failed check (no signal for a moment) just waits for the next one.
        if (await _ask.find(groupId, waiting.id) case Ok(value: final latest) when watching()) {
          emit(
            state.copyWith(
              questions: [
                for (final q in state.questions)
                  if (q.id == latest.id) latest else q,
              ],
            ),
          );
        }
      }
    }
  }
}
