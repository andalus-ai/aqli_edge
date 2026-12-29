# AQLI Edge — Agent Entry Point

This is the concise repository policy index. Keep detailed architecture in docs.

## Before changes
1. Read `docs/PROJECT_BOUNDARY.md` and the relevant architecture document.
2. Consult [Module Catalog](docs/MODULE_CATALOG.md) before adding or moving a module/API.
3. Inspect existing code and tests; extend existing abstractions rather than duplicating registries, schedulers, serializers, lifecycle managers or backend wrappers.
4. Place code in its owning layer: domain, application, infrastructure/platform or public API.

## Invariants
- AQLI Edge is an independent offline-first Flutter/native runtime; do not couple it to the server/JVM-oriented `aqli` repository.
- Keep domain contracts backend-neutral. LiteRT and ONNX are explicit adapters; never silently fall back to network inference.
- LiteRT and ONNX are priority formats. GGUF and Safetensors require an explicit architecture decision.
- Preserve mobile constraints: bounded memory, explicit native ownership, cooperative cancellation, offline behavior and restart recovery.
- Durable task state, idempotency, reservations, leases, checkpoints and outbox records require explicit ACID and migration semantics. Sequential writes are not ACID.
- Fence every worker mutation. A stale lease generation must never change task state or release another worker's reservation.
- Do not claim exactly-once inference. Design replay-safe execution and idempotent terminal transitions.
- Rust migration is incremental and evidence-led. Keep one clear owner for durable transactions across Dart/FFI.
- Avoid god files, duplicate abstractions, thin renamed wrappers and domain policy in shared infrastructure.

## Required practices
- Add tests for behavior and failure paths, including races, restart, corruption and resource exhaustion.
- Run `dart format`, `dart analyze`, focused `flutter test`, and the full suite for cross-cutting changes.
- Storage changes require migration, rollback, concurrent-writer and crash/reopen tests.
- Native changes require lifecycle, cancellation, disposal, ABI and platform verification. Dependency presence is not runtime readiness.
- Document public contracts, compatibility and unsupported behavior. Update the module catalog when ownership changes.
- Never log secrets, payload contents, audio or transcripts.

## Architecture index
- [Module Catalog](docs/MODULE_CATALOG.md)
- [Project Boundary](docs/PROJECT_BOUNDARY.md)
- [Capability Contract](docs/CAPABILITY_CONTRACT.md)
- [M8 Unified Orchestration](docs/M8_UNIFIED_EDGE_ORCHESTRATION.md)
- [M8.1 Domain Contracts](docs/M8_1_DOMAIN_CONTRACTS.md)
- [M8.4 Transactional Coordinator](docs/M8_4_TRANSACTIONAL_EXECUTION_COORDINATOR.md)
- [M8.5 Worker Leases and Recovery](docs/M8_5_WORKER_LEASES_AND_RECOVERY.md)
- [M8.6 Durable Store Foundation](docs/M8_6_DURABLE_STORE_FOUNDATION.md)
- [M8.6.1 SQLite Transactional Store](docs/M8_6_1_SQLITE_TRANSACTIONAL_STORE.md)
- [M8.6.2 SQLite Fenced Worker Store](docs/M8_6_2_SQLITE_FENCED_WORKER_STORE.md)
- [M8.6.3 Transactional Outbox](docs/M8_6_3_TRANSACTIONAL_OUTBOX.md)

Missing linked docs must be created or the index corrected; do not silently ignore references.
