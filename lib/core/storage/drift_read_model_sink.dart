import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:drift/drift.dart';

/// chama_sync's [ReadModelSink] on the app's drift cache, for one group: each pulled page upserts the members and
/// contribution schedules it carries and deletes their tombstones, in one transaction with nothing else.
///
/// Other models in a page (`contribution` today) are left for the features that will cache them; the engine still
/// moves the cursor past them, which is right, because a full pull after [reset] brings them back.
final class DriftReadModelSink implements ReadModelSink {
  new(this._db, this.groupId);

  final AppDatabase _db;
  final String groupId;

  @override
  Future<void> apply(PullResponse page) => _db.transaction(() async {
    for (final change in page.changes) {
      final data = change.data;
      switch (change.model) {
        case 'member':
          await _db
              .into(_db.cachedMembers)
              .insertOnConflictUpdate(
                CachedMembersCompanion.insert(
                  groupId: groupId,
                  id: change.id,
                  memberNo: data['member_no']! as String,
                  name: data['name']! as String,
                  role: data['role']! as String,
                  status: data['status']! as String,
                ),
              );
        case 'contribution_schedule':
          await _db
              .into(_db.cachedSchedules)
              .insertOnConflictUpdate(
                CachedSchedulesCompanion.insert(
                  groupId: groupId,
                  id: change.id,
                  name: data['name']! as String,
                  amountMinor: _minor(data['amount']),
                  active: data['active'] == true,
                ),
              );
      }
    }

    for (final tombstone in page.tombstones) {
      switch (tombstone.model) {
        case 'member':
          await (_db.delete(
            _db.cachedMembers,
          )..where((t) => t.groupId.equals(groupId) & t.id.equals(tombstone.id))).go();
        case 'contribution_schedule':
          await (_db.delete(
            _db.cachedSchedules,
          )..where((t) => t.groupId.equals(groupId) & t.id.equals(tombstone.id))).go();
      }
    }
  });

  @override
  Future<void> reset() => _db.transaction(() async {
    await (_db.delete(_db.cachedMembers)..where((t) => t.groupId.equals(groupId))).go();
    await (_db.delete(_db.cachedSchedules)..where((t) => t.groupId.equals(groupId))).go();
  });

  /// Money comes as `{minor, currency, formatted}`; a bare integer is accepted too.
  static int _minor(Object? json) => switch (json) {
    final int minor => minor,
    {'minor': final int minor} => minor,
    _ => throw FormatException('Not an amount: $json'),
  };
}
