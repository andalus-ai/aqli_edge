# LiteRT loader compatibility diagnostics

The native LiteRT invocation adapter resolves the C API symbols it needs at runtime. When a packaged framework loads but does not expose the adapter's required API surface, diagnostics now report the **first missing required symbol** by its exported C name.

Example:

```text
LiteRT C API compatibility failure: missing required symbol LiteRtCreateModelFromBuffer
```

This distinguishes a dynamic-library discovery failure from an API-surface mismatch. It does not infer a LiteRT release number: the current adapter does not consume a reliable runtime-version query, so no version is fabricated.

## Compatibility boundary

- The required symbol list is defined by the adapter's actual `dlsym` calls.
- A symbol-complete library is not automatically considered compatible with every model or ABI.
- Model creation, compilation, tensor-buffer setup, and inference can still fail independently.
- Do not mark a backend `runnable`, `verified`, or `offline` from successful loading alone.
- Keep the explicit embedded framework path authoritative; do not silently substitute a system LiteRT library.

The contract test checks that each required adapter symbol has a diagnostic mapping and that the generic missing-symbol message has been removed. Runtime ABI/model compatibility still requires device-level tests with the exact packaged LiteRT artifact.
