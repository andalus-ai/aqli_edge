# aqli_edge

Flutter plugin surface for running Aqli on mobile and edge devices.

## Capability contract

The plugin ships a versioned capability manifest at
`assets/aqli_edge_capability.json`. Schema v2 keeps model requirements
separate from runtime readiness and preserves schema v1 parsing for migration.
Legacy feature flags never imply that an operation is runnable or verified.
See [Capability contract](docs/CAPABILITY_CONTRACT.md) for readiness semantics,
backend priorities, and model-family requirements.

## Runtime relationship

`aqli_edge` is the mobile edge runtime path for Aqli. It is not an
unrelated runtime, and it should not launch `aqli run` from a mobile app.

The builder flow stays in the main Aqli project:

```text
aqli/create-builder-script.sh
  -> aqli/scripts/run-build-mobile.sh
  -> aqli/scripts/build-mobile-runtime.sh
  -> mobile/aqli_edge/assets/aqli_edge_profile.json
  -> mobile/aqli_edge/assets/aqli_edge_build.json
```

The Flutter plugin calls the generated native runtime directly:

```text
Flutter Dart API
  -> MethodChannel / FFI
  -> Swift or Kotlin/JNI
  -> aqli_edge_runtime_run_operation(...)
  -> packaged LiteRT / ONNX native delegates
```

So the current shape is Aqli-generated and Aqli-aligned native edge
runtime, not the JVM/desktop CLI embedded into Flutter. The long-term contract
is that Aqli runner logic is ported into mobile-safe native adapters behind
this bridge. Legacy `aqli_edge_runtime_infer*` exports remain available, but
new platform code should call `aqli_edge_runtime_run_operation` so text, TTS,
and STT use one native operation path.

On host platforms, the Dart FFI helper can also call that operation path
directly, along with native model probe and adapter diagnostic JSON. The
MethodChannel implementation still prefers Swift/Kotlin when present, but falls
back to FFI before using bundled Dart smoke responses. FFI also reads the live
native model formats, mobile features, build profile, and support checks so
host tests can catch stale generated assets.

Apps can check this contract from `AqliEdgeNativeRuntimeInfo`:

```dart
final info = await aqli.getNativeRuntimeInfo();

final nativeBridge =
    info.runtimeExecutionMode == AqliEdgeRuntimeExecutionMode.nativeBridge;
final noCliFallback = !info.usesAqliCli && !info.usesAqliJvmRuntime;
final blockReason = info.nativeBridgeBlockReason;
```

Or enforce it directly from the plugin facade:

```dart
final contract = await aqli.checkNativeEdgeRuntime();
final nativeInfo = await aqli.requireNativeEdgeRuntime();
final mode = await aqli.getRuntimeExecutionMode();
final health = await aqli.getNativeRuntimeHealth();

final result = await aqli.runOperationResultOnNativeEdge(
  const AqliEdgeOperationRequest(prompt: 'hello mobile edge'),
);

final probe = await aqli.probeModelOnNativeEdge(
  const AqliEdgeModelProbeRequest(modelPath: '/path/to/model.litertlm'),
);

final litertContract = await aqli.checkNativeFormatRuntime(
  AqliEdgeModelFormat.litert,
);

final ttsContract = await aqli.checkNativeModeRuntime(
  AqliEdgeModelFormat.onnx,
  AqliEdgeNativeOperationMode.textToSpeech,
);

final requestContract = await aqli.checkNativeOperationRequestRuntime(
  const AqliEdgeOperationRequest(prompt: 'hello mobile edge'),
);

final readiness = await aqli.checkNativeModelReadiness(
  const AqliEdgeOperationRequest(
    prompt: 'hello file-backed mobile model',
    modelPath: '/path/to/model.litertlm',
    format: AqliEdgeModelFormat.litert,
  ),
);

if (readiness.ready) {
  final run = await aqli.runOperationResultWithReadinessOnNativeEdge(
    const AqliEdgeOperationRequest(
      prompt: 'hello file-backed mobile model',
      modelPath: '/path/to/model.litertlm',
      format: AqliEdgeModelFormat.litert,
    ),
    readiness: readiness,
  );
  final text = run.result.displayText;
  final runSummary = run.readiness.summary;
}
```

