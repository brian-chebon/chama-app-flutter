# chama_sync

An offline-first outbox and sync engine in pure Dart, with no Flutter imports. The Chama app uses it to record cash
contributions at meetings with no signal and send them later, without ever counting a payment twice.

## How it works

1. **Enqueue.** Every write that is allowed offline becomes an `OutboxMutation`, stored locally. It has a ULID and an
   idempotency key, and starts as `pending`.
2. **Push.** `SyncEngine.sync()` sends due mutations in batches of up to 50, oldest first. The server answers per item:
   - `applied` and `duplicate` mark it `synced`. A duplicate means the server had already seen the key, so a retry after
     a dropped connection is harmless.
   - `rejected` marks it `rejected` with the server's code and message, for the user to see.
3. **Retry.** If the network fails, the batch goes back to `pending` with one shared retry time (exponential backoff with
   full jitter, capped at 30 minutes), so it goes again together. Mutations left in `sending` by a killed app are reset
   to `pending` on the next run.
4. **Order.** Mutations reach the server in `recorded_at` order, because it resolves attendance and drafts
   last-writer-wins. An older mutation that is waiting out a backoff holds back every newer one, and one `sync()` run
   never sends the same mutation twice.
5. **Pull.** After a clean push, the engine pulls changes and tombstones with a cursor until there are no more, and hands
   each page to your `ReadModelSink`.

Nothing is dropped silently: a mutation leaves the queue only when it is synced, or when the user discards it after a
rejection.

## Ports

You provide three implementations; the package ships an in-memory store for tests and demos.

| Port | Responsibility |
|---|---|
| `OutboxStore` | Persist mutations and the pull cursor (the app uses drift/SQLite). |
| `SyncTransport` | `push()` and `pull()` over HTTP (the app uses dio). Throw `SyncTransportException` on failure. |
| `ReadModelSink` | Apply pulled changes and tombstones to the local read models. |

A `Clock` and a `Random` are injectable too, so tests are deterministic.

## Example

```dart
final engine = SyncEngine(
  store: InMemoryOutboxStore(),
  transport: MyHttpTransport(),
  sink: MyDriftSink(),
);

await engine.enqueue(
  type: MutationTypes.contributionCashRecorded,
  payload: {'member_id': '01J...', 'amount_minor': 50000},
);

final report = await engine.sync();
print('${report.applied} applied, ${report.rejected} rejected');
```

## Wire format

`POST /api/v1/groups/{group}/sync/push`

```json
{ "mutations": [{ "id": "01J…", "idempotency_key": "01J…", "type": "contribution.cash_recorded",
  "payload": { … }, "recorded_at": "2026-12-01T09:30:00.000Z" }] }
```

Response: `{ "results": [{ "id": "01J…", "status": "applied" | "duplicate" | "rejected", "code": "…", "message": "…" }] }`

`GET /api/v1/groups/{group}/sync/pull?cursor=…`

```json
{ "changes": [{ "model": "contribution", "id": "01J…", "data": { … } }],
  "tombstones": [{ "model": "contribution", "id": "01J…", "deleted_at": "…" }],
  "next_cursor": "…", "has_more": false }
```

## Development

```bash
dart pub get
dart analyze
dart test
```
