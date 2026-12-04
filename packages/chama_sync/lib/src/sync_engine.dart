import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'backoff.dart';
import 'clock.dart';
import 'mutation.dart';
import 'ports.dart';
import 'push.dart';
import 'ulid.dart';

/// Queues offline writes and syncs them with the server (app SPEC §4, ADR 0003).
///
/// - [enqueue] stores a write locally as `pending`.
/// - [sync] pushes due writes in batches, records each result, then pulls the server's changes.
/// - Writes leave the queue only when synced, or when the user discards one the server rejected.
///
/// Sync is per group: use one engine per group, with a store and transport bound to it.
final class SyncEngine {
  /// Creates an engine over the given ports.
  SyncEngine({
    required OutboxStore store,
    required SyncTransport transport,
    required ReadModelSink sink,
    Clock clock = const SystemClock(),
    Random? random,
    Backoff? backoff,
    this.batchSize = 50,
    this.maxPullPages = 200,
  }) : _store = store,
       _transport = transport,
       _sink = sink,
       _clock = clock,
       _random = random ?? Random.secure(),
       _backoff = backoff ?? Backoff(random: random) {
    if (batchSize < 1) {
      throw ArgumentError.value(batchSize, 'batchSize', 'must be at least 1');
    }
  }

  final OutboxStore _store;
  final SyncTransport _transport;
  final ReadModelSink _sink;
  final Clock _clock;
  final Random _random;
  final Backoff _backoff;

  /// The most mutations sent in one request (SPEC §4 sets 50).
  final int batchSize;

  /// A safety stop for a pull that never says it is done.
  final int maxPullPages;

  Future<SyncReport>? _running;

  /// Records a write to send later, and returns it.
  ///
  /// The [payload] is copied through JSON and frozen all the way down, so every attempt sends exactly the change that
  /// was recorded, with the same JSON types as after a database round trip. The server compares a retry's payload with
  /// the first one and refuses a mismatch as `idempotency_conflict`.
  ///
  /// Throws [UnsupportedMutationType] for types the platform doesn't accept offline, and [ArgumentError] for a payload
  /// that isn't JSON (such as a `DateTime`), which could otherwise never be sent and would hold back the whole queue.
  Future<OutboxMutation> enqueue({
    required String type,
    required Map<String, Object?> payload,
    DateTime? recordedAt,
  }) async {
    if (!MutationTypes.all.contains(type)) {
      throw UnsupportedMutationType(type);
    }

    final now = _clock.now();
    final id = Ulid.generate(time: now, random: _random);
    final mutation = OutboxMutation(
      id: id,
      idempotencyKey: id,
      type: type,
      payload: _frozenJson(payload),
      recordedAt: (recordedAt ?? now).toUtc(),
    );

    await _store.insert(mutation);

    return mutation;
  }

  /// Sends a rejected write again as a new mutation, optionally with a corrected [payload], and returns it.
  ///
  /// The server answers a repeated idempotency key with its first result, so a rejection would just come back. The new
  /// mutation therefore always gets a new ULID and key. It keeps the original type and `recorded_at`, because that is
  /// still when the user made the change. The new one is stored before the rejected one is removed, so a crash in
  /// between leaves both on the queue screen rather than neither.
  Future<OutboxMutation> resend(String id, {Map<String, Object?>? payload}) async {
    final rejected = await _store.find(id);
    if (rejected == null || rejected.status != MutationStatus.rejected) {
      throw StateError('Only rejected mutations can be resent; $id is ${rejected?.status.name ?? 'missing'}.');
    }

    final again = await enqueue(
      type: rejected.type,
      payload: payload ?? rejected.payload,
      recordedAt: rejected.recordedAt,
    );
    await _store.delete(id);

    return again;
  }

  /// Pushes due writes, then pulls changes. Calls made while a sync is running share it.
  Future<SyncReport> sync() => _running ??= _run().whenComplete(() => _running = null);

  /// [sync], after clearing the backoff of every pending write.
  ///
  /// For a person pressing "sync now", or a connection that has just come back: the delays were for a server that
  /// couldn't be reached, and there is no reason to wait them out now. The order still holds, since nothing is skipped.
  Future<SyncReport> syncNow() async {
    for (final m in await _store.withStatus({MutationStatus.pending})) {
      if (m.nextAttemptAt != null) {
        await _store.update(m.copyWith(clearNextAttemptAt: true));
      }
    }
    return sync();
  }

