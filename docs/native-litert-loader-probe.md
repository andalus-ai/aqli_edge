# Native LiteRT loader probe

The C runtime exposes `aqli_edge_runtime_check_litert_library` to validate the explicitly configured LiteRT dynamic library against the invocation adapter's required C API symbols.

This probe:
- uses the same authoritative library path configured through `aqli_edge_runtime_set_litert_library_path`;
- opens the library through the production loader;
- resolves the same required symbols used by model invocation;
- returns the first missing required symbol when the library is incomplete;
- closes the library after a successful symbol check.

It does **not** create a model, compile a graph, execute inference, validate accelerator delegates, or establish offline readiness. A successful probe is library/API-surface evidence only.

## Automated fixture

Native CTest builds a deliberately incomplete shared library and passes its absolute path to the probe test. The test asserts that the runtime rejects it with the first required symbol name (`LiteRtCreateModelFromBuffer`). This exercises the real `dlopen`/`dlsym` path rather than only checking source text.

The fixture is intentionally not a LiteRT implementation and must never be packaged in application builds.
