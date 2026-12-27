# aqli_edge

Independent offline-first Flutter/native runtime for mobile and edge devices.

`aqli_edge` originated from work in the broader AQLI ecosystem, but it is now
an independent project with its own source, build tooling, runtime contracts,
packaging, tests, and release lifecycle. It does not depend on the `aqli`
repository, its CLI/JVM runtime, builder scripts, services, or generated files.

See [Project boundary](docs/PROJECT_BOUNDARY.md),
[Capability contract](docs/CAPABILITY_CONTRACT.md),
[M4 offline audio foundation](docs/M4_OFFLINE_AUDIO_FOUNDATION.md), and
[M8 unified edge orchestration](docs/M8_UNIFIED_EDGE_ORCHESTRATION.md), and
[M8.1 domain contracts](docs/M8_1_DOMAIN_CONTRACTS.md).

## Supported execution stack

| Area | Scope |
|---|---|
| Model formats | LiteRT (`.litertlm`, `.litert`, `.tflite`, `.task`) and ONNX (`.onnx`) |
| Runtime backends | LiteRT, LiteRT-LM (separate integration), ONNX Runtime |
| Platforms | Android and iOS first; host targets support development and tests |
| Inference | Local/offline after explicit model provisioning |

GGUF and Safetensors are out of scope. They are not accepted by the model
lifecycle, importer, capability manifest, build tooling, or runtime APIs.
There is no implicit cloud inference fallback.

## Flutter usage

```dart
import 'package:aqli_edge/aqli_edge.dart';

final edge = AqliEdge();
final profile = await edge.getRuntimeProfile();
final manifest = await edge.getCapabilityManifest();

final supportsLiteRt = profile.supportsFormat(AqliEdgeModelFormat.litert);
final supportsOnnx = profile.supportsFormat(AqliEdgeModelFormat.onnx);
final canTranscribe = manifest.canRun('speech-to-text');
```

A declared feature or packaged runtime library is not proof that a model can
run. Consumers should check the capability manifest and use readiness-aware
model preparation before enabling an operation.

## Build the native bridge

The repository owns its build entry point:

```bash
# Host C runtime and native smoke tests
bash tool/build_mobile_runtime.sh host

# Android native bridge for the default ABI set
ANDROID_NDK_HOME="$ANDROID_NDK_HOME" bash tool/build_mobile_runtime.sh android

# Both host and Android
bash tool/build_mobile_runtime.sh all
```

Configure `AQLI_EDGE_ANDROID_ABIS` to choose Android ABIs, for example
`arm64-v8a,x86_64`. Build outputs go to `build/mobile` by default and can be
relocated with `AQLI_EDGE_BUILD_DIR`.

The script builds the AQLI Edge bridge only. LiteRT and ONNX Runtime native
dependencies must be supplied through explicit, version-pinned platform
integration and are reported as unavailable until linkage, packaging, model
compatibility, and operation verification have been established.

Android dependency pins are maintained in `android/gradle/libs.versions.toml`.
They can be opted into with `-PaqliEdgeEnableLiteRtRuntime=true` and/or
`-PaqliEdgeEnableOnnxRuntime=true`. Resolving those AARs is dependency
provisioning only; it does not make an operation runnable. See
[Android runtime dependencies](docs/ANDROID_RUNTIME_DEPENDENCIES.md).

For Flutter/Dart validation:

```bash
flutter pub get
dart analyze
flutter test
```

## Capability contract

The versioned manifest is
`assets/aqli_edge_capability.json`, validated against
`assets/aqli_edge_capability.schema.json`. It separates:

- declared operation intent;
- backend linkage and app packaging;
- model/target compatibility;
- runnable native operation adapters;
- end-to-end verification and offline evidence.

The bundled default is intentionally non-runnable until a target-specific
build and verification produce evidence. See
[Offline-first capability contract](docs/OFFLINE_FIRST_CAPABILITY_CONTRACT.md).


See [Native model session lifecycle](docs/NATIVE_MODEL_SESSION_LIFECYCLE.md) for handle ownership, bounded capacity, and lifecycle test coverage.

The staged Rust runtime migration starts with the backend-neutral [session registry](docs/RUST_MIGRATION_SESSION_REGISTRY.md).


The isolated Rust registry now has a panic-contained, opaque C ABI contract; it is not linked into the production C runtime yet. See [Rust session registry C ABI](docs/RUST_SESSION_REGISTRY_C_ABI.md).


The isolated Rust session registry has dedicated [Android and iOS static-library build checks](docs/RUST_SESSION_REGISTRY_MOBILE_BUILDS.md); these builds do not yet integrate it into the app runtime.
The Rust registry's public C ABI is exercised by a compiled [C consumer smoke test](docs/RUST_SESSION_REGISTRY_C_CONSUMER.md).\n\nThe production runtime's shared-state findings and staged integration requirements are recorded in the [native runtime shared-state audit](docs/NATIVE_RUNTIME_SHARED_STATE_AUDIT.md).


### Native session lifecycle bridge

The reusable C-to-Rust lifecycle bridge is documented in
[Native Session Registry Bridge](docs/NATIVE_SESSION_REGISTRY_BRIDGE.md).
It composes reservation/prepare/publish, lease-gated serialized operations,
and close/drain/backend-destroy without yet changing production runtime
ownership.
