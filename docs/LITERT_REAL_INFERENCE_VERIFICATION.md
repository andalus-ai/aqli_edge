# LiteRT real-inference verification

The native bridge smoke tests intentionally use `memory://` models. Those
tests verify the bridge contract only; they do not execute a LiteRT model.

The opt-in `aqli_edge_runtime_litert_inference_test` exercises the real
LiteRT-LM path: open a locally provisioned model, warm the model, execute a
bounded text-generation request, receive streaming token callbacks, and close
the model. It rejects the bridge's mock response and requires a positive
generated-token count.

## Configure and run

Build with the LiteRT text-generation adapter enabled and provide a compatible
local model path:

```bash
cmake -S native -B build/litert-device \
  -DCMAKE_BUILD_TYPE=Release \
  -DAQLI_EDGE_ENABLE_LITERT_RUNTIME=ON \
  -DAQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION=ON

cmake --build build/litert-device --parallel

AQLI_EDGE_LITERT_TEST_MODEL=/absolute/path/to/model.litertlm \
  AQLI_EDGE_LITERT_TEST_PROMPT="Reply with the single word: ready" \
  ctest --test-dir build/litert-device --output-on-failure
```

The LiteRT shared library must be available to the native loader (or selected
through the existing explicit library-path API). Model sidecars required by
the model's tokenizer/generation contract must be provisioned beside the
model. The test returns CTest's skipped status (77) when no model path is
provided; it fails when a configured model cannot actually generate tokens.

## What this proves

- The LiteRT model can be opened and warmed by the native runtime.
- The native greedy decode path executes and produces at least one token.
- Streaming callbacks are emitted by the decode path.
- The model handle can be released after inference.

## What this does not prove

- Android/iOS app-bundle packaging or ABI coverage.
- Accelerator/delegate performance.
- Airplane-mode behavior on a physical device.
- Correctness for every model family, tokenizer, or operation.

Those remain target-device verification requirements. Never promote
`verified` or `offline` capability states from this host integration test
alone. A missing model, missing sidecar, or missing runtime must fail closed;
do not replace the real-model test with `memory://` bridge smoke success.
