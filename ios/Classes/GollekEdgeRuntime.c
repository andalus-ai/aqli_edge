// Keep the iOS pod compiling the same runtime implementation as macOS,
// Android, Linux, and Windows. CocoaPods only tracks sources inside ios/,
// so this small wrapper pulls in the shared C runtime explicitly.
#if __has_include("../../native/src/aqli_edge_runtime.c")
#include "../../native/src/aqli_edge_runtime.c"
#else
#error "Missing shared Aqli Edge runtime source at mobile/aqli_edge/native/src/aqli_edge_runtime.c"
#endif
