# iOS LiteRT framework loader

The iOS plugin configures the native C runtime with an explicit LiteRT library path before model operations begin.

## Discovery and loading

1. The plugin scans the host app's embedded Frameworks directory.
2. It reads each framework's CFBundleExecutable from bundle metadata.
3. It selects a framework whose bundle/executable identity contains LiteRT (case-insensitive).
4. It passes the executable's absolute path to aqli_edge_runtime_set_litert_library_path.
5. The C runtime validates that the path is absolute, readable, and a regular file, then uses that exact path as its only LiteRT dlopen candidate.
6. The existing loader resolves and validates the LiteRT C API symbols when it opens a model.

An explicit path is authoritative. If it fails to load, the runtime does not silently fall back to another system-installed LiteRT copy. Passing a null or empty path clears the override and restores platform defaults.

## Readiness boundary

This is loader-path integration, not proof of a working backend. The capability manifest must continue to report the backend as not runnable unless the build enables the text-generation adapter and the native runtime passes model-level checks. verified and offline remain false until device inference and airplane-mode tests pass.

The framework's exported LiteRT symbols and ABI must match the C adapter's expected API. A package whose framework name does not identify it as LiteRT is not auto-selected; no guessed filename is loaded.

ONNX remains a separate follow-up: this change does not invent ONNX Runtime symbols or claim ONNX dynamic loading.