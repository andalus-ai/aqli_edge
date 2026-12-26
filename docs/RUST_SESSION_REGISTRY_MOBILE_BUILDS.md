# Mobile target build gate for the Rust session registry

The dedicated workflow builds the isolated Rust static library for:

- Android arm64: `aarch64-linux-android`, linked with the Android NDK API 24
  clang driver.
- iOS device arm64: `aarch64-apple-ios`.
- iOS simulator arm64: `aarch64-apple-ios-sim`.
- iOS simulator x86_64: `x86_64-apple-ios`.

Each successful target build uploads its static library as a workflow artifact.
These jobs verify Rust compilation and target linking only. They do not yet
link the archive into the Flutter plugin/application, validate JNI or
Objective-C/Swift integration, run on physical devices, or prove offline
inference. Those remain later integration and device-test gates.

The workflow deliberately builds only `rust/session_registry_ffi` and its
backend-neutral dependency. LiteRT, LiteRT-LM, and ONNX adapters remain outside
this crate and continue to be native backend integration concerns.


### Android SDK setup note

The Android workflow pins the setup action to v4 and explicitly requests only `platform-tools`. It does not request the deprecated standalone `tools` SDK package; command-line tools are provisioned by the setup action itself. This avoids SDK setup failures on current Google SDK repositories.
