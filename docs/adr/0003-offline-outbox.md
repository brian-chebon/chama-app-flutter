# 0003. Offline writes through an outbox

- **Status:** accepted
- **Date:** 2026-12-01

## Context

Treasurers record cash contributions during meetings, often where there is no signal. A recorded payment must never be
lost, and it must never be counted twice. That holds when the phone retries, when the app is killed mid-sync, and when
the same batch reaches the server twice.

The platform's ledger in MySQL is the only source of truth for money. The sync contract (push, pull, the mutation types
allowed offline, and the conflict rules) is defined in the platform repo's `docs/SPEC.md` §14.

Options considered:
- **Online only.** This fails the main use case.
- **Firestore offline persistence.** This creates a second store of record next to the ledger, which then needs
  reconciling.
- **CRDTs.** These are more than needed: cash contributions only add, and the few other offline writes can be
  last-writer-wins.
- **A local outbox with idempotent push.**

## Decision

Use a **local outbox** in drift, synced by a pure-Dart engine in `packages/chama_sync`.

- **Outbox rows.** Each offline write is a row with a ULID, an idempotency key, a type, a JSON payload, `recorded_at`,
  an attempt count, a status (pending, sending, synced or rejected) and the last error.
- **Push.** Rows go in batches of up to 50 to `POST /api/v1/groups/{group}/sync/push`. `applied` and `duplicate` both
  mean synced; `rejected` is shown to the user with the server's reason.
- **Pull.** `GET /api/v1/groups/{group}/sync/pull?cursor=` updates the drift read models and applies tombstones.
- **Per group.** Both endpoints are per group, so there is one engine per group, each with its own queue and cursor.
- **Allowed offline.** Only the mutation types the platform allows: cash contributions, attendance and minutes drafts.
  Anything that needs two officials stays online-only.
- **Conflicts.** Resolved by the server, as the platform SPEC defines. The app never invents its own rules.
- **When it syncs.** At start-up, when the connection returns, periodically through workmanager, and when the user taps
  "sync now". Retries use exponential backoff with jitter, capped at 30 minutes.
- **Engine design.** The engine depends only on small ports (storage, transport, clock), so it is tested with a fake
  clock and a fake transport and can later be published to pub.dev.

## Consequences

- Retries are safe: the idempotency key makes a repeated push return `duplicate` instead of posting again.
- The UI must show every queued write as pending, synced or rejected. Rejected items need a screen where the treasurer
  sees why.
- Read models can be stale while offline. Screens show when they were last synced.
- Background sync is best-effort: Android's minimum periodic interval is about 15 minutes, and iOS decides when to run.
- New offline mutation types need a change to the platform contract first.
