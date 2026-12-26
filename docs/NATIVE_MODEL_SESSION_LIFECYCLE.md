# Native model session lifecycle

The native runtime uses a bounded table of 32 open model sessions. Every
successful `aqli_edge_runtime_open_model` call owns an independent
session handle, including when callers open the same format/model path more
than once.

## Ownership contract

- A successful open returns a non-zero handle owned by that caller.
- Opening the same model path again returns a distinct handle; it must not
  overwrite or invalidate an existing session.
- Each handle must be closed exactly once by its owner.
- Closing one handle must not release another handle's runtime resources.
- A closed handle is invalid. Operations and repeated close attempts on it
  return `AQLI_EDGE_ERROR_INVALID_ARGUMENT`.
- The 33rd simultaneous open is rejected. It must never overwrite an active
  session.
- Closing a session releases its slot for a later open.

## Test

`aqli_edge_runtime_session_lifecycle_test` verifies duplicate
opens, handle independence after closing a sibling session, invalidated-handle
behavior, fixed-capacity rejection, and slot reuse. It uses `memory://`
models intentionally: this is a resource-ownership contract test, not a real
inference test. Real LiteRT inference remains covered by the separate opt-in
integration test documented in `LITERT_REAL_INFERENCE_VERIFICATION.md`.

Run it with:

```bash
cmake -S native -B build/native
cmake --build build/native --parallel
ctest --test-dir build/native --output-on-failure
```

See [Native session concurrency](NATIVE_SESSION_CONCURRENCY.md) for the
ACID-aware lifecycle model, synchronization scopes, callback rules, and
verification gates.

## Concurrency boundary

The runtime's last-error diagnostic buffer is thread-local, so one caller's
`aqli_edge_runtime_last_error()` text is not overwritten by another thread.
This is only diagnostic isolation; it is not a session-safety guarantee.

The session table, slot fields, LiteRT decode context, and several inspection
caches still contain shared mutable state. This release therefore does **not**
claim thread-safe concurrent open/close, concurrent operations on one handle,
or close racing with inference. Callers should serialize runtime lifecycle and
operation calls until the per-session lease/close protocol and cross-platform
stress tests land. The next concurrency change must protect registry lookup and
slot lifetime, reject or wait for close while a session is leased, and define
callback re-entrancy without holding a global lock across user callbacks.
