import 'package:chama_ledger/core/storage/app_database.dart';
import 'package:chama_ledger/core/storage/drift_read_model_sink.dart';
import 'package:chama_sync/chama_sync.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_fixtures.dart';

void main() {
  late AppDatabase db;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  // The member as the platform documents it; a pull's `data` is the same JSON as the API resource (platform SPEC §14).
  final member = apiObject('members.show');
  final schedule = <String, Object?>{
    'id': '01je6q4m2z0000000000000018',
    'name': 'Monthly savings',
    'amount': {'minor': 100000, 'currency': 'KES', 'formatted': 'KES 1,000.00'},
    'frequency': 'monthly',
    'due_day': 5,
    'starts_on': '2026-01-01',
    'ends_on': null,
    'active': true,
  };

  PullResponse page({List<ReadModelChange> changes = const [], List<Tombstone> tombstones = const []}) =>
      PullResponse(changes: changes, tombstones: tombstones, nextCursor: '1');

  test('caches the members and schedules a pull brings, and leaves other models alone', () async {
    await DriftReadModelSink(db, 'g1').apply(
      page(
        changes: [
          ReadModelChange(model: 'member', id: member['id']! as String, data: member),
          ReadModelChange(model: 'contribution_schedule', id: schedule['id']! as String, data: schedule),
          const ReadModelChange(model: 'contribution', id: 'c1', data: {'anything': true}),
        ],
      ),
    );

    final members = await db.select(db.cachedMembers).get();
    final schedules = await db.select(db.cachedSchedules).get();

    expect(members.single.memberNo, '0002');
    expect(members.single.name, 'Baraka Mfano');
    expect(members.single.status, 'active');
    expect(schedules.single.amountMinor, 100000);
    expect(schedules.single.active, isTrue);
  });

  test('updates in place, deletes tombstones, and keeps each group to itself', () async {
    final g1 = DriftReadModelSink(db, 'g1');
    final g2 = DriftReadModelSink(db, 'g2');
    final id = member['id']! as String;
    await g1.apply(
      page(
        changes: [ReadModelChange(model: 'member', id: id, data: member)],
      ),
    );
    await g2.apply(
      page(
        changes: [ReadModelChange(model: 'member', id: id, data: member)],
      ),
    );

    await g1.apply(
      page(
        changes: [
          ReadModelChange(model: 'member', id: id, data: {...member, 'status': 'suspended'}),
        ],
      ),
    );
    expect((await db.select(db.cachedMembers).get()).map((m) => '${m.groupId}:${m.status}'), [
      'g1:suspended',
      'g2:active',
    ]);

    await g1.apply(
      page(
        tombstones: [Tombstone(model: 'member', id: id, deletedAt: DateTime.utc(2026, 12, 4))],
      ),
    );
    expect((await db.select(db.cachedMembers).get()).map((m) => m.groupId), ['g2']);

    await g2.reset();
    expect(await db.select(db.cachedMembers).get(), isEmpty);
  });
}
