import 'dart:convert';

import 'package:chama_sync/chama_sync.dart' show MutationStatus;
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// The outbox: writes made on the phone that haven't reached the platform yet (SPEC §4).
///
/// One table for every group, keyed by [groupId], because sync runs per group (platform SPEC §14). Rows follow
/// chama_sync's `OutboxMutation` field for field.
@DataClassName('OutboxRow')
class OutboxMutations extends Table {
  /// A ULID made on the phone.
  TextColumn get id => text()();

  TextColumn get groupId => text()();

  /// Unique, because the platform treats a reused key as the same change.
  TextColumn get idempotencyKey => text().unique()();

  TextColumn get type => text()();

  /// JSON. Stored as text and decoded by [JsonMapConverter].
  TextColumn get payload => text().map(const JsonMapConverter())();

  /// UTC with milliseconds (`store_date_time_values_as_text` in build.yaml). The engine sends in this order, and two
  /// payments recorded in the same second must keep theirs.
  DateTimeColumn get recordedAt => dateTime()();

  TextColumn get status => textEnum<MutationStatus>()();

  IntColumn get attempts => integer().withDefault(const Constant(0))();

  DateTimeColumn get nextAttemptAt => dateTime().nullable()();

  TextColumn get lastError => text().nullable()();

  TextColumn get rejectionCode => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Each group's sync pull cursor (platform SPEC §14). Null before the first pull and after a reset.
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get groupId => text()();

  TextColumn get cursor => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {groupId};
}

/// A group's members as the last sync pull left them (platform SPEC §14, model `member`), so the treasurer can pick
/// one with no signal.
@DataClassName('CachedMemberRow')
class CachedMembers extends Table {
  TextColumn get groupId => text()();

  TextColumn get id => text()();

  TextColumn get memberNo => text()();

  TextColumn get name => text()();

  TextColumn get role => text()();

  TextColumn get status => text()();

  @override
  Set<Column<Object>> get primaryKey => {groupId, id};
}

/// A group's contribution schedules from the last pull (model `contribution_schedule`).
@DataClassName('CachedScheduleRow')
class CachedSchedules extends Table {
  TextColumn get groupId => text()();

  TextColumn get id => text()();

  TextColumn get name => text()();

  /// Integer cents.
  IntColumn get amountMinor => integer()();

  BoolColumn get active => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {groupId, id};
}

/// The last good answer to a read the app shows offline: the group home and statements (SPEC §4: "the read-model
/// cache"). The `data` of the platform's response, as JSON text, keyed by what was asked.
@DataClassName('CachedResponseRow')
class CachedResponses extends Table {
  TextColumn get key => text()();

  TextColumn get body => text()();

  DateTimeColumn get savedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// The app's SQLite database (drift). It holds what must survive a restart with no signal: the outbox, the sync
/// cursors and the read-model cache the pulls fill.
@DriftDatabase(tables: [OutboxMutations, SyncCursors, CachedMembers, CachedSchedules, CachedResponses])
class AppDatabase extends _$AppDatabase {
  /// A database on [e], the query executor; tests pass `NativeDatabase.memory()`.
  new(super.e);

  /// The database file on the phone (`chama_ledger.sqlite` in the app's documents folder).
  ///
  /// Only dev and prod open it: the demo, the web build included, runs on fakes, so the web build needs no SQLite
  /// WASM files yet.
  factory onDevice() => AppDatabase(driftDatabase(name: 'chama_ledger'));

  /// Raise it with every schema change and add the step to [migration].
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // 2: the members and schedules cache for offline cash recording.
        await m.createTable(cachedMembers);
        await m.createTable(cachedSchedules);
      }
      if (from < 3) {
        // 3: the last good home and statement answers, for reading them offline.
        await m.createTable(cachedResponses);
      }
    },
    beforeOpen: (details) async {
      // SQLite leaves foreign keys off unless asked, per connection.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

/// A JSON object stored as text.
class JsonMapConverter extends TypeConverter<Map<String, Object?>, String> {
  const new();

  @override
  Map<String, Object?> fromSql(String fromDb) => (jsonDecode(fromDb) as Map<String, dynamic>).cast<String, Object?>();

  @override
  String toSql(Map<String, Object?> value) => jsonEncode(value);
}
