# M8.4 — Transactional Execution Coordinator

## Scope

M8.4 establishes durable acceptance and resource-backed queue admission for
offline-first mobile/edge tasks. It builds on M8.1 domain contracts, M8.2
capability resolution and M8.3 advisory scheduling.

It does **not** load models, initialize LiteRT/ONNX, open native sessions, run
inference, or claim exactly-once execution.

## Two atomic operations

### Durable acceptance

The coordinator requires a stable task ID, scoped idempotency key, SHA-256
request fingerprint, and unique accepted-event ID. The fingerprint must be
computed from a canonical representation containing every execution-relevant
request field.

The adapter's `acceptAtomically` operation commits these together in one local
ACID transaction:

1. Task row in `accepted` state.
2. Unique idempotency record keyed by (scope, key), storing the fingerprint and
   original task/result reference.
3. `accepted` event in the transactional outbox.

A repeated key with the same fingerprint returns the original result. A
different fingerprint is an idempotency conflict. A database unique
constraint—not a Dart read-then-write check—must arbitrate concurrent calls.
Commit must be durable before successful acceptance is returned.

### Queue admission and resource reservation

M8.3's `admitted` result is advisory, not a reservation. Before a task becomes
`queued`, `queueAtomically` must, in one transaction:

1. Compare the task version (optimistic concurrency).
2. Validate the expected capacity snapshot against the live resource ledger.
3. Reserve peak working memory, CPU slots, backend sessions and optional
   accelerator slot.
4. Persist the immutable execution plan and reservation identifier.
5. Append legal lifecycle transitions (`accepted → validated → planned → queued`).
6. Append the queued event to the transactional outbox.

A stale snapshot or unavailable resource must leave task state, reservation
counters and outbox unchanged. A reservation is a durable admission claim, not
proof that the native runtime initialized; the worker revalidates before use.

## Adapter requirements

This is a storage port, not an in-memory implementation or assumed SQLite
implementation. A production adapter must document and test:

- one transactional database boundary for task, idempotency, reservation
  ledger and outbox writes;
- unique constraints for scoped idempotency keys and event IDs;
- atomic conditional updates for task version and resource counters;
- rollback behavior at every failure point;
- durable commit semantics for the target platform;
- migration/versioning and corruption recovery;
- serialized access across isolates/processes as required by the database.

If resource counters live in a different store from task/outbox state, this
ACID contract cannot be met by a local transaction alone. Do not fake
cross-store atomicity with sequential writes. Introduce durable reservation
leases, fencing tokens and reconciliation before claiming that design safe.

## Fingerprinting

The coordinator validates the digest format but does not invent a canonical
serializer or compute the digest. The application integration must provide a
versioned canonicalization policy and SHA-256 implementation. Include payload
identity/digest, operation, input contract, constraints, transaction policy
and execution-relevant metadata. Exclude ephemeral timestamps and transport
fields. A key reused with a different fingerprint is a conflict, not a retry.

## Failure semantics

- Store unavailable: fail closed; do not return durable acceptance.
- Same scoped key + same fingerprint: replay the original task handle.
- Same scoped key + different fingerprint: idempotency conflict.
- Stale task version, capacity snapshot or insufficient resources: no partial
  task, reservation or outbox mutation.
- Outbox publication is asynchronous and at-least-once; consumers deduplicate
  by event ID.
- No exactly-once inference or event delivery is claimed.

## Consistency policy

The coordinator rejects `AqliEdgeConsistencyMode.atomic`: atomic multi-stage
side-effect execution is not implemented. Durable acceptance is distinct from
an atomic inference pipeline. Compensatable execution still needs the declared
compensation contracts and a later worker lifecycle layer.

## Rust boundary

No Rust port is introduced. Use the most reliable supported local storage
adapter first. Move measured hot paths behind a versioned FFI only when
profiling proves a benefit; keep transaction ownership under one component.