  /// Removes a rejected write after the user has seen why. Pending and synced writes can't be discarded.
  Future<void> discard(String id) async {
    final mutation = await _store.find(id);
    if (mutation == null) {
      return;
    }
    if (mutation.status != MutationStatus.rejected) {
      throw StateError('Only rejected mutations can be discarded; ${mutation.id} is ${mutation.status.name}.');
    }

    await _store.delete(id);
  }

  /// The whole queue, updated as it changes.
  Stream<List<OutboxMutation>> watchQueue() => _store.watch();

  Future<SyncReport> _run() async {
    final report = SyncReportBuilder();

    // A previous run was cut off mid-request. Sending again is safe: the server dedupes by idempotency key.
    for (final interrupted in await _store.withStatus({MutationStatus.sending})) {
      await _store.update(interrupted.copyWith(status: MutationStatus.pending));
    }

    final pushed = await _push(report);
    if (pushed) {
      await _pull(report);
    }

    return report.build();
  }

  /// Returns false when a request failed, so the pull is skipped.
  Future<bool> _push(SyncReportBuilder report) async {
    final sentThisRun = <String>{};

    while (true) {
      final due = await _nextBatch(sentThisRun);
      if (due.isEmpty) {
        return true;
      }
      sentThisRun.addAll([for (final m in due) m.id]);

      final batch = [for (final m in due) m.copyWith(status: MutationStatus.sending)];
      for (final m in batch) {
        await _store.update(m);
      }

      final PushResponse response;
      try {
        response = await _transport.push(batch);
      } on Object catch (error) {
        report.error = error;
        report.deferred += batch.length;
        await _defer(batch, error is SyncTransportException ? error.message : error.toString());
        return false;
      }

      final results = {for (final r in response.results) r.id: r};
      for (final m in batch) {
        switch (results[m.id]) {
          case Applied():
            report.applied++;
            await _store.update(_synced(m));
          case Duplicate():
            report.duplicate++;
            await _store.update(_synced(m));
          case Rejected(:final code, :final message):
            report.rejected++;
            await _store.update(
              m.copyWith(
                status: MutationStatus.rejected,
                lastError: message,
                rejectionCode: code,
                clearNextAttemptAt: true,
              ),
            );
          case null:
            // The server answered the batch but not this item; try it again later.
            report.deferred++;
            await _defer([m], 'The server did not return a result for this change.');
        }
      }
    }
  }

  /// The next batch: pending mutations in `recorded_at` order, up to [batchSize], stopping at the first one that can't
  /// go yet.
  ///
  /// The platform resolves attendance and drafts last-writer-wins on its own clock (platform SPEC §14), so a newer write
  /// must never overtake an older one. An older mutation waiting out a backoff therefore holds back everything after it.
  /// A mutation already sent in this run also ends the batch, so one run never sends the same write twice.
  Future<List<OutboxMutation>> _nextBatch(Set<String> sentThisRun) async {
    final now = _clock.now();
    final pending = (await _store.withStatus({MutationStatus.pending})).toList()..sort(_oldestFirst);

    final batch = <OutboxMutation>[];
    for (final m in pending) {
      final waiting = m.nextAttemptAt?.isAfter(now) ?? false;
      if (waiting || sentThisRun.contains(m.id) || batch.length == batchSize) {
        break;
      }
      batch.add(m);
    }

    return batch;
  }

