# Android runtime dependency pins

AQLI Edge owns these Android dependency pins. They are explicit and must not
use dynamic selectors such as `+`, `latest.release`, or version ranges.

| Backend | Artifact | Pinned version |
|---|---|---:|
| LiteRT | `com.google.ai.edge.litert:litert` | `2.5.0` |
| ONNX Runtime | `com.microsoft.onnxruntime:onnxruntime-android` | `1.32.0` |

The versions are recorded in `android/gradle/libs.versions.toml`. Review and
update them deliberately, with Android ABI, minimum SDK, native-library,
license, and model-operation compatibility checks.

## Opt-in packaging

The dependencies are opt-in to avoid increasing every consumer's application
size:

```bash
# Include LiteRT's Android AAR
./gradlew -PaqliEdgeEnableLiteRtRuntime=true assembleRelease

# Include ONNX Runtime's Android AAR
./gradlew -PaqliEdgeEnableOnnxRuntime=true assembleRelease

# Include both
./gradlew \
  -PaqliEdgeEnableLiteRtRuntime=true \
  -PaqliEdgeEnableOnnxRuntime=true \
  assembleRelease
```

Equivalent environment variables are available:
`AQLI_EDGE_ENABLE_LITERT_RUNTIME=true` and
`AQLI_EDGE_ENABLE_ONNX_RUNTIME=true`.

## Evidence boundary

Resolving an AAR and packaging its native libraries is only dependency
provisioning. The dependency-selection properties above do not set the C
bridge linkage-evidence properties. Those are separate:
`aqliEdgeRuntimeLiteRtLinked` / `AQLI_EDGE_RUNTIME_LITERT_LINKED` and
`aqliEdgeRuntimeOnnxLinked` / `AQLI_EDGE_RUNTIME_ONNX_LINKED`. They must only be
set by verified native packaging evidence. Dependency selection does **not**
mean AQLI Edge's C bridge has loaded the backend, that a model is compatible,
or that any operation is runnable.

The C bridge's linked state remains separately gated by verified native
libraries in its configured packaging path. Do not set the text-generation
runnable flags as a shortcut. An operation becomes runnable only after its
backend adapter, model contract, preprocessing/postprocessing, and
device-targeted end-to-end tests are implemented and verified.

## iOS

These Android Maven pins do not configure iOS. iOS requires separately pinned
and validated XCFramework/ CocoaPods artifacts, architectures, deployment
targets, and runtime loader integration. Do not infer iOS support from Android
dependency resolution.
