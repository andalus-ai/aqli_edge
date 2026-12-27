# Native Runtime Shared-State Audit

## Status

Source audit of `native/src/aqli_edge_runtime.c` on the main branch.
This is an implementation inventory, not a thread-safety certification.
The production runtime must continue to be treated as externally serialized
until the integration and verification gates in
[NATIVE_SESSION_CONCURRENCY.md](NATIVE_SESSION_CONCURRENCY.md) are met.

## Confirmed shared state

| State | Scope | Audit finding | Required treatment |
|---|---|---|---|
| `open_models[32]` | Process-wide session table | Slot metadata and backend-context pointers are shared mutable state. The current source has no registry admission/lease protocol around the table. | Replace lifecycle ownership with the Rust registry; protect C slot publication/removal with a short metadata lock. |
| `model_inspection_cache` | Process-wide, single-entry cache | Cache key, snapshots, and inspection payload are shared. It is distinct from the tokenizer/text-file cache lock. | Give it explicit synchronization and define copy/borrow lifetime; do not return pointers into mutable cache storage without pinning. |
| `text_file_cache[8]` | Process-wide content cache | Has a dedicated lock path on non-Windows builds. The current Windows lock helpers are no-ops, so this cache is not synchronized there. | Introduce a real platform synchronization primitive on every supported target; retain ref-count/pin rules for content. |
| Token-ID and token-text lookup caches | Process-wide | Their metadata and counters use the text-file cache lock path. | Keep metadata operations under the shared cache lock and verify all content pointers remain pinned for lookup lifetime. |
| Tokenizer index cache | Process-wide | Shares the cache lock path for selected metadata operations; index construction and destruction require a complete call-path audit. | Verify build/evict/invalidate lifetime and avoid holding the cache lock during expensive parsing. |
| Cache metrics and LRU ticks | Process-wide | Counters and timestamps are mutable state; their safety depends on every read/write using the same lock. | Audit every metrics snapshot and mutation, including diagnostics paths. |
| LiteRT library-path override / loader state | Process-wide configuration | Configuration and dynamic-library loading can overlap with model initialization unless callers serialize them. | Freeze configuration before first open or add an explicit configuration state machine and synchronization. |
| `last_error` | Per calling thread | Uses C11 thread-local storage. This isolates diagnostic text but does not synchronize runtime state. | Preserve thread-local diagnostics; document pointer lifetime and copy-before-next-call semantics. |

## Lock and lifetime observations

- The existing text-file cache lock is implemented with a C11
  `atomic_flag` on non-Windows targets. Its Windows implementation currently
  performs no locking. A lock abstraction must be correct on Android, iOS,
  Windows host builds, and supported desktop test targets.
- Tokenizer lookup caches share that lock path, but this does not make the
  model-inspection cache or session table safe.
- The cache stores pointers to content buffers. Any eviction or invalidation
  must respect active readers; a metadata lock alone is insufficient if a
  caller continues using a pointer after releasing the lock.
- The Rust registry's per-session operation mutex protects only operations
  admitted through a lease and callback. It does not protect process-wide
  caches, global loader configuration, or C slot-table publication.
- Holding a process-wide lock across inference would avoid some races by
  serializing unrelated sessions, but would violate the intended isolation and
  throughput contract. It is not an acceptable substitute for scoped locks.

## Required integration sequence

1. Add a small cross-platform C synchronization abstraction with explicit
   initialization, acquire/release, and failure behavior. Do not use a spin
   loop for potentially long critical sections.
2. Audit and protect every process-wide cache independently. Establish
   ownership/pinning rules before changing eviction or invalidation.
3. Add the Rust registry FFI as a build dependency for supported host,
   Android, and iOS targets, with link tests before changing production APIs.
4. Make open a prepare/publish transaction: reserve registry capacity, prepare
   backend resources privately, publish only after complete success, and roll
   back both sides on every failure.
5. Make warm/inference acquire a lease before reading a C slot and execute
   backend work inside `aqli_edge_registry_with_operation`. The callback must
   not re-enter the same session or synchronously close it.
6. Make close stop admission and drain leases before destroying backend
   resources. Never recycle a C slot while a lease or backend resource remains.
7. Add host stress tests, cache lifetime tests, ThreadSanitizer where
   supported, Android/iOS build checks, and device lifecycle tests.
8. Advertise only the exact concurrency guarantee demonstrated by those tests.

## ACID and failure semantics

- **Atomicity:** backend preparation and registry publication form one logical
  open transaction. Partial setup must be rolled back without exposing a handle.
- **Consistency:** slot, handle generation, cache ownership, and lease invariants
  must hold before and after every public operation.
- **Isolation:** registry admission, per-session execution, and process-wide
  cache synchronization are separate scopes. Independent sessions must not
  share a long-held execution lock.
- **Durability:** live sessions remain ephemeral. Model artifacts and
  application data use separate persistence contracts; this registry does not
  make sessions durable.

## Current caller contract

Until the integration and evidence gates pass, callers must serialize all
native runtime lifecycle and operation calls. Thread-local diagnostics and
individual cache locks do not change this requirement.
