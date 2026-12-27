# M8.6.1 — SQLite Transactional Acceptance and Queue Adapter

## Delivered

- `AqliEdgeSqliteDatabase` opens an injected `DatabaseFactory`, enables
  foreign keys, WAL where available, FULL synchronous durability and a bounded
  SQLite busy timeout.
- The schema bootstrap loads the versioned SQL asset, applies it in the
  database creation transaction and records a SHA-256 checksum. Existing
  migration checksums are verified before the connection is returned.
- `AqliEdgeSqliteTransactionalTaskStore` implements both methods of
  `AqliEdgeTransactionalTaskStore`.
- Acceptance commits the task, scoped idempotency row, task event and outbox
  row in one SQLite transaction. Same-key/same-fingerprint requests replay;
  a different fingerprint or task identity conflicts.
- Queue admission checks task state/version and snapshot validity, checks
  aggregate memory/CPU/accelerator/backend capacity while holding the write
  transaction, then commits the plan, reservation, backend claims, three
  legal task transitions, task events and queued outbox record together.
- Failed capacity checks return without writes. Unexpected persistence errors
  propagate and cause SQLite rollback.

## Dependency boundary

The adapter depends on `sqflite_common`, not a platform-specific database
plugin. Applications inject a `DatabaseFactory`; tests and desktop/FFI
integrations can use `sqflite_common_ffi`. The SQL engine and factory are not
global singletons owned by the domain layer.

The migration SQL is included as a package asset and remains the schema source
of truth. Released migration files must never be edited; future schema changes
must add a new version and forward migration.

## Not yet implemented

- `AqliEdgeWorkerStore`: claim/reclaim, monotonically increasing fencing
  generations, renewals, durable cancellation reads, checkpoints and fenced
  terminal transitions.
- Outbox dispatch/claim/ack API and delivery backoff.
- Bounded retry classification for SQLite busy/locked errors.
- Concurrent-writer, process-kill-at-commit-boundary, backup/restore, WAL
  recovery and corruption tests.
- Platform integration tests for Android, iOS, macOS, Linux and Windows.

Do not connect production workers to this adapter until worker-store
transactions and recovery tests are complete. Inference is never executed
inside a database transaction, and exactly-once inference is not promised.

## Validation

The new FFI tests exercise atomic acceptance, idempotent replay, idempotency
conflict, successful resource admission and no-partial-write behavior when
capacity is insufficient. CI must run `flutter pub get`, `dart format`,
`dart analyze` and the focused test before this increment is considered
verified.
