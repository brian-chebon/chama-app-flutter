import 'dart:async';

import 'mutation.dart';
import 'ports.dart';

/// An [OutboxStore] kept in memory, for tests and the app's demo flavor. Everything is lost when the process ends.
final class InMemoryOutboxStore implements OutboxStore {
  final _items = <String, OutboxMutation>{};
  final _changes = StreamController<List<OutboxMutation>>.broadcast();
  String? _cursor;

  List<OutboxMutation> get _sorted => _items.values.toList()..sort(_byRecordedAt);

  static int _byRecordedAt(OutboxMutation a, OutboxMutation b) {
    final byTime = a.recordedAt.compareTo(b.recordedAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  void _emit() => _changes.add(List.unmodifiable(_sorted));

  @override
  Future<void> insert(OutboxMutation mutation) async {
    if (_items.containsKey(mutation.id)) {
      throw StateError('Mutation ${mutation.id} already exists.');
    }
    _items[mutation.id] = mutation;
    _emit();
  }

  @override
  Future<void> update(OutboxMutation mutation) async {
    if (!_items.containsKey(mutation.id)) {
      throw StateError('Mutation ${mutation.id} does not exist.');
    }
    _items[mutation.id] = mutation;
    _emit();
  }

  @override
  Future<void> delete(String id) async {
    if (_items.remove(id) != null) {
      _emit();
    }
  }

  @override
  Future<OutboxMutation?> find(String id) async => _items[id];

  @override
  Future<List<OutboxMutation>> due({required DateTime now, required int limit}) async => _sorted
      .where((m) => m.status == MutationStatus.pending)
      .where((m) => m.nextAttemptAt == null || !m.nextAttemptAt!.isAfter(now))
      .take(limit)
      .toList();

  @override
  Future<List<OutboxMutation>> withStatus(Set<MutationStatus> statuses) async =>
      _sorted.where((m) => statuses.contains(m.status)).toList();

  @override
  Stream<List<OutboxMutation>> watch() async* {
    yield List.unmodifiable(_sorted);
    yield* _changes.stream;
  }

  @override
  Future<String?> readCursor() async => _cursor;

  @override
  Future<void> writeCursor(String? cursor) async => _cursor = cursor;

  /// Closes the change stream.
  Future<void> close() => _changes.close();
}
