import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:drift/drift.dart';

/// chama_sync's [OutboxStore] on the app's drift database, for one group.
///
/// Sync runs one engine per group (platform SPEC §14), so each store reads and writes only its [groupId]'s rows and
/// cursor. The order every read returns, by `recorded_at` and then ID (a ULID, which sorts by time too), is the order
/// the engine sends in.
final class DriftOutboxStore implements OutboxStore {
  new(this._db, this.groupId);

  final AppDatabase _db;
  final String groupId;

  @override
  Future<void> insert(OutboxMutation mutation) => _db.into(_db.outboxMutations).insert(_row(mutation));

  @override
  Future<void> update(OutboxMutation mutation) async {
    final updated = await (_db.update(
      _db.outboxMutations,
    )..where((t) => t.id.equals(mutation.id) & t.groupId.equals(groupId))).write(_row(mutation));
    if (updated == 0) {
      throw StateError('No queued mutation ${mutation.id} in group $groupId');
    }
  }

  @override
  Future<void> delete(String id) =>
      (_db.delete(_db.outboxMutations)..where((t) => t.id.equals(id) & t.groupId.equals(groupId))).go();

  @override
  Future<OutboxMutation?> find(String id) async {
    final row = await (_db.select(
      _db.outboxMutations,
    )..where((t) => t.id.equals(id) & t.groupId.equals(groupId))).getSingleOrNull();
    return row == null ? null : _mutation(row);
  }

  @override
  Future<List<OutboxMutation>> withStatus(Set<MutationStatus> statuses) async {
    if (statuses.isEmpty) {
      return const [];
    }
    final rows = await (_queue()..where((t) => t.status.isInValues(statuses))).get();
    return [for (final row in rows) _mutation(row)];
  }

  @override
  Stream<List<OutboxMutation>> watch() => _queue().watch().map((rows) => [for (final row in rows) _mutation(row)]);

  @override
  Future<String?> readCursor() async {
    final row = await (_db.select(_db.syncCursors)..where((t) => t.groupId.equals(groupId))).getSingleOrNull();
    return row?.cursor;
  }

  @override
  Future<void> writeCursor(String? cursor) => _db
      .into(_db.syncCursors)
      .insertOnConflictUpdate(SyncCursorsCompanion.insert(groupId: groupId, cursor: Value(cursor)));

  SimpleSelectStatement<$OutboxMutationsTable, OutboxRow> _queue() => _db.select(_db.outboxMutations)
    ..where((t) => t.groupId.equals(groupId))
    ..orderBy([(t) => OrderingTerm.asc(t.recordedAt), (t) => OrderingTerm.asc(t.id)]);

  OutboxMutationsCompanion _row(OutboxMutation m) => OutboxMutationsCompanion.insert(
    id: m.id,
    groupId: groupId,
    idempotencyKey: m.idempotencyKey,
    type: m.type,
    payload: m.payload,
    recordedAt: m.recordedAt.toUtc(),
    status: m.status,
    attempts: Value(m.attempts),
    nextAttemptAt: Value(m.nextAttemptAt?.toUtc()),
    lastError: Value(m.lastError),
    rejectionCode: Value(m.rejectionCode),
  );

  static OutboxMutation _mutation(OutboxRow row) => OutboxMutation(
    id: row.id,
    idempotencyKey: row.idempotencyKey,
    type: row.type,
    payload: row.payload,
    recordedAt: row.recordedAt.toUtc(),
    status: row.status,
    attempts: row.attempts,
    nextAttemptAt: row.nextAttemptAt?.toUtc(),
    lastError: row.lastError,
    rejectionCode: row.rejectionCode,
  );
}
