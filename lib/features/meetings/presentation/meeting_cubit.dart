import 'package:chama_ledger/core/errors/failure.dart';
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
class MeetingCubit extends Cubit<MeetingState> {
  new(this._repository, this.groupId, this.meetingId, {required this.official}) : super(const MeetingState.loading());

  final MeetingsRepository _repository;
  final String groupId;
  final String meetingId;
  final bool official;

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
