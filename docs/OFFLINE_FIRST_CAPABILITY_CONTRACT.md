# Aqli Edge capability contract

## Purpose

The capability manifest is the generated, versioned source of truth for what a
specific Aqli Edge build can execute. It separates four concepts that must not
be conflated:

1. **Model format** — how model artifacts are represented.
2. **Execution backend** — the native runtime that executes a model.
3. **Operation** — the task exposed to applications (ASR, TTS, text generation,
   vision, embeddings, and so on).
4. **Availability state** — what is actually linked, packaged, compatible,
   runnable, and verified for one platform/ABI.

The JSON Schema in `assets/aqli_edge_capability.schema.json` defines the
contract. Schema v1 remains readable for existing generated manifests. Schema
v2 adds an explicit model requirement registry (model family, executable
format/runtime, supported operations, and optional input/output preprocessing
contracts); v2 manifests must include that registry. The Aqli builder is the
authority that generates manifests for each target. Hand-edited or stale generated manifests must not be treated as proof
of runtime capability.

## Mobile/edge priorities

| Format / backend | Policy | Notes |
|---|---|---|
| LiteRT | Execution priority | Primary mobile/edge model path |
| ONNX | Execution priority | Additional model coverage |

LiteRT-LM is a distinct generative-model execution integration. Do not infer
LiteRT-LM availability from the presence of a generic LiteRT delegate.
Likewise, ONNX Runtime linkage does not prove that a particular ONNX model or
operation is supported.

## Capability states

The generated contract reports these independent booleans:

- `declared`: the build configuration requests the operation.
- `available`: required backend and model artifacts are present.
- `compatible`: the selected model, operation, platform, ABI and runtime
  versions are compatible.
- `runnable`: the native adapter can execute the operation.
- `verified`: the operation passed its platform-specific smoke/integration
  verification.
- `offline`: the operation can execute without network access.

A capability is considered production-verified only when it is declared,
available, compatible, runnable and verified. Offline support is an additional
property and must be tested with network access disabled.

A linked library is not equivalent to a packaged library. A packaged library
is not equivalent to a runnable operation. A Dart request type is not evidence
of native implementation.

## Model-specific readiness

Schema v2 consumers can evaluate one registered model against one operation and
one explicit target platform/ABI with
`AqliEdgeCapabilityManifest.evaluateModelReadiness`. This is a metadata gate,
not a model-load or inference result. It requires all of the following:

- The manifest is schema v2 and contains the exact model ID.
- The model declares the requested operation; an operation-level `modelIds`
  list, when present, must also include that model.
- The manifest target platform and ABI exactly match the requested target.
- The model format is registered with the `execution-priority` policy.
- The model's exact runtime backend is both linked and packaged.
- The operation is runnable and names that same runtime backend.

Schema v1 and legacy-profile fallback manifests never satisfy model-registry
readiness. A successful metadata check does not assert that model bytes are
installed, their checksum is valid, memory is sufficient, preprocessing assets
are present, or inference has succeeded. Those checks remain separate stages
in the model lifecycle. It also does not promote `verified` or `offline`;
those states require real target-device and airplane-mode evidence.

## Native packaging evidence

Native providers must report linkage and packaging independently:

- Android checks the installed app's native-library directory for the exact backend shared library (`libLiteRt.so` or `libonnxruntime.so`). The plugin's own JNI runtime library does not count as either backend artifact.
- iOS checks the installed app's embedded Frameworks bundle for a readable LiteRT framework executable. ONNX Runtime and LiteRT-LM remain un-packaged until their own app-bundle artifacts are present.
- A backend is `available` only when it is both linked and packaged.
- A linked-but-unpackaged backend must include a diagnostic reason and must not make an operation runnable.
- Packaging evidence does not prove model compatibility, successful inference, verification, or offline execution.

These checks intentionally fail closed. Build-time declarations and host linkage are not substitutes for inspecting the installed application bundle.

## Offline-first invariants

- No network access is required after model provisioning.
- No implicit cloud fallback is allowed.
- Model downloads/imports are explicit and integrity checked.
- Model installation is atomic and recoverable after interruption.
- Audio, images, prompts, transcripts and embeddings remain local unless an
  application explicitly authorizes transfer.
- Runtime diagnostics must explain why a requested operation is unavailable.
- Model manifests include provenance, license, checksums, tokenizer/processor
  assets, runtime constraints and tested platform/ABI combinations.
- Device capability checks cover memory, storage, OS, ABI and available
  accelerators before loading a model.

## Builder responsibilities

The `aqli_edge` builder must:

1. Generate a manifest per target platform and ABI.
2. Derive backend linkage and packaging from inspected build outputs.
3. Derive operation readiness from registered native adapters and compatible
   model support, not only from feature-selection flags.
4. Emit relative artifact paths; never commit host-specific absolute paths.
5. Fail verification when a required operation is advertised as runnable
   without its adapter, runtime dependencies or required artifacts.
6. Preserve legacy `aqli_edge_profile.json` loading during schema migration.
7. Reject formats other than LiteRT and ONNX from the mobile model lifecycle.
8. Distinguish generic LiteRT from LiteRT-LM.

## Compatibility and migration

The existing `aqli_edge_profile.json` remains a legacy compatibility profile
for current Dart clients. The new manifest is additive during migration.
Consumers must tolerate unknown future operation IDs only when the schema
version is supported, and must fail closed for unsupported schema versions.

Do not change the legacy profile's meaning by silently interpreting its
`mobileFeatures` list as proof that an operation is runnable. The new
manifest carries the stronger execution contract.

## Acceptance tests

- Validate generated manifests against the JSON Schema.
- Verify every advertised backend against target-specific linked and packaged
  artifacts.
- Verify every runnable operation against a registered native adapter.
- Verify model/operation/backend compatibility.
- Verify only LiteRT and ONNX are accepted by the mobile model lifecycle.
- Verify build and release workflows run without checking out the broader AQLI repository.
- Verify host-specific absolute paths are not emitted.
- Run existing profile parser and native runtime compatibility tests.
- Run an airplane-mode test for each operation marked `offline: true`.
