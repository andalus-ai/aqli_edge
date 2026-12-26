# AQLI Edge capability manifest

The packaged `assets/aqli_edge_capability.json` is the machine-readable
contract for what a particular build can execute. It is deliberately separate
from the legacy feature/profile flags: a feature declaration is not evidence
that a model can run.

## Schema versions

- Schema v1 remains readable for migration when it declares only the currently supported LiteRT/ONNX formats; legacy entries declaring removed formats fail closed.
- Schema v2 is emitted by this package and requires a top-level `models`
  array. Model requirements are explicit and do not imply runtime availability.

## Readiness states

Each operation reports independent booleans:

1. `declared`: the build/profile intends to support the operation.
2. `available`: the required implementation and runtime assets are present.
3. `compatible`: the selected model, runtime and target satisfy compatibility
   checks.
4. `runnable`: an end-to-end execution path exists for this operation.
5. `verified`: a target-specific verification test has passed.

A consumer must not infer a later state from an earlier one. Offline and
streaming flags are only meaningful when the operation is runnable.

## Runtime and format policy

- LiteRT and ONNX Runtime are the only supported model execution backends.
- LiteRT-LM is a distinct backend path for supported generative models; it is
  not implied by generic LiteRT support.
- GGUF and Safetensors are out of scope and must not appear in manifests,
  importers, build options, or runtime APIs.
- A format extension or model-family label is not sufficient evidence of
  compatibility. Model requirements must identify the runtime and the
  operation-specific input/output and preprocessing contracts.

## Model registry entries

Schema v2 model entries use:

- `id`: stable model requirement identifier.
- `family`: model family (for example, Whisper or EmbeddingGemma).
- `format`: artifact format identifier.
- `runtime`: required runtime/backend path.
- `operations`: operations this model can satisfy.
- `inputContract`, `outputContract`, `preprocessing`, `tokenizer`:
  optional explicit contract identifiers.

The registry describes compatibility requirements only. It does not assert
that an artifact is installed, compatible with the current target, runnable,
or verified. Those states belong to the operation and backend evidence.

## Migration

Legacy `aqli_edge_profile.json` feature flags remain supported by the Dart
API. When a capability manifest is absent, legacy flags may be surfaced as
declared intent only; they must never be promoted to runnable or verified.
