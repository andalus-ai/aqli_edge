#include <flutter_linux/flutter_linux.h>

#include "include/aqli_edge/aqli_edge_plugin.h"

// This file exposes some plugin internals for unit testing. See
// https://github.com/flutter/flutter/issues/88724 for current limitations
// in the unit-testable API.

// Handles the getPlatformVersion method call.
FlMethodResponse *get_platform_version();

// Handles the getRuntimeProfile method call.
FlMethodResponse *get_runtime_profile();

// Handles the getNativeRuntimeInfo method call.
FlMethodResponse *get_native_runtime_info();
