/// A changed record to upsert into a local read model.
final class ReadModelChange {
  /// Creates the change.
  const ReadModelChange({required this.model, required this.id, required this.data});

  /// Parses one item of `changes`.
  factory ReadModelChange.fromJson(Map<String, Object?> json) => ReadModelChange(
    model: _string(json, 'model'),
    id: _string(json, 'id'),
    data: json['data'] is Map<String, Object?> ? json['data']! as Map<String, Object?> : const {},
  );

  /// The read model, such as `contribution` or `member`.
  final String model;

  /// The record's ID.
  final String id;

  /// The record as the server now has it.
  final Map<String, Object?> data;
}

/// A record deleted on the server, to remove locally.
final class Tombstone {
  /// Creates the tombstone.
  const Tombstone({required this.model, required this.id, required this.deletedAt});

  /// Parses one item of `tombstones`.
  factory Tombstone.fromJson(Map<String, Object?> json) => Tombstone(
    model: _string(json, 'model'),
    id: _string(json, 'id'),
    deletedAt: DateTime.parse(_string(json, 'deleted_at')).toUtc(),
  );

  /// The read model.
  final String model;

  /// The deleted record's ID.
  final String id;

  /// When it was deleted.
  final DateTime deletedAt;
}

/// One page of changes from `GET sync/pull`.
final class PullResponse {
  /// Creates the page.
  const PullResponse({
    this.changes = const [],
    this.tombstones = const [],
    required this.nextCursor,
    this.hasMore = false,
  });

  /// Parses the pull response.
  factory PullResponse.fromJson(Map<String, Object?> json) => PullResponse(
    changes: [
      for (final c in (json['changes'] as List<Object?>?) ?? const <Object?>[])
        ReadModelChange.fromJson(c! as Map<String, Object?>),
    ],
    tombstones: [
      for (final t in (json['tombstones'] as List<Object?>?) ?? const <Object?>[])
        Tombstone.fromJson(t! as Map<String, Object?>),
    ],
    nextCursor: json['next_cursor'] as String?,
    hasMore: json['has_more'] == true,
  );

  /// Records to upsert.
  final List<ReadModelChange> changes;

  /// Records to delete.
  final List<Tombstone> tombstones;

  /// The cursor for the next pull. Saved only after the page has been applied.
  final String? nextCursor;

  /// Whether another page is waiting.
  final bool hasMore;
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw FormatException('Missing "$key"', json);
  }
  return value;
}
