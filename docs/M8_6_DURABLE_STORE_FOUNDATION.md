# M8.6 — Durable Local Store Foundation

## Purpose

M8.4 and M8.5 define atomic task acceptance/queue admission and fenced worker
lifecycle contracts. M8.6 establishes a versioned relational persistence model
and transaction boundary so those contracts can be implemented without
weakening ACID guarantees.

SQLite is the initial target because it is embedded and local-first. The
versioned SQL migration is in `docs/storage/0001_orchestration.sql`. M8.6.1
implements durable acceptance and queue admission; M8.6.2 implements fenced
worker claims, lease recovery, checkpoints, cancellation and terminal writes;
M8.6.3 implements fenced at-least-once outbox delivery, retry and dead-letter
state. Operational crash and platform recovery verification remain outstanding.

## Ownership

Infrastructure lives under
`lib/src/orchestration/storage/sqlite/`. It implements
`AqliEdgeTransactionalTaskStore` and `AqliEdgeWorkerStore` using one
transaction owner and one injected database connection. Domain/application
remain database-neutral. Do not expose SQLite row types in public APIs.

Large audio, image, tensor and model artifacts stay in managed or
content-addressed artifact storage. Persist only opaque references, sizes and
digests in SQLite.

## Tables

The initial migration defines tasks, scoped idempotency records, immutable
execution plans, resource reservations and per-backend claims, worker leases,
stage checkpoints, append-only task events, transactional outbox events and
checksummed schema migration history.

## Required transaction boundaries

- **Accept:** task + unique (scope,key) idempotency record + accepted event +
  outbox record commit together. Same key/fingerprint replays the original
  task; different fingerprint conflicts.
- **Queue:** compare task version and capacity snapshot, reserve all resource
  dimensions, persist plan, append legal transitions and queued outbox event
  together. Any failed precondition rolls back every write.
- **Claim/reclaim:** serialize competing workers, claim queued or expired
  running work, increment the per-task fencing generation and task version,
  and install the new lease atomically.
- **Renew/checkpoint:** compare task, lease ID, owner and fencing token; reject
  expired or stale generations. Checkpoint sequence is monotonic; identical
  content replay is idempotent and conflicting replay is rejected.
- **Cancellation:** persist a cooperative cancellation flag. The terminal
  transaction resolves cancellation against completion/failure.
- **Terminal:** completion/failure/cancellation wins one conditional terminal
  transition; persist terminal event/metadata, release reservation exactly
  once, invalidate the lease and append outbox record in one transaction.
- **Outbox:** insert with domain change; claim with a durable lease and fence;
  publish at-least-once outside the transaction; acknowledge or reschedule
  idempotently; dead-letter after a bounded attempt policy; consumers deduplicate
  by stable event ID. See [M8.6.3](M8_6_3_TRANSACTIONAL_OUTBOX.md).

Never run inference or external callbacks inside a database transaction.

## SQLite operational policy

Enable and verify foreign keys on every connection. Use WAL where supported;
use FULL synchronous durability for the initial adapter. Keep writes short,
define isolate/connection ownership, and use bounded busy timeout and bounded
retries only for known transient lock errors. Store UTC epoch microseconds as
integers. Backups must be SQLite-consistent snapshots, including WAL state.
Never silently recreate a database containing acknowledged tasks after
corruption.

Migrations are ordered, checksummed and tested from every supported prior
version. Never edit a released migration; add a forward migration.

## Acceptance tests before production

1. Concurrent same-key/same-fingerprint calls create one task.
2. Same key with different fingerprint yields conflict.
3. Crash at every write boundary yields full commit or rollback.
4. Concurrent queue admission cannot over-reserve capacity.
5. Concurrent workers cannot claim one task simultaneously.
6. Lease reclaim increments fencing generation.
7. Old-generation renew/checkpoint/terminal mutations are rejected.
8. Checkpoint replay/conflict is deterministic.
9. Cancellation/completion race has one terminal winner.
10. Reservation release and outbox append occur exactly once per terminal commit.
11. Migration, backup, restore, WAL recovery and corruption paths are tested.

## Rust boundary

Dart remains the initial transaction owner. Rust may own a measured native hot
path later, but never split one logical ACID transaction across Dart and Rust
calls.