For screens that want a single preparation step before enabling a run button,
use `prepareModelPathOnNativeEdge`. It prepares by model path, infers LiteRT or
ONNX from the filename when `format` is omitted, and does not need a user
prompt. The call checks readiness, collects adapter diagnostics, and warms the
native model cache when the model is ready:

```dart
final preparation = await aqli.prepareModelPathOnNativeEdge(
  modelPath: '/path/to/model.litertlm',
  format: AqliEdgeModelFormat.litert,
);

final ready = preparation.ready;
final diagnostics = preparation.diagnostics;
final warmed = preparation.warmed;
```

`runOperationOnNativeEdge` and `runOperationResultOnNativeEdge` are
readiness-aware for file-backed models. Without a supplied `readiness`, they
probe the model before running. Passing a previously checked readiness avoids
probing the same model twice in one UI action. Use
`runOperationResultWithReadinessOnNativeEdge` when the app needs both the
operation result and the exact readiness/probe state used for that run. The
older `runText*OnNativeEdge` methods remain available as compatibility wrappers
for text-generation callers.

The Aqli builder can generate a mobile profile into:

```text
mobile/aqli_edge/assets/aqli_edge_profile.json
```

That profile records the model formats and edge features chosen from
`aqli/create-builder-script.sh`, plus the model sidecar files the mobile
runtime expects to keep beside imported models. The Dart API loads it when
native platform code does not yet provide a richer runtime profile.

```dart
final aqli = AqliEdge();
final profile = await aqli.getRuntimeProfile();

final canRunLiteRt = profile.supportsFormat(AqliEdgeModelFormat.litert);
final canTranscribe = profile.supportsFeature(AqliEdgeFeature.speechToText);
final sidecars = profile.modelSidecarFiles;
```

Current mobile formats are LiteRT / TensorFlow Lite and ONNX. Feature flags
cover text, NLP, generic ML inference, speech to text, Whisper, TTS, image and
video segmentation, vision, and multimodal workloads.

## Example model directory

The example app can discover local mobile models from `AQLI_EDGE_DIR`.
When set, startup scans that directory recursively for supported edge model
files such as `.litertlm`, `.litert`, `.tflite`, `.task`, and `.onnx`, then
syncs them into the example saved-model library. Explicit typed paths, picker
selections, and chosen download directories still take priority; the directory
scan is a discovery layer, not a hidden override. Use **Sync edge dir** in the
saved-model controls to rescan the configured directory without restarting the
example app.

For desktop-style launches, set the process environment:

```bash
AQLI_EDGE_DIR="$HOME/.aqli/edge" flutter run -d macos
```

For mobile-style launches where process environment variables may not be
available, pass it as a Dart define:

```bash
flutter run --dart-define=AQLI_EDGE_DIR=/path/to/aqli-edge-models
```

## Example verification

Use the example verifier before handing off plugin changes or checking mobile
bundle size regressions:

```bash
dart run tool/verify_example.dart
```

The verifier runs `flutter analyze`, focused plugin tests, the mobile bundle
audit, the example app test suite, and the Android debug/release APK verifiers.
For faster local iteration, skip Android packaging while keeping the Dart,
Flutter, and native payload checks:

```bash
dart run tool/verify_example.dart --skip-android
```

For CI or local automation, write the step summary to JSON while keeping the
normal human-readable output:

```bash
dart run tool/verify_example.dart --skip-android --summary-json build/aqli_edge_verify.json
```

The summary JSON includes both command results and a compact capability report
derived from `assets/aqli_edge_profile.json` and
`assets/aqli_edge_build.json`, including selected model formats, mobile
features, LiteRT/ONNX linkage, Android ABIs, and native-library audit counts.
Use capability gates when the build should fail if required mobile metadata or
native runtimes disappear:

```bash
dart run tool/verify_example.dart --skip-android \
  --require-capability-assets \
  --require-mobile-runtime \
  --require-format litert,onnx \
  --require-feature text \
  --require-linked-runtime litert,onnx \
  --require-android-abi arm64-v8a
```

When `AQLI_EDGE_DIR` is configured, the same summary JSON includes a compact
scan of that model directory. CI can also gate on discoverable local models:

