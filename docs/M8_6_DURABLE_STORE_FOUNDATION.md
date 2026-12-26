# M8.6 — Durable Local Store Foundation

## Purpose

M8.4 and M8.5 define atomic task acceptance/queue admission and fenced worker
lifecycle contracts. M8.6 establishes a versioned relational persistence model
and transaction boundary so those contracts can be implemented without
weakening ACID guarantees.

SQLite is the initial target because it is embedded and local-first. The SQL
migration in `docs/storage/0001_orchestration.sql` is a schema artifact, not a
claim that a production adapter is already implemented. The concrete adapter
and fault-injection suite are required before enabling durable workers in
production.

## Ownership

Implement infrastructure under
`lib/src/orchestration/storage/sqlite/`. It implements the existing
`AqliEdgeTransactionalTaskStore` and `AqliEdgeWorkerStore` ports using one
transaction owner. Domain/application remain database-neutral. Do not expose
SQLite row types in public APIs.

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
- **Queue:** compare task version and live capacity, reserve all resource
  dimensions, persist plan, append legal transitions and queued outbox event
  together. Any failed precondition rolls back every write.
- **Claim:** serialize competing workers, claim queued/expired work, increment
  per-task fencing generation and install lease atomically.
- **Renew/checkpoint:** compare task, lease ID, owner and fencing token; reject
  expired or stale generations. Checkpoint sequence is monotonic; duplicate
  sequence is accepted only for identical content.
- **Terminal:** completion/failure/cancellation wins one conditional terminal
  transition; persist terminal event/metadata, release reservation exactly
  once, invalidate lease and append outbox record in one transaction.
- **Outbox:** insert with domain change; dispatch at-least-once outside the
  transaction; mark delivered idempotently and deduplicate consumers by ID.

Never run inference or external callbacks inside a database transaction.

## SQLite operational policy

Enable and verify foreign keys on every connection. Use WAL where supported;
choose documented synchronous durability settings per platform. Keep writes
short, define isolate/connection ownership, and use bounded busy timeout and
bounded retries only for known transient lock errors. Store UTC epoch
microseconds as integers. Backups must be SQLite-consistent snapshots,
including WAL state. Never silently recreate a database containing acknowledged
tasks after corruption.

Migrations are ordered, checksummed and tested from every supported prior
version. Never edit a released migration; add a forward migration.

## Acceptance tests before production

1. Concurrent same-key/same-fingerprint calls create one task.
2. Same key with different fingerprint yields conflict.
3. Crash at every write boundary yields full commit or rollback.
4. Concurrent queue admission cannot over-reserve capacity.
5. Lease reclaim increments fencing generation.
6. Old-generation renew/checkpoint/terminal mutations are rejected.
7. Checkpoint replay/conflict is deterministic.
8. Cancellation/completion race has one terminal winner.
9. Reservation release and outbox append occur exactly once per terminal commit.
10. Migration, backup, restore, WAL recovery and corruption paths are tested.

## Rust boundary

Do not add a SQLite binding merely to make the schema appear implemented.
Select a maintained binding after verifying OS/ABI coverage, transaction
semantics, WAL, isolate behavior and maintenance status. Dart remains the
initial transaction owner. Rust may own a measured native hot path later, but
never split one logical ACID transaction across Dart and Rust calls.
