import 'mutation.dart';
import 'pull.dart';
import 'push.dart';

/// Persists the outbox and the pull cursor. The app implements it with drift (SQLite).
abstract interface class OutboxStore {
  /// Adds a new mutation.
  Future<void> insert(OutboxMutation mutation);

  /// Replaces a stored mutation with the same ID.
  Future<void> update(OutboxMutation mutation);

  /// Removes a mutation. The engine only does this when the user discards a rejected one.
  Future<void> delete(String id);

  /// A mutation by ID, or null.
  Future<OutboxMutation?> find(String id);

  /// Up to [limit] pending mutations that are due at [now], oldest [OutboxMutation.recordedAt] first.
  Future<List<OutboxMutation>> due({required DateTime now, required int limit});

  /// Every mutation in the given statuses, oldest first.
  Future<List<OutboxMutation>> withStatus(Set<MutationStatus> statuses);

  /// Emits the whole queue whenever it changes, for the queue screen.
  Stream<List<OutboxMutation>> watch();

  /// The saved pull cursor, or null before the first pull.
  Future<String?> readCursor();

  /// Saves the pull cursor.
  Future<void> writeCursor(String? cursor);
}

/// Talks to the platform API. The app implements it with dio.
abstract interface class SyncTransport {
  /// Sends a batch to `sync/push`. Throws [SyncTransportException] when the request fails.
  Future<PushResponse> push(List<OutboxMutation> batch);

  /// Fetches one page from `sync/pull`. Throws [SyncTransportException] when the request fails.
  Future<PullResponse> pull(String? cursor);
}

/// Applies pulled changes to the local read models.
abstract interface class ReadModelSink {
  /// Upserts the changes and deletes the tombstoned records, ideally in one transaction.
  Future<void> apply(PullResponse page);
}

/// A failed request. The batch goes back to the queue and is retried after a backoff.
final class SyncTransportException implements Exception {
  /// Creates the exception.
  const SyncTransportException(this.message, {this.statusCode});

  /// What went wrong.
  final String message;

  /// The HTTP status, or null for network errors.
  final int? statusCode;

  /// True for 401 and 403: retrying won't help until the user signs in again.
  bool get isAuthError => statusCode == 401 || statusCode == 403;

  @override
  String toString() => 'SyncTransportException(${statusCode ?? 'network'}): $message';
}
