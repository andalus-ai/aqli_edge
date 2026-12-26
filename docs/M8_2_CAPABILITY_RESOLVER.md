# M8.2 — Capability Resolver

## Scope

M8.2 turns the existing capability manifest and model registry into deterministic, explainable operation candidates. It is a planning/readiness component only.

The resolver is pure: it does not probe hardware, open model files, initialize LiteRT/ONNX Runtime, allocate sessions, access the network, or mutate state. Callers supply a versioned device/capability snapshot, including target platform/ABI and locally installed model identifiers.

## Readiness is not one boolean

Each candidate preserves distinct facts:

- **Declared** — the model registry declares the requested operation.
- **Installed** — the caller's local inventory says the model is installed.
- **Available** — the matching backend is both linked and packaged.
- **Compatible** — manifest target platform and ABI match the supplied device.
- **Runnable** — all execution prerequisites are true, including installation when the request requires it.
- **Verified** — runnable plus verified operation and backend evidence.
- **Offline-capable** — runnable plus the operation's explicit offline evidence.

The request can independently require installation, verification, and offline execution. Offline is required by default. A candidate can be runnable but ineligible for a request that requires stronger evidence.

## Determinism and stale snapshots

Candidate ordering is stable by model identifier. Resolution returns the snapshot identifier used. Callers that planned against a prior snapshot pass expectedSnapshotId; a mismatch throws rather than silently using stale readiness. Snapshot identifiers are supplied by the owner of the device inventory and must change whenever relevant capability, target, backend, or installation facts change.

## Security and reliability boundaries

- No automatic network/cloud fallback exists.
- Unknown operations and missing model registrations fail closed.
- A manifest declaration never implies installation or runtime verification.
- A resolver result is advisory; the execution coordinator must revalidate snapshot freshness and acquire backend/model resources before execution.
- This layer does not provide ACID durability or reserve resources. M8.3/M8.4 own resource planning and transactional task lifecycle persistence.
- No exactly-once guarantee is inferred from deterministic resolution.

## Rust migration seam

The input/output types are value-oriented and backend-neutral. The resolver algorithm is a suitable later Rust extraction candidate if profiling or cross-platform parity justifies it. Keep the Dart API as the stable facade; do not duplicate the algorithm in Rust before there is a measured need and a versioned FFI contract.
