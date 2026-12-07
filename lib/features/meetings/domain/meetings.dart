import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'meetings.freezed.dart';

enum MeetingStatus {
  scheduled,
  held,
  cancelled;

  static MeetingStatus fromJson(String value) => switch (value) {
    'held' => held,
    'cancelled' => cancelled,
    _ => scheduled,
  };
}

/// How a member attended (platform SPEC §9). An apology is never fined.
enum AttendanceStatus {
  present,
  late,
  absent,
  apology;

  static AttendanceStatus? fromJson(String? value) => switch (value) {
    'present' => present,
    'late' => late,
    'absent' => absent,
    'apology' => apology,
    _ => null,
  };
}

/// One member's mark, which officials see.
@freezed
abstract class AttendanceMark with _$AttendanceMark {
  const factory({
    required String memberId,
    required String memberNo,
    required String name,
    required AttendanceStatus status,
  }) = _AttendanceMark;
}

/// A member an official can mark.
@freezed
abstract class MeetingMember with _$MeetingMember {
  const factory({required String id, required String memberNo, required String name}) = _MeetingMember;
}

/// Minutes as the reader may see them: members only once published; officials at any stage.
@freezed
abstract class Minutes with _$Minutes {
  const factory({
    required String status,
    required String body,
    required List<String> resolutions,
    DateTime? publishedAt,
  }) = _Minutes;
}

/// Live mode (platform SPEC §9, §15): on the meeting day, while the meeting is open, how many members there are and
/// the money counted that day. Totals only: who paid what stays on the screens that check who may see it.
@freezed
abstract class LiveBoard with _$LiveBoard {
  const factory({required String day, required int members, required Money collected, required int payments}) =
      _LiveBoard;
}

/// A group meeting (app SPEC §3, item 7).
@freezed
abstract class Meeting with _$Meeting {
  const factory({
    required String id,
    required String title,
    required DateTime scheduledAt,
    required MeetingStatus status,
    required Map<AttendanceStatus, int> counts,
    required List<AttendanceMark> attendance,
    String? location,
    String? agenda,
    AttendanceStatus? myAttendance,
    Minutes? minutes,

    /// On the meeting day while it is open; null otherwise.
    LiveBoard? live,
  }) = _Meeting;
}

extension MeetingOpen on Meeting {
  /// Attendance can still change: officials mark until the meeting is closed.
  bool get isOpen => status == MeetingStatus.scheduled;

  /// Members marked so far, in any way.
  int get marked => counts.values.fold(0, (sum, n) => sum + n);
}

/// Meetings (platform `GET meetings`), and attendance marked by officials through the outbox, so it works with no
/// signal at the meeting (platform SPEC §14, `attendance.marked`).
abstract interface class MeetingsRepository {
  /// Every meeting of the group, newest first.
  Future<Result<List<Meeting>>> meetings(String groupId);

  Future<Result<Meeting>> meeting(String groupId, String meetingId);

  /// The active members, for an official's attendance list.
  Future<Result<List<MeetingMember>>> members(String groupId);

  /// Queues the mark; it reaches the platform with the next sync. Marking again replaces the mark there.
  Future<Result<void>> mark(
    String groupId, {
    required String meetingId,
    required String memberId,
    required AttendanceStatus status,
  });
}
