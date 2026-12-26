# Rust migration: native session registry

## Decision

Introduce Rust incrementally at a backend-neutral ownership boundary. The first
Rust-owned component is `rust/session_registry`; it has no LiteRT, LiteRT-LM,
ONNX Runtime, Flutter, JNI, or Objective-C dependency.

The current native C ABI and backend adapters remain in C during this phase.
This crate is not yet linked into the production runtime and does not make the
existing C session table thread-safe. A later integration step will add a
narrow C ABI only after the registry contract, panic boundary, handle encoding,
and Android/iOS toolchains are verified.

## Why Rust here

The registry needs bounded ownership, generation-safe handles, operation
leases, close/drain semantics, and per-session operation serialization.
Rust's ownership and synchronization types express these invariants directly.
Keeping it backend-neutral avoids coupling lifecycle policy to LiteRT or ONNX.

## Migration sequence

1. **Registry crate (this change):** isolated Rust implementation and unit
   tests for reservation rollback, capacity, stale handles, leases, close
   draining, and per-session isolation.
2. **FFI boundary:** implemented as an isolated static-library crate with
   opaque context/reservation/lease pointers, fixed-width status codes, panic
   containment, and a documented ownership contract. C consumers must still
   be compiled and Android/iOS linking verified before runtime adoption.
3. **C runtime adoption:** replace only slot lookup/lifecycle coordination.
   Keep existing C backend adapters and callback ABI until separately audited.
4. **Cache ownership:** migrate shared caches one at a time only after each
   cache has a lifetime and synchronization contract.
5. **Backend adapters:** evaluate Rust wrappers only where they improve safety
   without duplicating upstream LiteRT/ONNX APIs or weakening platform support.

## ACID and reliability

- **Atomicity:** a reservation is unpublished; dropping it rolls back. Publish
  changes the slot to ACTIVE only after caller-side preparation succeeds.
- **Consistency:** fixed capacity, nonzero generation handles, explicit states,
  and lease accounting prevent stale handles from identifying reused slots.
- **Isolation:** registry metadata is synchronized separately from each
  session's operation mutex. Independent sessions do not share that mutex.
- **Durability:** live sessions remain ephemeral. Persisted models/configuration
  remain outside the registry and need their own storage contracts.

Close first transitions ACTIVE to CLOSING, rejects new leases, waits for all
existing leases, and only then frees the registry slot. It has no timeout
because a timeout must never be interpreted as permission to destroy resources
still in use.

## Validation

Run:

```sh
cargo test --manifest-path rust/session_registry/Cargo.toml
cargo clippy --manifest-path rust/session_registry/Cargo.toml --all-targets -- -D warnings
```

This validates the isolated Rust component only. It does not establish
production runtime concurrency, backend thread-safety, Android/iOS linking, or
real local-model inference. Those remain explicit integration gates.
