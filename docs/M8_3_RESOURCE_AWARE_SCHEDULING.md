# M8.3 — Deterministic Resource-Aware Scheduling

## Responsibility

M8.3 consumes capability candidates plus conservative resource profiles and a caller-supplied device capacity snapshot. It produces an explainable provisional schedule. It does not probe hardware, load models, initialize LiteRT/ONNX Runtime, reserve resources, or mutate task state.

## Resource accounting

The scheduler accounts for:

- Peak working-set memory, not model-file size alone.
- CPU execution slots.
- Global concurrent task limits.
- Per-backend session limits (a missing limit fails closed).
- Accelerator slots and caller-defined accelerator preferences.
- Offline and verified evidence requirements.
- Allowed backend constraints, per-task memory caps, and UTC deadlines.

Persistent storage is deliberately not inferred from RAM capacity. Storage admission requires a separate measured storage budget and is not part of this milestone.

## Determinism

Requests are ordered by priority (critical first), enqueue sequence (FIFO), then task ID. Candidate tie-breaking uses accelerator preference, estimated peak memory, and model ID. The same immutable input snapshots therefore produce the same ordering and decisions.

## Admission vs reservation

`admitted` means only that the request fits the supplied planning snapshot after accounting for earlier provisional admissions in this plan. It is not a reservation and does not transition a task to queued or running.

M8.4 must perform an atomic reservation step against live resource counters, revalidate the capability and capacity snapshot versions, and either commit the reservation with the task transition or release it. If reservation fails, the task is deferred/replanned. Never execute from an advisory schedule alone.

## ACID and concurrency

This scheduler is intentionally side-effect-free. It provides no durability, isolation, or cross-process locking. ACID-relevant resource reservation belongs in the execution coordinator and its local transactional store. A multi-stage inference graph is not an ACID transaction merely because it was scheduled as one task.

## Rust migration

This stage establishes value-oriented inputs and deterministic outputs that can later cross a Dart/Rust boundary. Do not port it yet. First measure scheduling cost and implement the reservation coordinator; if contention or performance warrants Rust, move the resource accounting core behind a versioned FFI while keeping the Dart facade and public contracts stable.
