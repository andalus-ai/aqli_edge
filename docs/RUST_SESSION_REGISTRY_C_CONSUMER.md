# C consumer verification for the Rust session registry

The host CI job compiles a standalone C11 consumer against
`native/include/aqli_edge_session_registry_ffi.h` and links it to the Rust
static library produced by `rust/session_registry_ffi`.

The consumer exercises:

- registry creation and destruction;
- reservation cancellation and slot rollback;
- reservation publication and stable handle return;
- capacity exhaustion with output pointers reset to null/zero;
- lease acquisition and release;
- close/drain and rejection of a stale handle;
- a pthread-based close race proving that new leases are rejected and close waits for an already-held lease to be released;\n- eight C worker threads executing 2,000 callbacks through `with_operation`, asserting that callbacks for one session never overlap.

This validates the host C ABI and static-library link. It does not validate
Android/iOS target linking, production C runtime adoption, backend adapters,
or native inference runtime thread safety. The operation test validates the registry's per-session mutex through the C ABI, not backend-specific reentrancy or shared-cache safety.
Registry destruction still requires the caller
to stop and join all users first.

Reproduce locally on a host with Rust and a C11 compiler:

```sh
cargo build --manifest-path rust/session_registry_ffi/Cargo.toml
cc -std=c11 -Wall -Wextra -Werror -pedantic \
  -I native/include native/test/aqli_edge_session_registry_ffi_c_test.c \
  target/debug/libaqli_edge_session_registry_ffi.a \
  -ldl -lpthread -lm -o /tmp/aqli_edge_session_registry_ffi_c_test
/tmp/aqli_edge_session_registry_ffi_c_test
```
