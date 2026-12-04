import 'dart:async';

import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_sync/chama_sync.dart';

/// One [SyncEngine] per group (platform SPEC §14), made on first use and kept, so a group's runs never overlap.
///
/// When the phone gets a connection back, every engine made so far syncs, so writes recorded with no signal go out
/// without the treasurer having to remember.
final class SyncEngines {
  new(this._create, {NetworkStatus? network}) {
    _online = network?.changes.where((online) => online).listen((_) => unawaited(syncAll()));
  }

  final SyncEngine Function(String groupId) _create;
  final _engines = <String, SyncEngine>{};
  StreamSubscription<bool>? _online;

  SyncEngine forGroup(String groupId) => _engines.putIfAbsent(groupId, () => _create(groupId));

  /// Syncs every engine made so far, without waiting out backoffs from when there was no signal. Failures stay in
  /// each engine's queue for the next try.
  Future<void> syncAll() async {
    await Future.wait([for (final engine in _engines.values) engine.syncNow()]);
  }

  Future<void> close() async {
    await _online?.cancel();
  }
}
