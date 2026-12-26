# iOS runtime XCFramework embedding

The iOS packaging step in the Aqli builder stages validated dynamic XCFrameworks
under `ios/Frameworks/` in this plugin. The CocoaPods specification discovers
those artifacts and declares them as `vendored_frameworks`, allowing CocoaPods
to link and embed them into the consuming iOS application.

The declaration is intentionally conditional:

- A source-only checkout with no staged XCFrameworks remains installable.
- When one or more `*.xcframework` directories are staged, all are declared as
  vendored frameworks.
- The Aqli builder remains responsible for validating device and simulator
  slices and requiring dynamic Mach-O binaries.

## Runtime readiness is a separate milestone

CocoaPods embedding does not prove that the C runtime can locate or load a
framework. The current LiteRT C loader still probes its existing dynamic-library
names, and ONNX runtime linkage remains build-configuration dependent. Do not
set backend `linked`, `runnable`, `verified`, or `offline` based only on
vendored-framework presence.

The follow-up loader milestone must:

1. Derive the framework executable/install name from each XCFramework's
   `Info.plist`, rather than guessing a framework name.
2. Resolve the embedded framework path using iOS bundle/runtime rules.
3. Validate required backend symbols and API compatibility before use.
4. Keep the loader handle alive for the full lifetime of objects created by
   that backend; release it only after all backend resources are destroyed.
5. Exercise actual device and simulator loading and model inference before
   advertising runnable capability.

Safetensors remains import-only; GGUF remains deferred.
