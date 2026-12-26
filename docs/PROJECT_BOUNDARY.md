# AQLI Edge project boundary

## Ownership

`aqli_edge` is an independent mobile/edge runtime project. It originated from
work in the broader AQLI ecosystem, but its current and future architecture is
owned here. It must be buildable, testable, packageable, and releasable without
cloning, installing, invoking, or importing the `aqli` repository.

The name/history does not imply a dependency.

## In scope

- Flutter/Dart API and plugin integration for mobile and edge devices.
- Native runtime bridge and operation adapters.
- Android and iOS build, packaging, and verification tooling.
- LiteRT execution, with LiteRT-LM treated as a distinct generative runtime
  integration that requires its own compatibility evidence.
- ONNX Runtime execution.
- Offline model lifecycle: explicit acquisition, integrity validation,
  installation, local discovery, readiness checks, inference, and diagnostics.
- Target/ABI-specific capability manifests and reproducible release artifacts.

## Explicitly out of scope

- AQLI CLI, JVM/server runtime, server orchestration, or service dependencies.
- AQLI repository builder scripts or generated build outputs.
- GGUF and Safetensors in any form: model format support, parsing, import,
  conversion, runtime integration, build flags, capability declarations,
  documentation, or roadmap commitments.
- Silent cloud inference fallback.

## Runtime policy

The supported execution formats are LiteRT and ONNX. A format being recognized
by a filename is not proof that a model can run. The runtime must validate
model metadata, operation-specific input/output contracts, preprocessing,
tokenizer/processor assets, backend availability, target compatibility, and
memory constraints.

LiteRT-LM is not synonymous with generic LiteRT. ONNX Runtime linkage alone
does not prove a specific ONNX model or operation is runnable.

## Build and release invariants

1. All build entry points live in this repository.
2. Build scripts consume only this repository's source and explicitly
   configured external SDK/toolchain locations.
3. Generated metadata uses relative artifact paths and never records a
   developer's absolute filesystem paths.
4. Backend linkage, app packaging, model compatibility, runnable operations,
   and verification are separate evidence states.
5. CI builds and tests supported platform/ABI combinations without access to
   the `aqli` repository.
6. Runtime inference remains local after model provisioning. There is no
   implicit server or cloud fallback.
7. Optional model download sources are application-level provisioning
   integrations, not runtime execution dependencies.

## Migration rule

Remove legacy AQLI builder references and generated metadata from this
repository. Do not preserve them as compatibility dependencies. If an external
application needs to provision models or synchronize artifacts, it must do so
through a documented public API or explicit file handoff.
