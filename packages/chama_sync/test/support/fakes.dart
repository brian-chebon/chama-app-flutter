import 'package:chama_sync/chama_sync.dart';

final class FakeClock implements Clock {
  FakeClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;

  void advance(Duration by) => current = current.add(by);
}

/// Answers pushes and pulls from scripts; by default it applies everything and returns one empty pull page.
final class FakeTransport implements SyncTransport {
  final pushes = <List<OutboxMutation>>[];
  final pulls = <String?>[];

  PushResponse Function(List<OutboxMutation> batch) onPush = (batch) =>
      PushResponse([for (final m in batch) Applied(m.id)]);

  List<PullResponse> pullPages = [const PullResponse(nextCursor: 'c1')];
  Object? pushError;
  Object? pullError;

  @override
  Future<PushResponse> push(List<OutboxMutation> batch) async {
    pushes.add(batch);
    if (pushError != null) {
      throw pushError!;
    }
    return onPush(batch);
  }

  @override
  Future<PullResponse> pull(String? cursor) async {
    pulls.add(cursor);
    if (pullError != null) {
      throw pullError!;
    }
    return pullPages.length > 1 ? pullPages.removeAt(0) : pullPages.first;
  }
}

final class RecordingSink implements ReadModelSink {
  final pages = <PullResponse>[];

  @override
  Future<void> apply(PullResponse page) async => pages.add(page);
}
