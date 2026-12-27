# M8.6.2 — SQLite Fenced Worker Store and Recovery

## Delivered

The SQLite infrastructure adapter now implements the worker-store contract in
`lib/src/orchestration/storage/sqlite/sqlite_worker_store.dart`. It shares
the same injected database connection and SQLite transaction owner as the
acceptance/queue adapter.

- **Claim:** atomically claims queued work or reclaims a running task whose
  persisted lease has expired. Each claim increments the task version and
  monotonically increases the per-task fencing token.
- **Lease identity:** each claim replaces the lease ID, owner, generation and
  expiry in one transaction. The task's plan and held reservation are read
  from the same durable ledger.
- **Renew:** checks task version, lease ID, owner, fencing token and expiry
  before extending the lease.
- **Cancellation:** a durable cancellation request is persisted separately
  from execution. The worker checks it with a trusted current timestamp; a
  cancellation/completion race is resolved by the terminal transaction.
- **Checkpoint:** verifies the current unexpired lease and stage membership.
  Checkpoint sequence is monotonic; exact content replay is idempotent and
  conflicting replay is rejected. The content fingerprint excludes the
  recording timestamp so a retried write can have a new observation time.
- **Terminal:** completion, failure or cancellation conditionally changes the
  running task, releases its held reservation exactly once, removes the lease,
  appends the task event and appends the outbox event in one transaction.
  A cancellation flag wins over a concurrent completion/failure commit.

## Recovery and fencing rules

A worker whose lease expired or whose generation was replaced cannot renew,
checkpoint, complete, fail or cancel the task. Reclaiming increments both the
task version and fencing token, so a late response from the old worker cannot
commit against the new generation.

The task remains in `running` during a lease reclaim; the new owner resumes
from durable checkpoints. This is replay-safe orchestration, not exactly-once
inference. A native inference call that completed before a process crash may
be executed again if its result was not durably committed.

The lease expiry is checked against a caller-supplied trusted UTC `now` on
every mutation, including checkpoint and terminal writes. Event timestamps
are separate data and cannot be backdated to extend a lease. Do not use
checkpoint/terminal timestamps or wall-clock reads hidden inside the adapter
as a substitute for the worker's trusted current time.

## Cancellation

`requestCancellation` directly terminalizes accepted/validated/planned tasks,
and queued tasks with atomic reservation release. For running work it durably
sets the cancellation flag. It does not interrupt a native inference call by
force. Runtime adapters must cooperate through `AqliEdgeWorkerContext`; if an
in-flight native call cannot be interrupted, the worker observes cancellation
at the next safe boundary. The running-task terminal commit then releases
resources and publishes the cancellation event atomically.

## Not yet implemented

- Outbox claim, dispatch, retry/backoff and delivery acknowledgement.
- Explicit retry scheduling and policy for failures marked retryable. The
  current worker store persists failure as terminal; it does not silently
  requeue failed inference.
- Crash injection at every transaction boundary, multi-process contention,
  backup/restore, WAL recovery and corruption tests.
- Platform integration and durability verification on Android, iOS, macOS,
  Linux and Windows.

Do not treat the adapter as production-ready until the listed recovery,
operational and platform tests have run in CI on supported targets.
