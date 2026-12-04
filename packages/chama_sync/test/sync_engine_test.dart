import 'dart:async';
import 'dart:math';

import 'package:chama_sync/chama_sync.dart';
import 'package:test/test.dart';

import 'support/fakes.dart';

void main() {
  late FakeClock clock;
  late InMemoryOutboxStore store;
  late FakeTransport transport;
  late RecordingSink sink;
  late SyncEngine engine;

  setUp(() {
    clock = FakeClock(DateTime.utc(2026, 12, 1, 9));
    store = InMemoryOutboxStore();
    transport = FakeTransport();
    sink = RecordingSink();
    engine = SyncEngine(store: store, transport: transport, sink: sink, clock: clock, random: Random(42));
  });

  Future<OutboxMutation> cash(int amountMinor) {
    clock.advance(const Duration(seconds: 1));
    return engine.enqueue(
      type: MutationTypes.contributionCashRecorded,
      payload: {'member_id': 'M1', 'amount_minor': amountMinor},
    );
  }

  Future<MutationStatus> statusOf(OutboxMutation m) async => (await store.find(m.id))!.status;

  group('enqueue', () {
    test('stores a pending mutation with a ULID used as its idempotency key', () async {
      final m = await cash(50000);

      expect(Ulid.isValid(m.id), isTrue);
      expect(m.idempotencyKey, m.id);
      expect(m.status, MutationStatus.pending);
      expect(m.recordedAt, clock.now());
      expect(await store.find(m.id), isNotNull);
    });

    test('refuses types the platform does not accept offline', () {
      expect(() => engine.enqueue(type: 'loan.approved', payload: const {}), throwsA(isA<UnsupportedMutationType>()));
    });

    test('keeps the payload from being changed after it is queued', () async {
      final m = await cash(100);

      expect(() => m.payload['amount_minor'] = 1, throwsUnsupportedError);
    });

    test('freezes nested values too, so a retry sends the same change (else: idempotency_conflict)', () async {
      final present = ['M1', 'M2'];
      final m = await engine.enqueue(
        type: MutationTypes.attendanceMarked,
        payload: {
          'present': present,
          'note': {'late': 'M3'},
        },
      );

      present.add('M9');

      final stored = (await store.find(m.id))!.payload;
      expect(stored['present'], ['M1', 'M2']);
      expect(() => (stored['present']! as List<Object?>).add('M9'), throwsUnsupportedError);
      expect(() => (stored['note']! as Map<String, Object?>)['late'] = 'M4', throwsUnsupportedError);
    });

    test('refuses a payload that is not JSON, instead of failing every push behind it', () async {
      await expectLater(
        engine.enqueue(type: MutationTypes.contributionCashRecorded, payload: {'received_on': DateTime(2026, 4, 10)}),
        throwsArgumentError,
      );
      expect(await store.withStatus(MutationStatus.values.toSet()), isEmpty);
    });
  });

  group('push', () {
    test('sends due mutations oldest first and marks them synced', () async {
      final first = await cash(100);
      final second = await cash(200);

      final report = await engine.sync();

      expect(report.applied, 2);
      expect(report.ok, isTrue);
      expect(transport.pushes.single.map((m) => m.id), [first.id, second.id]);
      expect(await statusOf(first), MutationStatus.synced);
      expect(await statusOf(second), MutationStatus.synced);
    });

    test('sends at most 50 per request', () async {
      for (var i = 0; i < 120; i++) {
        await cash(i + 1);
      }

      final report = await engine.sync();

      expect(transport.pushes.map((b) => b.length), [50, 50, 20]);
      expect(report.applied, 120);
    });

    test('treats a duplicate as synced, so a retry after a lost response is harmless', () async {
      final m = await cash(100);
      transport.onPush = (batch) => PushResponse([Duplicate(batch.single.id)]);

      final report = await engine.sync();

      expect(report.duplicate, 1);
      expect(await statusOf(m), MutationStatus.synced);
    });

    test('keeps rejected mutations with the reason, and never resends them', () async {
      final m = await cash(100);
      transport.onPush = (batch) =>
          PushResponse([Rejected(batch.single.id, code: 'member_inactive', message: 'Member 0042 is not active.')]);

      final report = await engine.sync();
      final stored = (await store.find(m.id))!;

      expect(report.rejected, 1);
      expect(stored.status, MutationStatus.rejected);
      expect(stored.rejectionCode, 'member_inactive');
      expect(stored.lastError, 'Member 0042 is not active.');

      await engine.sync();
      expect(transport.pushes, hasLength(1));
    });

    test('retries an item the server left out of its answer, after a backoff', () async {
      final answered = await cash(100);
      final skipped = await cash(200);
      transport.onPush = (batch) => PushResponse([Applied(answered.id)]);

      final report = await engine.sync();
      final stored = (await store.find(skipped.id))!;

      expect(report.deferred, 1);
      expect(stored.status, MutationStatus.pending);
      expect(stored.attempts, 1);
      expect(stored.nextAttemptAt!.isBefore(clock.now()), isFalse);
    });
  });

  group('failures', () {
    test('puts the batch back with a backoff when the network fails, and skips the pull', () async {
      final m = await cash(100);
      transport.pushError = const SyncTransportException('No connection');

      final report = await engine.sync();
      final stored = (await store.find(m.id))!;

      expect(report.ok, isFalse);
      expect(report.deferred, 1);
      expect(stored.status, MutationStatus.pending);
      expect(stored.attempts, 1);
      expect(stored.lastError, 'No connection');
      expect(stored.nextAttemptAt!.difference(clock.now()), lessThanOrEqualTo(const Duration(seconds: 5)));
      expect(transport.pulls, isEmpty);
    });

    test('waits for the backoff before trying again, then succeeds', () async {
      final m = await cash(100);
      transport.pushError = const SyncTransportException('No connection');
      await engine.sync();
      transport.pushError = null;

      // Still inside the backoff window: nothing is due unless the delay happened to be zero.
      final waiting = (await store.find(m.id))!.nextAttemptAt!;
      if (waiting.isAfter(clock.now())) {
        await engine.sync();
        expect(transport.pushes, hasLength(1));
      }

      clock.advance(const Duration(minutes: 31));
      final report = await engine.sync();

      expect(report.applied, 1);
      expect(await statusOf(m), MutationStatus.synced);
    });

    test('syncNow skips the backoff, for "sync now" or a connection that came back', () async {
      final m = await cash(100);
      transport.pushError = const SyncTransportException('No connection');
      await engine.sync();
      await engine.sync();
      transport.pushError = null;

      final report = await engine.syncNow();

      expect(report.applied, 1);
      expect(await statusOf(m), MutationStatus.synced);
      expect((await store.find(m.id))!.nextAttemptAt, isNull);
    });

    test('never waits longer than 30 minutes, however many attempts failed', () async {
      final m = await cash(100);
      transport.pushError = const SyncTransportException('Server error', statusCode: 503);

      for (var i = 0; i < 20; i++) {
        clock.advance(const Duration(hours: 1));
        await engine.sync();
      }
      final stored = (await store.find(m.id))!;

      expect(stored.attempts, 20);
      expect(stored.nextAttemptAt!.difference(clock.now()), lessThanOrEqualTo(const Duration(minutes: 30)));
    });

    test('keeps a batch the server calls malformed (422) queued, since that is an app bug', () async {
      final m = await cash(100);
      transport.pushError = const SyncTransportException('Invalid', statusCode: 422, code: 'validation_failed');

      final report = await engine.sync();

      expect(await statusOf(m), MutationStatus.pending);
      expect(report.rejected, 0);
      expect(report.error, isA<SyncTransportException>().having((e) => e.code, 'code', 'validation_failed'));
    });

    test('reports when the user must sign in again', () async {
      await cash(100);
      transport.pushError = const SyncTransportException('Unauthenticated', statusCode: 401);

      expect((await engine.sync()).needsSignIn, isTrue);
    });

    test('resends mutations a killed app left in "sending"', () async {
      final m = await cash(100);
      await store.update(m.copyWith(status: MutationStatus.sending));

      final report = await engine.sync();

      expect(report.applied, 1);
      expect(transport.pushes.single.single.idempotencyKey, m.idempotencyKey);
    });

    test('defers the batch when the response cannot be read', () async {
      final m = await cash(100);
      transport.onPush = (_) => throw const FormatException('Bad JSON');

      final report = await engine.sync();

      expect(report.ok, isFalse);
      expect(await statusOf(m), MutationStatus.pending);
    });
  });

  // The platform resolves attendance and drafts last-writer-wins on its own clock (platform SPEC §14), so the order
  // writes reach it in is the order it keeps them in.
  group('order', () {
    SyncEngine engineWith(Random jitter) => SyncEngine(
      store: store,
      transport: transport,
      sink: sink,
      clock: clock,
      random: Random(42),
      backoff: Backoff(random: jitter),
    );

    Future<OutboxMutation> draft(SyncEngine on, int version) {
      clock.advance(const Duration(seconds: 1));
      return on.enqueue(type: MutationTypes.minutesDraftSaved, payload: {'meeting_id': 'MT1', 'version': version});
    }

    List<String> sentAfter(int request) => [
      for (final batch in transport.pushes.skip(request)) ...[for (final m in batch) m.id],
    ];

    test('a failed batch goes again together, in recorded_at order', () async {
      final engine = engineWith(_SpreadRandom());
      final v1 = await draft(engine, 1);
      final v2 = await draft(engine, 2);
      transport.pushError = const SyncTransportException('No connection');
      await engine.sync();
      transport.pushError = null;

      final retryAt = (await store.find(v1.id))!.nextAttemptAt!;
      expect((await store.find(v2.id))!.nextAttemptAt, retryAt);

      clock.current = retryAt;
      await engine.sync();

      expect(sentAfter(1), [v1.id, v2.id]);
    });

    test('an older write waiting out a backoff holds back newer ones', () async {
      final engine = engineWith(_MaxRandom());
      final v1 = await draft(engine, 1);
      transport.onPush = (batch) => const PushResponse([]); // no answer for v1, so it is deferred
      await engine.sync();
      transport.onPush = (batch) => PushResponse([for (final m in batch) Applied(m.id)]);
      final v2 = await draft(engine, 2);

      await engine.sync(); // v1 is still inside its backoff (5 s), so v2 must not overtake it
      expect(sentAfter(1), isEmpty);

      clock.current = (await store.find(v1.id))!.nextAttemptAt!;
      await engine.sync();

      expect(sentAfter(1), [v1.id, v2.id]);
      expect(await statusOf(v2), MutationStatus.synced);
    });

    test('never sends the same write twice in one run, even with zero jitter', () async {
      final engine = engineWith(_ZeroRandom());
      await draft(engine, 1);
      transport.onPush = (batch) => const PushResponse([]); // the server never answers it

      final report = await engine.sync();

      expect(transport.pushes, hasLength(1));
      expect(report.deferred, 1);
    });
  });

  group('pull', () {
    test('applies every page and saves the cursor after each one', () async {
      transport.pullPages = [
        const PullResponse(
          changes: [
            ReadModelChange(model: 'contribution', id: 'C1', data: {'amount_minor': 100}),
          ],
          nextCursor: 'p1',
          hasMore: true,
        ),
        PullResponse(
          tombstones: [Tombstone(model: 'contribution', id: 'C0', deletedAt: DateTime.utc(2026, 11, 30))],
          nextCursor: 'p2',
        ),
      ];

      final report = await engine.sync();

      expect(sink.pages, hasLength(2));
      expect(transport.pulls, [null, 'p1']);
      expect(await store.readCursor(), 'p2');
      expect(report.pulled, 2);

      await engine.sync();
      expect(transport.pulls.last, 'p2');
    });

    test('stops if the server repeats the same cursor', () async {
      transport.pullPages = [const PullResponse(nextCursor: 'same', hasMore: true)];

      await engine.sync();
      await engine.sync();

      expect(transport.pulls, [null, 'same', 'same']);
    });

    test('reports a failed pull without losing pushed results', () async {
      final m = await cash(100);
      transport.pullError = const SyncTransportException('Timeout');

      final report = await engine.sync();

      expect(report.applied, 1);
      expect(report.ok, isFalse);
      expect(await statusOf(m), MutationStatus.synced);
    });

    group('when the server has pruned past the cursor (410)', () {
      const gone = SyncTransportException('Pull again from the start.', statusCode: 410, code: 'sync_reset_required');

      setUp(() => store.writeCursor('old'));

      test('clears the read models and the cursor, then pulls from the start', () async {
        transport.pullFailures.add(gone);

        final report = await engine.sync();

        expect(sink.resets, 1);
        expect(transport.pulls, ['old', null]);
        expect(await store.readCursor(), 'c1');
        expect(report.resynced, isTrue);
        expect(report.ok, isTrue);
      });

      test('resets at most once per run, and reports a second 410', () async {
        transport.pullError = gone;

        final report = await engine.sync();

        expect(sink.resets, 1);
        expect(transport.pulls, ['old', null]);
        expect(report.error, gone);
      });

      test('keeps the old cursor if clearing the read models fails, so the next run starts over', () async {
        transport.pullFailures.add(gone);
        sink.resetError = StateError('disk full');

        final report = await engine.sync();

        expect(await store.readCursor(), 'old');
        expect(report.ok, isFalse);
      });

      test('leaves the outbox alone', () async {
        final m = await cash(100);
        transport.onPush = (batch) => PushResponse([Rejected(m.id, code: 'domain_rule', message: 'No')]);
        transport.pullFailures.add(gone);

        await engine.sync();

        expect(await statusOf(m), MutationStatus.rejected);
      });
    });
  });

  group('queue', () {
    test('runs one sync at a time; overlapping calls share it', () async {
      await cash(100);
      final gate = Completer<void>();
      final original = transport.onPush;
      transport.onPush = (batch) => original(batch);
      final slow = _SlowTransport(transport, gate.future);
      engine = SyncEngine(store: store, transport: slow, sink: sink, clock: clock, random: Random(1));

      final a = engine.sync();
      final b = engine.sync();
      gate.complete();

      expect(identical(await a, await b), isTrue);
      expect(transport.pushes, hasLength(1));
    });

    test('discards a rejected mutation only', () async {
      final kept = await cash(100);
      final refused = await cash(200);
      transport.onPush = (batch) => PushResponse([Applied(kept.id), Rejected(refused.id, code: 'x', message: 'No')]);
      await engine.sync();

      await engine.discard(refused.id);

      expect(await store.find(refused.id), isNull);
      expect(() => engine.discard(kept.id), throwsStateError);
    });

    test('resends a rejected write with a new ID and key, since the server repeats the first result per key', () async {
      final refused = await cash(100);
      transport.onPush = (batch) => PushResponse([Rejected(refused.id, code: 'invalid_payload', message: 'No')]);
      await engine.sync();
      transport.onPush = (batch) => PushResponse([for (final m in batch) Applied(m.id)]);
      clock.advance(const Duration(minutes: 5));

      final again = await engine.resend(refused.id, payload: {'member_id': 'M1', 'amount_minor': 150});
      await engine.sync();

      expect(again.id, isNot(refused.id));
      expect(again.idempotencyKey, isNot(refused.idempotencyKey));
      expect(again.type, refused.type);
      expect(again.recordedAt, refused.recordedAt);
      expect(transport.pushes.last.single.idempotencyKey, again.idempotencyKey);
      expect(transport.pushes.last.single.payload['amount_minor'], 150);
      expect(await store.find(refused.id), isNull);
      expect(await statusOf(again), MutationStatus.synced);
    });

    test('resends only rejected writes', () async {
      final pending = await cash(100);

      expect(() => engine.resend(pending.id), throwsStateError);
      expect(() => engine.resend('missing'), throwsStateError);
    });

    test('streams the queue as it changes', () async {
      final seen = <List<MutationStatus>>[];
      final sub = engine.watchQueue().listen((q) => seen.add([for (final m in q) m.status]));
      await Future<void>.delayed(Duration.zero);

      await cash(100);
      await engine.sync();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(seen.first, isEmpty);
      expect(seen.last, [MutationStatus.synced]);
      expect(seen, anyElement(equals([MutationStatus.sending])));
    });
  });
}

final class _SlowTransport implements SyncTransport {
  _SlowTransport(this.inner, this.gate);

  final SyncTransport inner;
  final Future<void> gate;

  @override
  Future<PushResponse> push(List<OutboxMutation> batch) async {
    await gate;
    return inner.push(batch);
  }

  @override
  Future<PullResponse> pull(String? cursor) => inner.pull(cursor);
}

/// Jitter that is always the longest allowed delay.
final class _MaxRandom implements Random {
  @override
  int nextInt(int max) => max - 1;

  @override
  double nextDouble() => 0.999;

  @override
  bool nextBool() => true;
}

/// Jitter that is always zero.
final class _ZeroRandom implements Random {
  @override
  int nextInt(int max) => 0;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}

/// Jitter that alternates between the longest and the shortest delay, as independent draws would.
final class _SpreadRandom implements Random {
  var _long = true;

  @override
  int nextInt(int max) => (_long = !_long) ? 0 : max - 1;

  @override
  double nextDouble() => 0.5;

  @override
  bool nextBool() => false;
}
