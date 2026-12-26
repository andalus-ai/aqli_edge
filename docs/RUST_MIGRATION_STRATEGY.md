# Rust Migration Strategy

## Decision

AQLI Edge may adopt Rust incrementally for portable, performance-sensitive components. This is not a rewrite of the Flutter plugin or a replacement of Android/iOS platform APIs. Each migration must be justified by measurable safety, memory, concurrency, portability or performance benefits.

AQLI Edge remains self-contained and mobile/edge-focused. It does not depend on the server-oriented aqli project at runtime.

## Runtime ownership

| Concern | Preferred owner | Rationale |
| --- | --- | --- |
| Flutter-facing public API and app integration | Dart | Native Flutter ergonomics and stable package surface |
| OS permissions, audio focus/session category, device routing and lifecycle | Kotlin / Swift | These are platform-owned capabilities |
| Portable PCM contracts, bounded queues, frame validation and stream primitives | Rust candidate | Memory safety, deterministic bounds and reusable cross-platform behavior |
| DSP kernels and portable audio transforms | Rust candidate | Performance-sensitive, testable without platform dependencies |
| LiteRT / ONNX execution | Existing backend adapters | Keep official runtimes and platform-specific execution providers |
| Backend selection, model lifecycle policy and app-level orchestration | Dart initially | Avoid premature FFI complexity |
| Android/iOS bridge | Kotlin / Swift + narrow C ABI | Platform boundary and explicit ownership transfer |

## Migration sequence

### R0 — Establish boundaries (now)

- Keep Dart contracts as the public API while they are still evolving.
- Keep OS permission and device operations in Kotlin/Swift.
- Define byte ownership, maximum frame sizes, queue limits, cancellation completion and error mapping before moving implementation across FFI.
- Record baseline latency, allocation rate, memory ceiling, CPU use and battery behavior for representative devices.
- Do not introduce a Rust dependency merely to translate data structures.

### R1 — Portable audio primitives (first Rust candidate)

After M4.1 contracts and bounded-buffer semantics are stable, evaluate moving only the portable bounded PCM queue and frame validation into a Rust crate. The Rust component must not open microphones or call Android/iOS APIs.

Required properties:

- Fixed-capacity queue with an explicit overflow policy.
- No unbounded allocation on the audio producer path.
- Explicit producer/consumer ownership and well-defined shutdown behavior.
- Sequence and monotonic timestamp validation.
- No frame is visible after close/cancel has completed.
- Deterministic tests for wraparound, full/empty transitions, overflow, cancellation races and producer/consumer concurrency.
- A narrow, versioned C ABI with opaque handles; never expose Rust-owned pointers or Rust types to Dart/Kotlin/Swift.
- Every FFI call validates null pointers, lengths, alignment and state.
- No panic may unwind across the ABI; convert failures to stable error codes.
- Explicit buffer ownership: copy into Rust-owned storage or use a documented borrow valid only for the duration of the call. Never retain a borrowed pointer from a Dart/Kotlin/Swift buffer.

### R2 — Portable DSP (evidence-driven)

Move only reusable kernels such as resampling, channel conversion, windowing or feature extraction when profiling demonstrates a meaningful benefit. Keep hardware audio capture and output native. Compare output against a trusted reference implementation and require numerical tolerance tests, golden fixtures, fuzz/property tests and device benchmarks.

### R3 — Shared runtime utilities (selective)

Consider Rust for portable scheduling, bounded message transport or pre/post-processing only when it removes duplicated logic across Android and iOS. Do not migrate platform glue, model file access or backend-specific execution just for language consistency.

## FFI and ABI policy

- Prefer a small C ABI (extern C) over exposing Rust implementation details. Use opaque handles and explicit create/operate/close functions.
- Version the ABI and expose a runtime ABI version query.
- Define thread-safety for every handle and function.
- Define whether each call may block; audio callbacks must never block on allocation, disk, logging or model execution.
- Use fixed-width integer types at the ABI boundary.
- Pass byte buffers as pointer + length with an explicit lifetime contract.
- Map Rust errors to stable AQLI Edge error codes; diagnostics must not contain audio payloads or sensitive paths.
- Make close idempotent and ensure no callback can outlive its owner.
- Keep a pure Rust host-test target so most correctness tests run without Android/iOS hardware.

## Build and packaging policy

- Introduce a dedicated Rust workspace/crate under native/rust/ only when R1 is approved for implementation.
- Pin the Rust toolchain and dependencies; keep the initial dependency graph minimal and auditable.
- Build Android targets for supported ABIs and iOS device/simulator targets through reproducible scripts and CI. Do not check generated build output into source control.
- Package static or shared libraries through the existing Flutter plugin build pipeline; do not add a second independent packaging mechanism.
- Preserve the existing C runtime and LiteRT/ONNX integrations during migration. Replace a component only after parity and rollback criteria pass.
- Publish SBOM/license information and verify release artifacts for each supported ABI.

## Acceptance gate for each migrated component

A component may move to Rust only when all are true:

1. Its behavior and ownership contract are stable.
2. A Dart/native reference implementation or golden test suite exists.
3. Rust host tests cover normal, boundary, failure and concurrency behavior.
4. Fuzz/property tests cover untrusted lengths and state transitions.
5. Benchmarks show a justified benefit or a material safety/reliability gain.
6. Android and iOS builds package the correct ABI artifacts.
7. FFI lifecycle, cancellation and memory ownership tests pass under stress.
8. Offline operation is verified; no network dependency is introduced.
9. The old implementation can be removed without changing the public Dart API, or an explicit compatibility window is documented.

## Explicit non-goals

- No whole-project Dart-to-Rust rewrite.
- No Rust replacement for Android AudioRecord or iOS AVAudioEngine.
- No custom inference engine replacing LiteRT or ONNX Runtime.
- No GGUF or safetensors runtime expansion as part of this migration.
- No new generic plugin/extension framework solely to host Rust modules.

## Immediate next decision

Do not start the Rust crate before the M4.1 audio queue and cancellation contracts are enforceable and tested. The first candidate is the bounded PCM queue, not microphone capture, the Flutter API or model inference.
