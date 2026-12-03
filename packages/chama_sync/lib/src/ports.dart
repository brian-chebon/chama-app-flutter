import 'mutation.dart';
import 'pull.dart';
import 'push.dart';

/// Persists the outbox and the pull cursor. The app implements it with drift (SQLite).
///
/// Sync is per group (platform SPEC §14), so a store holds one group's queue and cursor. Run one `SyncEngine` per
/// group, each with a store and a transport bound to that group.
abstract interface class OutboxStore {
  /// Adds a new mutation.
  Future<void> insert(OutboxMutation mutation);

  /// Replaces a stored mutation with the same ID.
  Future<void> update(OutboxMutation mutation);

  /// Removes a mutation. The engine only does this when the user discards a rejected one.
  Future<void> delete(String id);

  /// A mutation by ID, or null.
  Future<OutboxMutation?> find(String id);

  /// Every mutation in the given statuses, oldest first. The engine picks what to send from these itself, so the send
  /// order and backoff rules live in one place rather than in each store.
  Future<List<OutboxMutation>> withStatus(Set<MutationStatus> statuses);

  /// Emits the whole queue whenever it changes, for the queue screen.
  Stream<List<OutboxMutation>> watch();

  /// The saved pull cursor, or null before the first pull.
  Future<String?> readCursor();

  /// Saves the pull cursor.
  Future<void> writeCursor(String? cursor);
}

/// Talks to the platform API for one group. The app implements it with dio.
abstract interface class SyncTransport {
  /// Sends a batch to `POST groups/{group}/sync/push`. Throws [SyncTransportException] when the request fails,
  /// including a 422 for a malformed batch.
  Future<PushResponse> push(List<OutboxMutation> batch);

  /// Fetches one page from `GET groups/{group}/sync/pull`, leaving `cursor` out when it is null. Throws
  /// [SyncTransportException] when the request fails, with the problem+json `code` when there is one.
  Future<PullResponse> pull(String? cursor);
}

/// Applies pulled changes to the local read models.
abstract interface class ReadModelSink {
  /// Upserts the changes and deletes the tombstoned records, ideally in one transaction.
  Future<void> apply(PullResponse page);

  /// Deletes every pulled record, before the engine pulls again from the start.
  ///
  /// Called when the server has pruned past the saved cursor ([SyncTransportException.isResetRequired]). Pruned
  /// tombstones can't be replayed, so keeping the old copy would leave deleted records on the phone. Only the read
  /// models are cleared: the outbox is not touched.
  Future<void> reset();
}

/// A failed request. A failed push goes back to the queue and is retried after a backoff.
final class SyncTransportException implements Exception {
  /// Creates the exception.
  const SyncTransportException(this.message, {this.statusCode, this.code});

  /// What went wrong.
  final String message;

  /// The HTTP status, or null for network errors.
  final int? statusCode;

  /// The `code` from a problem+json body, such as `sync_reset_required` or `validation_failed`.
  final String? code;

  /// True for 401 and 403: retrying won't help until the user signs in again.
  bool get isAuthError => statusCode == 401 || statusCode == 403;

  /// True for 410 `sync_reset_required`: the pull cursor is older than the server's pruned log, so the local copy must
  /// be dropped and pulled again from the start.
  bool get isResetRequired => statusCode == 410 || code == 'sync_reset_required';

  @override
  String toString() => 'SyncTransportException(${statusCode ?? 'network'}${code == null ? '' : ', $code'}): $message';
}
