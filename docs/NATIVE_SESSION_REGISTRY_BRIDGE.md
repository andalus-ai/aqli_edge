# Native Session Registry Bridge

## Purpose

The C bridge composes the Rust registry FFI into a reusable lifecycle protocol
for native backend adapters. It is intentionally separate from
`aqli_edge_runtime.c` until the existing runtime slot table and every public
entry point are migrated together.

## Lifecycle protocol

- **Open:** reserve an unpublished Rust handle; prepare backend-owned resources;
  cancel the reservation if preparation fails; publish only after preparation
  succeeds. The public handle is zeroed on every failure.
- **Execute:** acquire a lease before invoking backend code, execute under the
  per-session operation mutex, then release the lease on every normal return.
- **Close:** stop admission and drain leases before invoking backend destruction.
  A failed destroy leaves the backend slot quarantined; it must not be reused
  automatically.

The bridge owns only the Rust registry. Backend resources and their slot
storage remain owned by the adapter that supplies the callbacks.

## Callback contract

Callbacks are synchronous and must not re-enter the same session or
synchronously close it. Prepare must clean up its own partial allocations when
it returns failure. Rollback is used only when preparation succeeded but
publication failed. Destroy runs after the Rust handle has been closed and
drained; if it fails, the handle cannot be reopened.

The caller must stop and join all bridge users before destroying the bridge.
A bridge must not be destroyed while handles remain active.

## ACID mapping

- **Atomicity:** prepare precedes publication; failed preparation cancels its
  reservation. No handle escapes before backend setup succeeds.
- **Consistency:** the Rust registry enforces bounded capacity, generation
  checks, state transitions, and lease accounting. The C adapter retains
  backend-specific invariants.
- **Isolation:** leases gate lifetime; the Rust operation mutex serializes
  mutations per session. Independent sessions have independent operation
  locks. Shared caches remain separately synchronized.
- **Durability:** live sessions remain ephemeral. Model artifacts and persistent
  application data are outside this bridge's ownership.

## Verification boundary

The C test exercises the bridge against the Rust static library. It does not
integrate the bridge into the production runtime, prove LiteRT/ONNX backend
reentrancy, or establish Android/iOS runtime thread safety. Those remain
separate rollout gates.
