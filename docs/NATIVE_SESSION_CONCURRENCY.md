# Native Session Concurrency and Lifecycle Contract

## Status

Design contract for the native runtime's next concurrency implementation.
This document does not claim that the current runtime is thread-safe.

The runtime is an in-process mobile/edge inference component. Session state is
ephemeral; model files and application configuration are external resources.
The ACID properties below apply to lifecycle transitions and shared runtime
state, not as database durability guarantees.

## Goals

- Permit independent model sessions to make progress concurrently.
- Prevent use-after-free when close races with warm-up or inference.
- Serialize operations that mutate one backend execution context unless that
  backend explicitly advertises safe concurrent execution.
- Keep callbacks outside registry-wide critical sections.
- Keep platform synchronization behind a small, reusable internal abstraction.
- Preserve bounded resource usage and deterministic failure behavior.
- Keep LiteRT and ONNX adapters independent of the session-registry mechanism.

## Non-goals

- Persisting live sessions across process death.
- Making arbitrary backend objects concurrently callable.
- Holding a global lock for the duration of inference.
- Treating successful open or warm-up as proof of runnable inference.
- Introducing cloud fallback or server-side execution.

## ACID interpretation

### Atomicity

Open is a prepare-and-publish transaction:

1. Validate arguments and backend/format support.
2. Reserve an unpublished slot and unique handle.
3. Initialize slot-owned metadata and synchronization resources.
4. Publish the handle only after initialization succeeds.

Any failure before publication releases all reservations and resources. The
caller must never receive a handle for a partially initialized session.

Close is a state transition, not an immediate memory clear:

1. Atomically change ACTIVE to CLOSING so new leases are rejected.
2. Wait for already admitted operations to release their leases.
3. Destroy backend resources exactly once.
4. Clear slot metadata and publish the slot as FREE.

A failed close must not silently make a still-live slot reusable.

### Consistency

The registry must preserve these invariants:

- A handle identifies at most one published session.
- A FREE slot owns no backend resources and has no active leases.
- An ACTIVE slot has a non-zero handle and fully initialized synchronization
  primitives.
- A CLOSING slot rejects new operations and cannot be allocated.
- The active lease count never underflows.
- Backend resources are destroyed once, after the final lease is released.
- Slot reuse cannot make an old handle valid again (generation-bearing handles
  or an equivalent non-reuse guarantee).

Transitions and invariants must be checked in debug/test builds.

### Isolation

There are distinct synchronization scopes:

1. Registry synchronization protects slot lookup, reservation, publication,
   state transitions, and lease accounting.
2. Per-session operation synchronization protects mutable backend execution
   contexts. The default policy is serialized operations per session.
3. Shared-cache synchronization protects cache metadata and cache-owned memory.
   Cache locks must not be held while invoking backend code or user callbacks.

Independent sessions must not be serialized behind a lock held throughout model
execution. A backend may opt into concurrent operations only through an
explicit capability contract and backend-specific tests.

### Durability and recovery

A live model session is intentionally not durable. Process termination releases
the process address space; callers must reopen sessions after restart. The
runtime must not claim that handles survive process death. Persistent model
artifacts, application configuration, and user data written by an operation
have separate storage and transaction contracts and are not owned by this
registry.

## Proposed internal architecture

### Session registry

A private, reusable native component owns a fixed-capacity registry and
provides operations conceptually equivalent to:

- reserve and publish a new session;
- acquire an operation lease by handle;
- release a lease;
- begin close (reject new leases);
- wait for outstanding leases;
- finalize close and release the slot.

The registry owns lifecycle state and lease accounting. It does not know about
LiteRT, ONNX, tokenizers, audio, vision, or model file formats.

### Backend session

Each published runtime slot owns its backend-specific resources. The backend
adapter remains responsible for creation, warm-up, invocation, cancellation
(if supported), and destruction. The registry controls *when* those methods
may run, not *how* they work.

Default same-session policy: one mutating operation at a time. A future backend
can expose a stronger concurrency capability only with evidence that its
execution context, buffers, delegates, and callbacks support it.

### Shared caches

Inspection and tokenizer caches are process-wide shared resources, not
session-owned state. They require their own synchronization and memory-lifetime
contracts. Cache entries must not retain pointers into evictable content unless
the referenced content is pinned for the full use interval.

The existing text-file cache lock does not establish that every cache, metric,
inspection object, or backend-library configuration path is safe. Audit each
shared mutable structure independently.

### Callback and lock discipline

- Never call user callbacks while holding the registry lock.
- Never call user callbacks while holding a shared-cache lock.
- Do not destroy backend resources while a callback or operation lease remains
  active.
- Define same-handle callback re-entrancy explicitly. Until a non-deadlocking
  contract is implemented, callbacks must not synchronously close or start a
  second operation on the same session.
- Avoid lock-order cycles. Document permitted lock order next to the
  synchronization abstraction and test it under stress.

## Error and cancellation semantics

- Invalid, stale, closing, or exhausted handles return deterministic errors.
- Close waits for active work by default; it must not free resources underneath
  a running backend call.
- Bounded close/cancellation APIs may be added only when backend cancellation
  is real and its completion semantics are defined. A timeout must not imply
  that resources are safe to destroy.
- Error diagnostics are per calling thread; callers must copy diagnostic text
  before making another runtime call on the same thread.

## Required verification before advertising thread safety

1. Registry unit tests for reserve/publish rollback, capacity exhaustion,
   duplicate opens, stale handles, generation reuse, lease accounting, and
   close waiting for outstanding leases.
2. Multithreaded stress tests for independent sessions and repeated open/use/
   close cycles.
3. Same-session tests proving the selected serialization policy.
4. Close-versus-inference tests proving resources remain alive until release.
5. Callback tests for re-entrancy rules and absence of registry-lock deadlocks.
6. Cache tests covering concurrent lookup, insertion, eviction, invalidation,
   and content lifetime.
7. ThreadSanitizer runs on supported host builds where available.
8. Android and iOS builds and device-level lifecycle stress tests.
9. Backend-specific evidence for any concurrency capability beyond serialized
   same-session operations.
10. Real local-model inference tests remain separate from mock/bridge lifecycle
    tests.

## Rollout gates

- **Gate A — registry primitive:** reusable synchronization and lease component
  with deterministic unit tests; no runtime thread-safety claim yet.
- **Gate B — runtime integration:** open, warm, inference, and close use the
  registry protocol; cache audit is complete.
- **Gate C — evidence:** stress, sanitizer, Android, iOS, and backend-specific
  tests pass. Only then document the supported concurrency contract publicly.

Until Gate C, callers must serialize runtime lifecycle and operation calls.