  static int _oldestFirst(OutboxMutation a, OutboxMutation b) {
    final byTime = a.recordedAt.compareTo(b.recordedAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  Future<void> _pull(SyncReportBuilder report) async {
    try {
      try {
        await _pullPages(await _store.readCursor(), report);
      } on SyncTransportException catch (error) {
        if (!error.isResetRequired) {
          rethrow;
        }
        // The server pruned past our cursor, so pull everything again (once; a second 410 is reported). Clear the read
        // models first and the cursor second: if the app dies in between, the old cursor is still saved, so the next
        // run gets the same 410 and starts over safely.
        await _sink.reset();
        await _store.writeCursor(null);
        report.resynced = true;
        await _pullPages(null, report);
      }
    } on Object catch (error) {
      report.error = error;
    }
  }

  /// Pulls pages from [from] until the server has no more, saving the cursor after each page is applied.
  Future<void> _pullPages(String? from, SyncReportBuilder report) async {
    var cursor = from;

    for (var page = 0; page < maxPullPages; page++) {
      final response = await _transport.pull(cursor);
      await _sink.apply(response);
      report.pulled += response.changes.length + response.tombstones.length;

      final advanced = response.nextCursor != cursor;
      cursor = response.nextCursor;
      await _store.writeCursor(cursor);

      if (!response.hasMore || !advanced) {
        return;
      }
    }
  }

  OutboxMutation _synced(OutboxMutation m) =>
      m.copyWith(status: MutationStatus.synced, clearNextAttemptAt: true, clearLastError: true);

  /// Puts [batch] back in the queue with one shared retry time, so it goes again together and in the same order.
  Future<void> _defer(List<OutboxMutation> batch, String reason) async {
    final attempts = batch.map((m) => m.attempts + 1).reduce(max);
    final retryAt = _clock.now().add(_backoff.delayFor(attempts));

    for (final m in batch) {
      await _store.update(
        m.copyWith(status: MutationStatus.pending, attempts: m.attempts + 1, nextAttemptAt: retryAt, lastError: reason),
      );
    }
  }
}

/// A deep, unmodifiable copy of [payload] as it reads back from JSON.
Map<String, Object?> _frozenJson(Map<String, Object?> payload) {
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonEncode(payload));
  } on JsonUnsupportedObjectError catch (error) {
    throw ArgumentError.value(
      payload,
      'payload',
      'must be JSON: ${error.unsupportedObject.runtimeType} is not. Send dates as "YYYY-MM-DD" strings and money as '
          'integer cents.',
    );
  }

  return _freeze(decoded)! as Map<String, Object?>;
}

Object? _freeze(Object? value) => switch (value) {
  final Map<String, Object?> map => Map<String, Object?>.unmodifiable({
    for (final MapEntry(:key, :value) in map.entries) key: _freeze(value),
  }),
  final List<Object?> list => List<Object?>.unmodifiable(list.map(_freeze)),
  _ => value,
};

/// What one [SyncEngine.sync] run did.
final class SyncReport {
  /// Creates a report.
  const SyncReport({
    this.applied = 0,
    this.duplicate = 0,
    this.rejected = 0,
    this.deferred = 0,
    this.pulled = 0,
    this.resynced = false,
    this.error,
  });

  /// Writes the server applied in this run.
  final int applied;

  /// Writes the server had already applied (a retry after a lost response).
  final int duplicate;

  /// Writes the server refused.
  final int rejected;

  /// Writes put back in the queue to retry later.
  final int deferred;

  /// Changes and tombstones applied from the server.
  final int pulled;

  /// Whether the server had pruned past the saved cursor, so the read models were cleared and pulled from the start.
  final bool resynced;

  /// The failure that stopped the run early, if any.
  final Object? error;

  /// Whether the run finished without a failed request.
  bool get ok => error == null;

  /// Whether the user needs to sign in again before syncing can work.
  bool get needsSignIn => error is SyncTransportException && (error! as SyncTransportException).isAuthError;
}

/// Collects counts during a run. Internal to the engine, but public so stores and tests can build reports.
final class SyncReportBuilder {
  /// See [SyncReport.applied].
  int applied = 0;

  /// See [SyncReport.duplicate].
  int duplicate = 0;

  /// See [SyncReport.rejected].
  int rejected = 0;

  /// See [SyncReport.deferred].
  int deferred = 0;

  /// See [SyncReport.pulled].
  int pulled = 0;

  /// See [SyncReport.resynced].
  bool resynced = false;

  /// See [SyncReport.error].
  Object? error;

  /// The finished report.
  SyncReport build() => SyncReport(
    applied: applied,
    duplicate: duplicate,
    rejected: rejected,
    deferred: deferred,
    pulled: pulled,
    resynced: resynced,
    error: error,
  );
}
