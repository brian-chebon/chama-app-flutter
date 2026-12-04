import 'package:chama_sync/chama_sync.dart';

/// A platform stand-in for sync tests: [online] decides whether requests reach it, [reject] which pushed mutations it
/// refuses (with the platform's `domain_rule`), and every pull returns [pullPage] once.
final class FakeSyncTransport implements SyncTransport {
  bool online = true;
  bool Function(OutboxMutation mutation) reject = _never;
  PullResponse pullPage = const PullResponse(nextCursor: null);
  final pushed = <OutboxMutation>[];
  var _pulled = false;

  static bool _never(OutboxMutation _) => false;

  @override
  Future<PushResponse> push(List<OutboxMutation> batch) async {
    if (!online) {
      throw const SyncTransportException('No connection');
    }
    pushed.addAll(batch);
    return PushResponse([
      for (final m in batch)
        if (reject(m))
          Rejected(m.id, code: 'domain_rule', message: 'That member has left the group.')
        else
          Applied(m.id),
    ]);
  }

  @override
  Future<PullResponse> pull(String? cursor) async {
    if (!online) {
      throw const SyncTransportException('No connection');
    }
    if (_pulled) {
      return PullResponse(nextCursor: cursor);
    }
    _pulled = true;
    return pullPage;
  }
}
