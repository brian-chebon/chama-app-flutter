import 'dart:async';

import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'meeting_cubit.freezed.dart';

@freezed
sealed class MeetingState with _$MeetingState {
  const factory loading() = MeetingLoading;

  /// [members] is the roll an official marks (empty for others). [marks] holds every mark this screen knows: the
  /// platform's, then this person's own on top, and [queued] the ones still on their way, which may be offline.
  const factory ready({
    required Meeting meeting,
    required List<MeetingMember> members,
    required Map<String, AttendanceStatus> marks,
    @Default({}) Set<String> queued,
    Failure? error,
  }) = MeetingReady;

  const factory failed(Failure failure) = MeetingFailed;
}

/// One meeting: its details for everyone, and for an official the attendance list to mark (app SPEC §3, item 7).
///
/// Live (platform SPEC §15): a `MeetingUpdated` for this meeting on the group's channel (another official's mark, the
/// meeting closing, minutes published) fetches the meeting again, keeping this person's own marks still on their way.
/// So does a `ContributionRecorded` for the meeting day while the live board shows, which moves its total.
class MeetingCubit extends Cubit<MeetingState> {
  new(
    this._repository,
    this.groupId,
    this.meetingId, {
    required this.official,
    Stream<RealtimeEvent> live = const Stream.empty(),
  }) : super(const MeetingState.loading()) {
    _live = live
        .where(
          (event) => switch (event.name) {
            'MeetingUpdated' => event.string('meeting_id') == meetingId,
            'ContributionRecorded' => _liveDay != null && event.string('received_on') == _liveDay,
            _ => false,
          },
        )
        .listen((_) => unawaited(refresh()));
  }

  final MeetingsRepository _repository;
  final String groupId;
  final String meetingId;
  final bool official;
  late final StreamSubscription<RealtimeEvent> _live;

  String? get _liveDay => switch (state) {
    MeetingReady(:final meeting) => meeting.live?.day,
    _ => null,
  };

  @override
  Future<void> close() async {
    await _live.cancel();
    await super.close();
  }

  /// Fetches the meeting again without clearing the screen. A failure keeps what is shown: the next event or visit
  /// will try again.
  Future<void> refresh() async {
    if (state is! MeetingReady) {
      return;
    }
    final result = await _repository.meeting(groupId, meetingId);
    if (isClosed) {
      return;
    }
    if ((result, state) case (Ok(value: final meeting), final MeetingReady now)) {
      emit(
        now.copyWith(
          meeting: meeting,
          members: meeting.isOpen ? now.members : const [],
          marks: {
            for (final mark in meeting.attendance) mark.memberId: mark.status,
            for (final id in now.queued) id: ?now.marks[id],
          },
        ),
      );
    }
  }

  Future<void> load() async {
    emit(const MeetingState.loading());
    final meeting = await _repository.meeting(groupId, meetingId);
    final members = official ? await _repository.members(groupId) : const Ok<List<MeetingMember>>([]);
    if (isClosed) {
      return;
    }
    switch ((meeting, members)) {
      case (Ok(value: final m), Ok(value: final roll)):
        emit(
          MeetingState.ready(
            meeting: m,
            members: m.isOpen ? roll : const [],
            marks: {for (final mark in m.attendance) mark.memberId: mark.status},
          ),
        );
      case (Err(:final failure), _) || (_, Err(:final failure)):
        emit(MeetingState.failed(failure));
    }
  }

  /// Marks [memberId], on the screen at once; the platform gets it with the next sync, or as soon as there is signal.
  Future<void> mark(String memberId, AttendanceStatus status) async {
    if (state case final MeetingReady ready when official && ready.meeting.isOpen) {
      emit(ready.copyWith(marks: {...ready.marks, memberId: status}, queued: {...ready.queued, memberId}, error: null));
      final result = await _repository.mark(groupId, meetingId: meetingId, memberId: memberId, status: status);
      if (isClosed) {
        return;
      }
      if (result case Err(:final failure)) {
        if (state case final MeetingReady now) {
          emit(now.copyWith(marks: ready.marks, queued: ready.queued, error: failure));
        }
      }
    }
  }
}
