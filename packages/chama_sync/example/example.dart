// A whole sync run against a pretend server, with nothing to set up: `dart run example/example.dart`.
//
// A treasurer records two cash contributions at a meeting with no signal. When the signal comes back, sync() pushes
// both; the server applies one and rejects the other, and then hands back the group's latest balances.

import 'package:chama_sync/chama_sync.dart';

Future<void> main() async {
  final store = InMemoryOutboxStore();
  final engine = SyncEngine(store: store, transport: PretendServer(), sink: PrintingSink());

  await engine.enqueue(
    type: MutationTypes.contributionCashRecorded,
    payload: {'member_id': 'member-1', 'amount_minor': 50000, 'received_on': '2026-04-10'},
  );
  await engine.enqueue(
    type: MutationTypes.contributionCashRecorded,
    payload: {'member_id': 'member-2', 'amount_minor': 0, 'received_on': '2026-04-10'},
  );

  final report = await engine.sync();
  print('${report.applied} applied, ${report.rejected} rejected, ${report.pulled} change(s) pulled');

  for (final mutation in await store.withStatus({MutationStatus.rejected})) {
    print('Rejected: ${mutation.payload['member_id']}: ${mutation.lastError}');
  }
}

/// Stands in for `POST sync/push` and `GET sync/pull`: refuses an amount of zero, applies the rest.
final class PretendServer implements SyncTransport {
  @override
  Future<PushResponse> push(List<OutboxMutation> batch) async => PushResponse([
    for (final mutation in batch)
      if (mutation.payload['amount_minor'] == 0)
        Rejected(mutation.id, code: 'invalid_payload', message: 'The amount must be more than zero.')
      else
        Applied(mutation.id),
  ]);

  @override
  Future<PullResponse> pull(String? cursor) async => const PullResponse(
    changes: [
      ReadModelChange(model: 'member_balance', id: 'member-1', data: {'savings_minor': 550000}),
    ],
    nextCursor: 'cursor-1',
  );
}

/// Where an app would write pulled changes into its local database.
final class PrintingSink implements ReadModelSink {
  @override
  Future<void> apply(PullResponse page) async {
    for (final change in page.changes) {
      print('Pulled ${change.model} ${change.id}: ${change.data}');
    }
  }

  @override
  Future<void> reset() async => print('Server asked for a full resync');
}