```bash
AQLI_EDGE_DIR="$HOME/.aqli/edge" dart run tool/verify_example.dart --skip-android \
  --require-edge-model-dir \
  --require-edge-model-format litert,onnx
```

From the main Aqli project folder, run the same verifier through the wrapper:

```bash
./scripts/verify-mobile-edge-example.sh --skip-android
```

The wrapper also accepts `AQLI_EDGE_VERIFY_SUMMARY_JSON` for CI jobs that
prefer environment-based configuration:

```bash
AQLI_EDGE_VERIFY_SUMMARY_JSON=build/aqli_edge_verify.json ./scripts/verify-mobile-edge-example.sh --skip-android
```

`aqli/scripts/run-build-mobile.sh` also uses this verifier after building the
native runtime. It skips Android APK packaging by default for normal runtime
builds; set `AQLI_EDGE_VERIFY_ANDROID=true` to include the debug/release APK
size checks. The build script already runs the bundle audit before verification,
so it passes `--skip-bundle-audit` unless `AQLI_EDGE_VERIFY_BUNDLE_AUDIT=true`
is set. Mobile capability gates are enabled by default; the script requires the
generated capability assets, a mobile runtime target, selected mobile formats,
linked LiteRT/ONNX runtimes when those formats are selected, the `text` feature,
and `arm64-v8a` Android metadata. Override these with
`AQLI_EDGE_VERIFY_REQUIRED_FORMATS`,
`AQLI_EDGE_VERIFY_REQUIRED_FEATURES`,
`AQLI_EDGE_VERIFY_REQUIRED_LINKED_RUNTIMES`, and
`AQLI_EDGE_VERIFY_REQUIRED_ANDROID_ABIS`, or set
`AQLI_EDGE_VERIFY_CAPABILITIES=false` for an intentional partial build.
When a local model cache should be part of the handoff, set
`AQLI_EDGE_DIR` or `AQLI_EDGE_VERIFY_EDGE_MODEL_DIR` so the verifier can
include a compact scan in its summary. `run-build-mobile.sh` forwards that
directory as an explicit verifier argument, which keeps the mobile handoff
stable even as the example learns to scan more model families. Set
`AQLI_EDGE_VERIFY_EDGE_MODELS=true` to require that directory, and optionally
use `AQLI_EDGE_VERIFY_REQUIRED_EDGE_MODEL_FORMATS=litert,onnx` to choose the
required discoverable model formats. Use
`AQLI_EDGE_VERIFY_ARGS` to pass additional verifier flags, or
`AQLI_EDGE_VERIFY_EXAMPLE=false` to skip the verifier.

For a zero-compile preview of the mobile handoff, set
`AQLI_MOBILE_BUILD_DRY_RUN=true`. The wrapper prints the native runtime,
bundle audit, Gradle, and example verifier commands it would run, including the
forwarded `AQLI_EDGE_DIR` model scan flags, then exits without executing
those commands.

```bash
./scripts/run-build-mobile.sh \
  --dry-run \
  --edge-model-dir "$AQLI_EDGE_DIR" \
  --require-edge-models \
  --require-edge-model-format litert \
  --require-edge-model-format onnx \
  --summary-json build/aqli_edge_verify.json
```

Use `--verify-only` with the same flags when the native runtime and Gradle
artifacts are already built and only the mobile plugin/example handoff needs to
be checked.

## Android native packaging

`aqli/scripts/build-mobile-runtime.sh` cross-compiles the Android Aqli
bridge with the Android NDK and packages it into
`android/src/main/jniLibs/<abi>/libaqli_edge_runtime.so`. The default ABI is
`arm64-v8a` to keep mobile/edge payloads small. Override with a comma-separated
list when a wider test or release bundle is needed:

```bash
AQLI_EDGE_ANDROID_ABIS=arm64-v8a,x86_64 ./scripts/run-build-mobile.sh
```

The builder discovers the NDK from `AQLI_EDGE_ANDROID_NDK_HOME`,
`ANDROID_NDK_HOME`, `ANDROID_NDK_ROOT`, `ANDROID_HOME`, `ANDROID_SDK_ROOT`, or
`~/Library/Android/sdk`. Set `AQLI_EDGE_ANDROID_PLATFORM` to override the
default `android-24`.

