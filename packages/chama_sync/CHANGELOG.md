## 0.1.0

- Outbox mutations with ULID IDs and idempotency keys.
- `SyncEngine`: batched push (up to 50) in `recorded_at` order, where an older mutation in backoff holds back newer
  ones; per-item results (applied, duplicate, rejected); one shared retry time per failed batch, with exponential
  backoff and full jitter capped at 30 minutes; recovery of interrupted sends; and cursor-based pull with tombstones.
- A 410 `sync_reset_required` on pull clears the read models (`ReadModelSink.reset()`) and the cursor, then pulls from
  the start.
- `SyncEngine.resend()` sends a rejected write again with a new ID and idempotency key.
- `SyncTransportException.code` carries the problem+json code.
- `enqueue()` copies the payload through JSON and freezes it all the way down, and refuses a payload that isn't JSON.
- `Rejected.isAppBug` for `idempotency_conflict` and `unknown_type`.
- `InMemoryOutboxStore` for tests and demos.
- `example/example.dart`: a whole sync run against a pretend server.
