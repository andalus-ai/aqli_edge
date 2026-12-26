# M8.5 — Worker leases, runtime boundary and recovery protocol

## Scope

M8.5 adds the worker-side protocol on top of M8.4's transactional acceptance
and queue admission. It does not add a concrete database or LiteRT/ONNX
interpreter implementation. Runtime adapters remain platform-specific behind
a backend-neutral Dart contract.

## Lease ownership and fencing

A claimed task carries an opaque lease ID, owner ID, task version, expiry and a
strictly increasing fencing token. Every mutation must be conditional on the
current lease generation. Owner identity alone is insufficient: a paused
worker may resume after its lease expired and another worker claimed the task.

The store must atomically:
- claim an eligible queued task and issue the next fencing token;
- reject claims while a non-expired lease exists;
- permit reclaim only after expiry or explicit safe release;
- renew only the current, unexpired generation;
- reject stale checkpoint, completion, failure and cancellation writes.

Fencing tokens must be monotonically increasing per task and never reused,
including after process restart or database restore. A lease ID is not a
substitute for a fencing token.

## Runtime/session boundary

`AqliEdgeExecutionRuntime` is backend-neutral. A LiteRT or ONNX adapter owns
its native interpreter/session, thread-affinity rules, tensor buffers and
native resource disposal. The worker never persists native pointers or
platform handles.

An adapter must:
- honor the immutable plan and its selected backend/model;
- avoid network fallback when the plan requires offline execution;
- check cancellation between native calls/stages;
- heartbeat during long work, before the lease expires;
- dispose session and temporary buffers in `finally`/native RAII paths;
- report stable, non-sensitive error codes rather than leaking payload data.

If a native call cannot be interrupted, cancellation is cooperative and takes
effect at the next safe boundary. The worker must not pretend it can preempt
an in-flight native call.

## Checkpoint and recovery semantics

Checkpoints are durable, monotonically sequenced stage progress records.
Checkpoint references must identify durable, app-managed artifacts—not
process-local memory or temporary paths. A restarted worker may resume only
from a checkpoint explicitly declared resumable by that backend/stage.
Otherwise it must restart the stage from its durable input.

A crash can occur after native execution but before terminal commit. The task
may therefore execute more than once. Runtime operations must be replay-safe,
or the application must use idempotent/compensatable effects. This protocol
does not claim exactly-once inference.

## Atomic terminal mutation

`completeAtomically`, `failAtomically` and `cancelAtomically` must each
verify the lease fence and atomically:
1. append the terminal task transition and event;
2. release the M8.4 resource reservation exactly once;
3. persist output/error metadata and terminal timestamp;
4. append the corresponding transactional outbox event;
5. invalidate the worker lease.

If the lease is stale, none of these writes may occur. Resource release must
be idempotent and protected by a unique reservation/terminal transition key.

Cancellation is a durable request from the control plane. A worker observes it
at safe points, then performs the same fenced terminal transaction. A
cancellation request racing with completion must be resolved by a single
conditional terminal transition; whichever wins is authoritative.

## Outbox and reconciliation

Outbox dispatch remains at-least-once. Consumers deduplicate using stable event
IDs. A reconciliation process should periodically detect:
- expired leases on nonterminal tasks;
- reservations attached to terminal tasks;
- queued tasks with missing reservations;
- reservations whose owning task no longer exists;
- checkpoint sequence gaps or corrupt checkpoint references;
- undelivered outbox records.

Reconciliation must use the same transactional store boundary or explicit
idempotent repair commands. It must never release resources based only on a
stale in-memory worker view.

## ACID boundary

The store port is intentionally strict. Task state, lease generation,
reservation release, checkpoint metadata and outbox changes must share the
required local transaction. If the implementation uses separate stores, it
must implement a durable lease/reservation protocol with fencing and
reconciliation; sequential best-effort writes are not ACID.

## Rust boundary

Do not move orchestration or lease ownership into Rust by default. LiteRT/ONNX
native adapters may use Rust/C bindings where supported and justified by
measured safety/performance needs. The lease and durable transaction owner
should remain singular and explicit across FFI boundaries.
