## 0.1.0

- Outbox mutations with ULID IDs and idempotency keys.
- `SyncEngine`: batched push (up to 50) in `recorded_at` order, where an older mutation in backoff holds back newer
  ones; per-item results (applied, duplicate, rejected); one shared retry time per failed batch, with exponential
  backoff and full jitter capped at 30 minutes; recovery of interrupted sends; and cursor-based pull with tombstones.
- `InMemoryOutboxStore` for tests and demos.
