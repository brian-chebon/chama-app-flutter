/// The mutation types the platform accepts offline (platform SPEC §14).
///
/// Anything that needs two officials, such as loans, payouts, waivers or allocations, is online-only and never queued.
abstract final class MutationTypes {
  /// A cash contribution recorded by the treasurer at a meeting.
  static const contributionCashRecorded = 'contribution.cash_recorded';

  /// A member marked present, late, absent or excused at a meeting.
  static const attendanceMarked = 'attendance.marked';

  /// A draft of meeting minutes saved by the secretary.
  static const minutesDraftSaved = 'minutes.draft_saved';

  /// Every type allowed in the outbox.
  static const all = {contributionCashRecorded, attendanceMarked, minutesDraftSaved};
}

/// Where a queued write is in its life.
enum MutationStatus {
  /// Waiting to be sent, possibly after a backoff delay.
  pending,

  /// In a batch that has been sent and not yet answered.
  sending,

  /// Applied by the server, now or on an earlier attempt.
  synced,

  /// Refused by the server; shown to the user with the reason.
  rejected,
}

/// One write recorded on the device, waiting to reach the server.
final class OutboxMutation {
  /// Creates a mutation. Use [SyncEngine.enqueue] rather than calling this directly.
  const OutboxMutation({
    required this.id,
    required this.idempotencyKey,
    required this.type,
    required this.payload,
    required this.recordedAt,
    this.status = MutationStatus.pending,
    this.attempts = 0,
    this.nextAttemptAt,
    this.lastError,
    this.rejectionCode,
  });

  /// A ULID, created on the device.
  final String id;

  /// Sent with every attempt, so the server can recognise a retry and answer `duplicate` instead of applying it twice.
  final String idempotencyKey;

  /// One of [MutationTypes.all].
  final String type;

  /// The write itself, as JSON-compatible values.
  final Map<String, Object?> payload;

  /// When the user made the change, in UTC. The server applies mutations in this order.
  final DateTime recordedAt;

  /// Where the mutation is in its life.
  final MutationStatus status;

  /// Failed attempts so far; drives the backoff.
  final int attempts;

  /// The earliest time to send it again after a failure, or null to send at the next sync.
  final DateTime? nextAttemptAt;

  /// The last failure or rejection message, for the queue screen.
  final String? lastError;

  /// The server's code when it rejected the mutation.
  final String? rejectionCode;

  /// Whether the mutation still needs to reach the server.
  bool get isOutstanding => status == MutationStatus.pending || status == MutationStatus.sending;

  /// A copy with the given fields changed.
  OutboxMutation copyWith({
    MutationStatus? status,
    int? attempts,
    DateTime? nextAttemptAt,
    bool clearNextAttemptAt = false,
    String? lastError,
    bool clearLastError = false,
    String? rejectionCode,
  }) {
    return OutboxMutation(
      id: id,
      idempotencyKey: idempotencyKey,
      type: type,
      payload: payload,
      recordedAt: recordedAt,
      status: status ?? this.status,
      attempts: attempts ?? this.attempts,
      nextAttemptAt: clearNextAttemptAt ? null : (nextAttemptAt ?? this.nextAttemptAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      rejectionCode: rejectionCode ?? this.rejectionCode,
    );
  }

  /// The JSON sent in a push batch.
  Map<String, Object?> toWire() => {
    'id': id,
    'idempotency_key': idempotencyKey,
    'type': type,
    'payload': payload,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
  };

  @override
  String toString() => 'OutboxMutation($id, $type, ${status.name}, attempts: $attempts)';
}

/// Thrown when code tries to queue a type the platform doesn't accept offline.
final class UnsupportedMutationType implements Exception {
  /// Creates the exception for [type].
  const UnsupportedMutationType(this.type);

  /// The type that was refused.
  final String type;

  @override
  String toString() => 'UnsupportedMutationType: "$type" cannot be queued offline. Allowed: ${MutationTypes.all}.';
}
