import 'dart:async';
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
  /// Throws [UnsupportedMutationType] for types the platform doesn't accept offline.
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
      payload: Map.unmodifiable(payload),
      recordedAt: (recordedAt ?? now).toUtc(),
    );

    await _store.insert(mutation);

    return mutation;
  }

  /// Pushes due writes, then pulls changes. Calls made while a sync is running share it.
  Future<SyncReport> sync() => _running ??= _run().whenComplete(() => _running = null);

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
    var cursor = await _store.readCursor();

    try {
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
    } on Object catch (error) {
      report.error = error;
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

/// What one [SyncEngine.sync] run did.
final class SyncReport {
  /// Creates a report.
  const SyncReport({
    this.applied = 0,
    this.duplicate = 0,
    this.rejected = 0,
    this.deferred = 0,
    this.pulled = 0,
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

  /// See [SyncReport.error].
  Object? error;

  /// The finished report.
  SyncReport build() => SyncReport(
    applied: applied,
    duplicate: duplicate,
    rejected: rejected,
    deferred: deferred,
    pulled: pulled,
    error: error,
  );
}
