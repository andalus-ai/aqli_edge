# M8 — Unified Edge AI Orchestration

## Status

Architecture baseline for M8. This document defines the orchestration boundary and
incremental implementation contract. It does not claim that every modality or
backend is already runnable.

## Goal

Provide one offline-first orchestration API that composes local model operations
across text generation, function calling, speech, vision, embeddings and
multimodal workflows. Applications submit a typed task or pipeline; AQLI Edge
plans and executes it using only locally provisioned, target-compatible models
and registered native operation adapters.

M8 coordinates capabilities. It does not replace model runtimes, implement
model kernels, or make unsupported operations appear available.

## Non-negotiable boundaries

- This repository remains independent of `andalus-ai/aqli` and server runtimes.
- Android and iOS are the primary targets; host targets remain useful for tests.
- LiteRT and ONNX Runtime are the supported execution families.
- LiteRT-LM is a distinct backend integration, not implied by generic LiteRT.
- GGUF and Safetensors are out of scope.
- Inference is local after explicit model provisioning. No implicit network or
  cloud fallback is permitted.
- Keep the public Flutter/Dart API stable where practical. Use Rust selectively
  for performance-sensitive scheduling primitives, streaming buffers or DSP;
  do not reimplement LiteRT or ONNX Runtime in Rust.
- Orchestration must consume the capability/readiness contract. It must never
  infer runnable status from a feature flag, file extension, linked library,
  or model registry entry alone.

## Layered architecture

```text
Application
  |
Unified Orchestration API
  |
Task Planner ---- Pipeline Validator
  |                    |
Capability Resolver    Pipeline DAG
  |                    |
Resource-aware Scheduler
  |
Execution Coordinator
  |
Operation Adapters (typed contracts)
  |             |             |
LiteRT       ONNX Runtime   LiteRT-LM
  |
Native platform execution (Android / iOS)
```

Cross-cutting services: model registry and lifecycle, resource monitor,
session manager, cancellation/backpressure, diagnostics and local telemetry.

### Responsibilities

| Component | Responsibility | Must not own |
|---|---|---|
| Orchestration API | Submit, inspect, cancel and observe tasks | Runtime-specific inference |
| Task planner | Validate requested operations and dependencies | Model downloads or cloud routing |
| Capability resolver | Resolve verified operation/backend/model candidates | Guessing from extensions |
| Pipeline DAG | Validate typed edges and execution dependencies | Arbitrary executable code |
| Scheduler | Select a compatible local plan under device constraints | Remote offload |
| Execution coordinator | Run stages, propagate cancellation and errors | Model-specific tensor logic |
| Operation adapter | Translate typed operation requests to backend sessions | Global task policy |
| Session manager | Reuse, serialize and release native sessions safely | Persistent app business state |
| Resource monitor | Report memory, thermal, battery and accelerator signals | Device policy decisions |
| Diagnostics | Explain decisions and failures without leaking payloads | Persisting prompts/audio/images |

## Core domain contracts

### Task

A task has a stable ID, operation, typed input reference, constraints,
priority, deadline (optional), cancellation token and privacy classification.
Payload bytes should be passed by bounded buffers or local artifact handles;
large audio/video/image payloads should not be copied through JSON maps.

### Pipeline

A pipeline is a validated directed acyclic graph (DAG) of operation stages.
Each edge declares the output/input contract it connects. The validator rejects
cycles, missing required inputs, incompatible tensor/media contracts, unknown
operations and stages without a runnable local candidate before execution.

Initial reusable stage types:

- audio capture/import -> VAD -> STT -> text normalization;
- text -> embedding -> local retrieval index;
- text -> LLM -> structured function-call result;
- image/frame -> vision inference -> typed detections;
- audio + text/image features -> explicitly supported multimodal stage.

A pipeline is only runnable when every required stage and edge is runnable.
Optional branches must be explicitly marked optional; failures must not be
silently converted into successful partial results.

### Plan and execution

Planning is side-effect free: it resolves candidate models, backend adapters,
compatibility, memory estimates and resource constraints. Execution begins only
after validation succeeds and the caller starts the task.

The plan records selected model IDs, backend IDs, operation IDs, required
artifacts, estimated resource cost and reasons for rejected alternatives.
Do not expose local absolute paths in public plans or diagnostics.

## Scheduling policy

M8 starts with deterministic, explainable local scheduling:

1. Filter to candidates whose operation is declared, available, compatible,
   runnable and verified for the current platform/ABI.
2. Require offline evidence for tasks marked offline-required (the default).
3. Filter by memory/storage requirements and supported input/output contracts.
4. Respect caller priority, deadline and session constraints.
5. Prefer a feasible accelerator/backend according to explicit policy and
   measured capability; otherwise use a verified CPU path when available.
