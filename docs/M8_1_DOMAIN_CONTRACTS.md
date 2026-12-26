# M8.1 — Orchestration domain contracts

## Scope

M8.1 establishes backend-neutral, immutable Dart domain types and a pure
pipeline validator. It does not execute models, persist tasks, schedule work,
or claim ACID guarantees. Native sessions and backend-specific tensor objects
must remain behind later adapter interfaces.

## Domain boundaries

- **Identifiers:** validated task, stage, operation, contract and model IDs.
- **Payload references:** opaque app-managed handles with media type, length
  and optional SHA-256; no host absolute paths or large payload copies in maps.
- **Task request:** operation, typed input contract, constraints, transaction
  policy and bounded scalar metadata.
- **Pipeline:** immutable stage/edge collections and explicit entry/output.
- **Execution:** immutable plan, stage selections, resource estimates, task
  handle, status and lifecycle events.
- **Errors:** stable error codes with task/stage context and retryability.
- **Cancellation:** monotonic, cooperative and idempotent.
- **Lifecycle:** a pure state machine defines legal forward transitions and terminal states; persistence must enforce transitions atomically.
- **Validation:** deterministic DAG, endpoint, reachability and contract checks.

Collections are defensively copied. Domain objects do not retain caller-owned
mutable maps, lists or sets.

## ACID semantics and honest guarantees

ACID is a property of a persistence/transaction boundary, not of model
inference. AQLI Edge must not label a multi-stage inference pipeline
"transactional" merely because it has a task ID or can cancel a future.

### Atomicity

- M8.1 does not implement atomic execution or durable rollback.
- Requests that require atomic pipeline execution fail closed in validation.
- Atomicity may only be advertised for a future adapter/store combination
  that can prove a real commit/rollback boundary for every participating
  operation.
- Cancellation is not rollback: completed inference stages may have consumed
  resources and produced local artifacts even when a later stage fails.

### Consistency

- Stage edges must connect identical declared output/input contract IDs.
- The pipeline input contract must match the entry stage.
- The graph must be acyclic; every declared stage must be reachable from entry;
  the selected output must be reachable and terminal.
- Runtime-specific tensor shape, tokenizer, sampling, audio and image
  constraints are resolved by capability/model adapters in later milestones.

### Isolation

- Domain contracts expose no shared mutable native interpreter or tensor.
- M8.4 must define session leases, per-session serialization where required,
  bounded concurrency, and isolation of per-task buffers/state.
- A backend that is not safe for concurrent use must declare that constraint;
  the scheduler must not infer thread safety.

### Durability

- M8.1 does not persist task acceptance, task state, event sequence or results.
- `requireDurableAcceptance` is an explicit request constraint, not a current
  guarantee. The future coordinator must reject it unless a durable local task
  store has committed the acceptance record before returning a handle.
- Durable acceptance requires atomic task/idempotency-record persistence and
  recoverable state transitions; in-memory queues are not durable.
- Local persistence must use an explicit transaction and crash-recovery design.
  Model artifacts and task records have separate lifecycle/retention policies.

## Side effects, retries and idempotency

Inference stages should be pure with respect to application-visible external
systems. Function calling produces a typed proposal/result; the application
decides whether and how to execute a tool. AQLI Edge must not silently execute
external side effects as part of model generation.

For any future stage that does perform a side effect:

1. Mark `hasExternalSideEffects`.
2. Require an idempotency key and explicit idempotency scope (the caller's
   application/tenant boundary); the operation and task identity complete the
   deduplication namespace.
3. Persist intent and outcome through a transactional outbox/inbox or equivalent
   local journal before claiming durable completion.
4. Use an explicit compensation operation when compensatable execution is
   requested; compensation is a saga, not atomic rollback.
5. Never blindly retry a non-idempotent action after an ambiguous timeout.
6. Expose at-least-once delivery and deduplication semantics honestly; do not
   claim exactly-once execution across process crashes or external systems.

The M8.1 validator requires both a compensation operation and scoped
idempotency for required stages marked as externally side-effecting. It does
not execute compensation.

## Pipeline validation rules

A valid pipeline must have:
- unique stage IDs and unique directed edges;
- existing entry and output stages;
- no dangling edges or cycles;
- edge output/input contracts matching each other and the adjacent stages;
- entry input contract matching the pipeline's payload contract;
- every stage reachable from entry;
- output reachable from entry and with no outgoing edges.

Optional stages are still part of the declared graph and must be reachable.
Optionality governs failure policy, not whether a stage may be silently orphaned.

## Limits and versioning

- Maximum 256 stages per pipeline in the initial domain contract.
- Metadata and stage configuration accept scalar values only; payloads belong
  in payload references, not unbounded nested maps.
- IDs are stable opaque tokens, not paths.
- Public types are exported from `aqli_edge_orchestration.dart`.
- Additive evolution should preserve serialized enum names and error codes.
  Breaking contract changes require an explicit schema/API version decision.

## Acceptance coverage

The M8.1 tests cover legal and illegal task-state transitions, terminal-state
reopening, valid DAGs, duplicate stages, contract mismatch, cycles,
unreachable stages, atomic-mode fail-closed behavior, compensation requirements,
typed validation errors, defensive copying, cancellation idempotency, event
validation and payload digest validation.