The Android Gradle plugin build uses the packaged `jniLibs` bridge by default
when `libaqli_edge_runtime.so` is present, avoiding a duplicate CMake build
of the same runtime during Flutter app builds. To force the Android source
CMake path for local plugin development, set either Gradle property
`aqliEdgeBuildSourceRuntime=true` or environment variable
`AQLI_EDGE_BUILD_SOURCE_RUNTIME=true`. To disable prebuilt detection without
forcing source mode, set `aqliEdgeUsePrebuiltRuntime=false` or
`AQLI_EDGE_USE_PREBUILT_RUNTIME=false`.

LiteRT and ONNX Android delegate libraries are optional inputs from
`AQLI_EDGE_ANDROID_LIB_DIR` (default `~/.aqli/libs/android`). Put them under
ABI folders, for example
`~/.aqli/libs/android/arm64-v8a/libLiteRt.so` or
`~/.aqli/libs/android/arm64-v8a/libonnxruntime.so`; the bridge is packaged
even when those delegates are not present, and runtime diagnostics report the
bridge separately from delegate availability.

The example Android app defaults to the same edge profile:
`target-platform=android-arm64` and `aqliEdgeAndroidAbis=arm64-v8a` are set in
`example/android/gradle.properties`. Override `aqliEdgeAndroidAbis` or
`AQLI_EDGE_ANDROID_ABIS` for wider testing. Debug Vulkan validation layers are
excluded by default to keep the example APK small; set
`aqliEdgeIncludeVulkanValidation=true` or
`AQLI_EDGE_INCLUDE_VULKAN_VALIDATION=true` when graphics debugging needs them.

From `mobile/aqli_edge/example/android`, run:

```bash
./gradlew --no-daemon verifyAqliEdgeDebugApk --console=plain --offline
./gradlew --no-daemon verifyAqliEdgeReleaseApk --console=plain --offline
```

The verifiers build the debug or release APK, check that
`libaqli_edge_runtime.so` is packaged, reject native libraries outside the
selected Android ABI list, and enforce edge bundle size budgets. Defaults are
96 MiB for debug and 48 MiB for release. Override them with
`aqliEdgeDebugApkMaxBytes`, `AQLI_EDGE_DEBUG_APK_MAX_BYTES`,
`aqliEdgeReleaseApkMaxBytes`, or `AQLI_EDGE_RELEASE_APK_MAX_BYTES`.
They also fail when model payloads such as `.onnx`, `.litertlm`, `.tflite`,
`.safetensors`, or `.gguf` files are embedded in the APK; mobile models should
be selected locally or downloaded to app/user storage instead of shipped in the
example bundle.

The release build also guards against stale Flutter-generated Android plugin
registrants that still reference dev-dependency plugins such as
`integration_test`. Before release Java compilation, dev-dependency plugin
registration blocks are stripped from
`example/android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`;
when a strip occurs, the original generated file is restored after compilation
so debug and integration-test workflows keep their normal plugin registry.

## Bundle size audit

Use the mobile bundle audit before shipping an edge build. It reports the
packaged Aqli bridge, LiteRT / LiteRT-LM, ONNX, profile assets, optional
example app artifacts, and size-budget findings:

```bash
dart run tool/mobile_bundle_audit.dart --no-example-artifacts
```

From the Aqli project folder, the wrapper is:

```bash
./scripts/audit-mobile-bundle.sh --no-example-artifacts
```

The wrapper prefers Flutter's bundled Dart SDK and, when `.dart_tool` is
available, runs the audit file directly through `package_config.json` so it does
not need to update Flutter's engine cache or Dart telemetry files. Override the
Dart executable with `AQLI_EDGE_DART_BIN=/path/to/dart`, or set
`AQLI_EDGE_AUDIT_DIRECT_DART=false` to force `dart run` fallback mode.

`aqli/scripts/run-build-mobile.sh` runs this audit automatically after the
native runtime build. Set `AQLI_EDGE_AUDIT_MOBILE_BUNDLE=false` to skip it, or
`AQLI_EDGE_AUDIT_FAIL_ON_BUDGET=true` to make the wrapper fail when the native
payload crosses the configured budget. Set
`AQLI_EDGE_AUDIT_FAIL_ON_FINDINGS=true` when CI should fail on any audit
finding while still allowing non-blocking notes.

