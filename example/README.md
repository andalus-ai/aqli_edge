# aqli_edge_example

Example app for the Aqli Edge Flutter plugin.

This app exercises the mobile native bridge directly. It does not call
`aqli run` or start the Aqli JVM CLI from Flutter.

## Runtime flow

```text
Flutter example UI
  -> package:aqli_edge
  -> MethodChannel / FFI
  -> macOS/iOS Swift or Android Kotlin/JNI
  -> mobile/aqli_edge/native/src/aqli_edge_runtime.c
```

The Runtime panel shows whether the app is using the Aqli-generated native
edge runtime, whether native exports were verified, which LiteRT/ONNX delegates
are linked, and whether Android native libraries were packaged.

## Models

The example can run against a typed local model path, a local file picker, or a
Hugging Face repository download. The Hugging Face path is intentionally narrow
for now and defaults to:

```text
litert-community/functiongemma-270m-ft-mobile-actions
```

If the repository is restricted, paste a Hugging Face token that has model
access before downloading. Downloads ask for a target directory first.

You can also point the example at a shared edge model directory:

```bash
AQLI_EDGE_DIR="$HOME/.aqli/edge" flutter run -d macos
flutter run --dart-define=AQLI_EDGE_DIR=/path/to/aqli-edge-models
```

On startup, the example scans `AQLI_EDGE_DIR` for supported mobile model
files (`.litertlm`, `.litert`, `.tflite`, `.task`, and `.onnx`) and syncs them
into the saved-model list. Explicit typed paths, file picker selections, and
download target directories still win when the user chooses them.

Text mode uses the chat screen and app log. TTS mode is reserved for native
audio-capable delegates, currently ONNX-oriented in the example UI.

## Verification

From `mobile/aqli_edge`, run the shared verifier:

```bash
dart run tool/verify_example.dart
```

Use `--skip-android` when iterating on Dart UI or service changes and the APK
packaging checks are not needed for that pass.

When a local or downloaded model is copied into the app sandbox, the example
also copies tokenizer-adjacent sidecars such as `tokenizer_config.json`,
`special_tokens_map.json`, `generation_config.json`, and `config.json` when
they are available beside the discovered `tokenizer.json`.
