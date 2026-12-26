# Rust session registry C ABI

## Scope

The ABI in `native/include/aqli_edge_session_registry_ffi.h` is an opt-in
interoperability boundary for the isolated Rust registry. It is not yet linked
into `aqli_edge_runtime`, does not replace the C runtime's 32-slot table, and
does not make backend adapters or shared C caches thread-safe.

The static library is built from `rust/session_registry_ffi`. It depends only
on the backend-neutral `rust/session_registry` crate; it has no LiteRT,
LiteRT-LM, ONNX, Flutter, JNI, or Objective-C dependency.

## Ownership protocol

1. Create one opaque registry context with a positive fixed capacity.
2. Reserve before preparing external/backend state. The reservation is
   unpublished and owns rollback: cancel or dropping the token frees its slot.
3. Publish only after caller-side preparation succeeds. Publish consumes the
   reservation token and returns the active generation-bearing handle.
4. Acquire a lease before accessing a session. Hold it for the full duration
   of every operation that uses session-owned resources.
5. Close transitions the handle to CLOSING, rejects new leases, and blocks
   until all existing leases have been released.
6. Destroy the registry only after all threads using the context have stopped
   and joined. Context destruction must never race an API call.

Reservation and lease tokens are opaque allocations returned by Rust. The
caller must pass each token back to its matching consume function exactly
once. Never fabricate, copy, reuse, or free these pointers directly. Handles
are integer values and may be copied; stale generations are rejected.

## ABI and failure rules

- Functions use `extern "C"` and fixed-width integer status/handle values.
- Rust structs, references, strings, slices, and trait objects never cross ABI.
- Null arguments and zero capacity return INVALID_ARGUMENT.
- Capacity exhaustion, stale handles, and closing sessions have distinct
  status codes.
- Every exported function contains Rust panics and returns INTERNAL_PANIC.
  This requires an unwind-enabled Rust build; `panic=abort` cannot be caught.
- An arbitrary invalid non-null pointer cannot be made safe by a C ABI. Only
  pass live pointers produced by this API and consume them exactly once.

The ABI exposes `aqli_edge_registry_with_operation`, which invokes a synchronous
C callback while holding that session's operation mutex. This serializes mutable
operations for one session while allowing independent sessions to proceed in
parallel. The callback must not re-enter the same lock or synchronously close
its own session; keep the lease alive until it returns. This does not synchronize
global C caches or the native runtime's slot table.

## Validation

Run:

```sh
cargo test --manifest-path rust/session_registry_ffi/Cargo.toml
cargo clippy --manifest-path rust/session_registry_ffi/Cargo.toml --all-targets -- -D warnings
cargo build --manifest-path rust/session_registry_ffi/Cargo.toml --release
```

The workflow validates the Rust ABI wrapper and compiles/runs a standalone C
consumer against the host static library. Android/iOS static-library linking
remains a separate gate before production integration. No CMake or Flutter
target links this library yet.
