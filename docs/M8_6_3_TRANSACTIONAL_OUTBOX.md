# M8.6.3 — Transactional Outbox Delivery and Recovery

## Delivered

- Forward-only migration `0002_outbox_delivery.sql`; migration `0001` is
  unchanged. SQLite schema version is now 2 and verifies both migration
  checksums when opening a database.
- `AqliEdgeSqliteOutboxStore` atomically claims pending events, increments
  attempts and a per-event fencing token, and persists a delivery lease.
- Expired claims can be reclaimed by another dispatcher. A newer claim
  increments the fence, so the previous dispatcher cannot acknowledge,
  reschedule or dead-letter the event.
- Acknowledgement is idempotent after delivery. Retry scheduling persists a
  future availability time; events reaching the configured attempt limit are
  moved to a durable dead-letter state.
- `AqliEdgeOutboxDispatcher` is transport-neutral. It invokes publishers
  outside SQLite transactions and persists only a bounded error code, never
  exception text or event payloads.
- The dispatcher obtains a fresh UTC clock reading after publish before
  acknowledging. A publisher that outlives its lease cannot commit an
  acknowledgement using the stale claim-time timestamp.

## Delivery semantics

Delivery is **at least once**, not exactly once. If a process publishes an
event and crashes before acknowledgement commits, a later dispatcher may
publish the same event again. Every event has a stable `eventId`; downstream
consumers must deduplicate by that ID, ideally in the same transaction as
their own side effect.

The dispatcher deliberately does not own a transport, network client, global
timer, background isolate or application lifecycle. The host application
schedules bounded batches and supplies a publisher. This keeps offline-first
runtime policy and platform lifecycle outside the persistence adapter.

## Transaction boundaries

- Claim: select eligible events and persist owner, lease ID, expiry, attempt
  count and incremented fencing token in one transaction.
- Acknowledge: verify unexpired lease identity and fence, mark delivered and
  clear lease in one transaction.
- Retry/dead-letter: verify unexpired lease identity and fence, then either
  persist the next availability time or dead-letter the event and clear lease
  in one transaction.
- Publish: always outside SQLite transaction. No external callback or network
  operation may execute while the database is locked.

A crash after claim leaves a lease that becomes reclaimable after expiry. A
crash after publish but before acknowledgement can cause duplicate delivery.
A stale dispatcher cannot overwrite the newer claim. A transient publisher
failure is rescheduled with capped exponential backoff; after the configured
maximum attempts the event remains durably dead-lettered for operator
inspection or a future explicit replay workflow.

## Operational policy and limitations

- Use stable, non-secret dispatcher owner IDs and UTC timestamps from a
  trusted host clock. Clock skew between processes can affect lease expiry;
  production deployments must define a clock source and skew budget.
- Keep batch size bounded (1–100) and lease duration longer than expected
  publication latency, with renewal added only if a transport needs longer
  delivery windows.
- Consumers must deduplicate by event ID. Do not claim exactly-once external
  side effects.
- Dead-letter inspection, audited replay, transport-specific delivery
  receipts, multi-process crash injection and platform durability testing
  remain follow-on work.
- Do not claim production readiness until migration upgrade, contention,
  process-kill, backup/restore, WAL and supported-platform tests run in CI.
