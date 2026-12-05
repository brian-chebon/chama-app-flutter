import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/features/meetings/domain/meetings.dart';

extension AttendanceLabel on AttendanceStatus {
  String label(AppLocalizations l10n) => switch (this) {
    AttendanceStatus.present => l10n.attendancePresent,
    AttendanceStatus.late => l10n.attendanceLate,
    AttendanceStatus.absent => l10n.attendanceAbsent,
    AttendanceStatus.apology => l10n.attendanceApology,
  };
}

extension MeetingStatusLabel on MeetingStatus {
  String label(AppLocalizations l10n) => switch (this) {
    MeetingStatus.scheduled => l10n.meetingScheduled,
    MeetingStatus.held => l10n.meetingHeld,
    MeetingStatus.cancelled => l10n.meetingCancelled,
  };
}
