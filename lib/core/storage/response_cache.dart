import 'dart:convert';

import 'package:chama_ledger/core/storage/app_database.dart';

/// Keeps the last good answer to a read, so the screen can show it when there is no signal (SPEC §4).
///
/// It holds the signed-in person's data, so it is wiped whenever the session is (`CacheClearingSessionStore`).
abstract interface class ResponseCache {
  /// The saved `data` for [key], or null.
  Future<Object?> read(String key);

  Future<void> write(String key, Object? data);

  Future<void> clear();
}

/// [ResponseCache] in drift, which survives a restart. The database is looked up on first use, so handing the cache
/// to a repository never opens it.
final class DriftResponseCache implements ResponseCache {
  new(this._database, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final AppDatabase Function() _database;
  final DateTime Function() _now;

  AppDatabase get _db => _database();

  @override
  Future<Object?> read(String key) async {
    final row = await (_db.select(_db.cachedResponses)..where((t) => t.key.equals(key))).getSingleOrNull();
    return row == null ? null : jsonDecode(row.body);
  }

  @override
  Future<void> write(String key, Object? data) => _db
      .into(_db.cachedResponses)
      .insertOnConflictUpdate(CachedResponsesCompanion.insert(key: key, body: jsonEncode(data), savedAt: _now()));

  @override
  Future<void> clear() => _db.delete(_db.cachedResponses).go();
}

/// [ResponseCache] in memory, for tests.
final class MemoryResponseCache implements ResponseCache {
  final entries = <String, Object?>{};

  @override
  Future<Object?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, Object? data) async => entries[key] = data;

  @override
  Future<void> clear() async => entries.clear();
}