The default native payload budget is 64 MiB, the Aqli bridge budget is
2 MiB, the LiteRT payload budget is 24 MiB, and the ONNX payload budget is
32 MiB. Use `--native-budget`, `--bridge-budget`, `--litert-budget`, and
`--onnx-budget` to tune strict profiles such as LiteRT-only edge builds or
ONNX+TTS builds. Use `--platform android`, `--platform ios`, or
`--platform macos` to audit the payload that a specific packaged target carries;
the default `--platform all` keeps the broad plugin-wide audit. Use `--json` for
CI parsing and `--fail-on-budget` when the build should fail after crossing any
configured budget. Use `--fail-on-findings` when the build should fail on any
build or shipping issue. Budget failures exit with code 2; findings failures
exit with code 3. Audit notes are non-blocking diagnostics, such as ignored
optional native library sources that were not packaged.

For repeated prompts against the same local model, warm the native bridge cache
before the first request and release it when the screen or session is done:

```dart
await aqli.warmModel(
  const AqliEdgeModelProbeRequest(
    modelPath: '/path/to/model.litertlm',
    format: AqliEdgeModelFormat.litert,
  ),
);

final result = await aqli.runOperationResult(
  const AqliEdgeOperationRequest(
    prompt: 'hello from mobile edge',
    modelPath: '/path/to/model.litertlm',
    format: AqliEdgeModelFormat.litert,
    maxGeneratedTokens: 8,
  ),
);

await aqli.releaseModelCache();
```

## Versioned capability contract

The generated `aqli_edge_profile.json` remains a legacy compatibility profile.
New builder integrations should use the versioned capability manifest defined
by [the JSON Schema](assets/aqli_edge_capability.schema.json) and the
[offline-first capability contract](docs/OFFLINE_FIRST_CAPABILITY_CONTRACT.md).
The manifest distinguishes model formats, execution backends, operations, and
per-platform availability states. In particular, linked, packaged, runnable,
and verified are separate states; a declared feature is not proof of executable
support. LiteRT and ONNX are the default mobile execution priorities,
Safetensors is import-only pending validated conversion, and GGUF is deferred
from the initial mobile profile.

## Versioned capability manifest in Dart

The plugin exposes the versioned builder capability contract separately from
the legacy profile:

```dart
final aqli = AqliEdge();
final manifest = await aqli.getCapabilityManifest();

final canGenerate = manifest.canRun('text-generation');
final generationVerified = manifest.isVerified('text-generation');
final generationOffline = manifest.isOfflineCapable('text-generation');
```

The manifest is loaded from the native runtime when supported, then from the
bundled `assets/aqli_edge_capability.json`, and finally falls back to the
legacy profile. Legacy feature flags are declarations only: they never imply
that an operation is available, compatible, runnable, verified, or offline.
Unsupported schema versions fail closed. The bundled default is deliberately
non-runnable until a target-specific Aqli builder manifest replaces it.

## Versioned capability contract and invocation gating

The Dart facade exposes `getCapabilityManifest()`. Android now returns a
versioned manifest built from the loaded native runtime and its reported
LiteRT/ONNX delegates. Its target includes the device ABIs. A native delegate
must report runnable before text-generation is advertised as runnable.

Execution through `runText`, `runOperation`, and the stream APIs is gated by
the manifest when the platform implements the versioned contract. Older native
binaries that do not implement `getCapabilityManifest` retain the legacy
compatibility path, but their legacy feature flags are never represented as
verified or offline capability evidence.

The Android and iOS manifests are built from the shared native C
runtime's delegate report. A backend is linked/packaged only when the runtime
reports it, and text generation is runnable only when the matching delegate
also reports runnable. The iOS plugin reuses the existing
`AqliEdgePlugin.swift` bridge (there is one Flutter plugin class per target),
including its model probe, warm/cache, and native operation paths. Those
inference paths now reject formats without a runnable native delegate.
`verified` and `offline` remain false until end-to-end model and airplane-mode
tests provide evidence. Safetensors remains import-only and GGUF remains
deferred; Core ML/Metal are not inferred from hardware presence.