6. Return a structured blocked result if no local plan satisfies the request.

Do not add heuristic or learned scheduling until deterministic behavior,
resource measurements and benchmark fixtures exist. No remote execution target
is part of M8.

## Resource and lifecycle management

- Bound concurrent model sessions and in-flight payload bytes.
- Support cancellation before planning, between stages and during adapter runs
  where the native backend permits it.
- Apply backpressure to streaming audio/video instead of unbounded buffering.
- Release temporary tensors, buffers and sessions on success, error and cancel.
- Treat thermal pressure, low memory and low battery as scheduler inputs.
- Serialize access to non-thread-safe native interpreters.
- Avoid evicting a model/session that has active work; use explicit leases.
- Model installation/update remains an explicit model-lifecycle operation,
  separate from inference orchestration.

## Failure semantics

Use stable error categories: invalid task, unsupported operation,
capability unavailable, model missing, model incompatible, resource exhausted,
backend initialization failed, execution failed, cancelled, deadline exceeded
and pipeline stage failed. Preserve the failing stage and causal error.

Never retry an operation in a way that duplicates externally visible side
effects. Function calling returns a structured proposal/result; execution of
application tools remains the application's explicit responsibility.

## Privacy and offline guarantees

- Prompts, transcripts, audio, images, embeddings and intermediate outputs
  remain on-device by default.
- No telemetry event contains raw payloads, prompts, transcripts or image data.
- Diagnostics use opaque task/model identifiers and bounded metadata.
- No network calls occur during planning or inference.
- Model provisioning is a separate explicit operation with integrity checks.
- Offline verification must be performed with network access disabled.

## Observability

Expose structured lifecycle events: accepted, validated, planned, queued,
stage-started, stage-progress, stage-completed, completed, failed and cancelled.
Include durations, backend/model identifiers, resource snapshots and stage
correlation IDs. Payload contents are excluded by default.

Metrics should cover queue wait, stage latency, end-to-end latency, peak memory,
buffer pressure, cancellation latency, model load/warm-up time and failure
category. Instrumentation must be optional and bounded for mobile overhead.

## Public API direction

The first API should remain small and typed:

- `submit(TaskRequest) -> TaskHandle`
- `plan(TaskRequest) -> ExecutionPlan` (no execution side effects)
- `runPipeline(PipelineRequest) -> TaskHandle`
- `observe(TaskHandle) -> Stream<TaskEvent>`
- `cancel(TaskHandle) -> CancelResult`
- `getOrchestrationHealth() -> OrchestrationHealth`

Names are directional until the Dart/native contracts are implemented. Avoid
exposing backend-specific interpreter/session objects to applications.

## Incremental delivery

1. **M8.1 — Domain contracts:** task, stage, pipeline DAG, plan, event, error
   and cancellation types; pure Dart validation and tests.
2. **M8.2 — Capability resolver:** bridge the existing manifest/readiness model
   to operation-level local candidates; fail closed.
3. **M8.3 — Deterministic planner/scheduler:** resource constraints, candidate
   scoring and explainable blocked plans.
4. **M8.4 — Execution coordinator:** bounded concurrency, cancellation,
   lifecycle events and stage error propagation.
5. **M8.5 — Adapter integration:** connect existing LiteRT, ONNX Runtime and
   LiteRT-LM adapters through typed operation contracts.
6. **M8.6 — Streaming orchestration:** audio/video backpressure and incremental
   stage execution.
7. **M8.7 — Device verification:** Android/iOS end-to-end multimodal pipelines,
   airplane-mode tests, resource and latency benchmarks.

Each step is independently testable. Do not advertise a modality as runnable
until its adapters and target-specific offline verification pass.

## Acceptance criteria

- Planning is deterministic for identical capability and resource snapshots.
- An unsupported or unverified operation is rejected before execution.
- A pipeline with any required unavailable stage is not runnable.
- No cloud/network fallback exists in planner or executor.
- Cancellation and errors release all acquired resources.
- Concurrent execution obeys configured session and memory bounds.
- Streaming queues are bounded and expose backpressure.
- Events correlate task and stage lifecycles without recording payloads.
- Unit, property and integration tests cover cycles, invalid edges, missing
  models, resource exhaustion, cancellation, adapter failure and partial DAGs.
- Android and iOS airplane-mode tests prove the supported pipeline paths.

## Explicit non-goals

M8 is not a cloud/edge fleet orchestrator, distributed scheduler, agent server,
workflow SaaS, model-training system, or application tool-execution engine.
It does not introduce a new model format or replace backend runtimes.
