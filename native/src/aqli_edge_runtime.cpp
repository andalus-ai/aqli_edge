#include "aqli_edge_runtime.h"

#ifdef __has_include
#  if __has_include("aqli_edge_runtime_config.h")
#    include "aqli_edge_runtime_config.h"
#  endif
#endif

#ifndef AQLI_EDGE_PROFILE_JSON
#define AQLI_EDGE_PROFILE_JSON "{}"
#endif

extern "C" {
    AQLI_EDGE_EXPORT const char* aqli_edge_get_version() {
        return "0.1.0";
    }

    AQLI_EDGE_EXPORT const char* aqli_edge_get_profile() {
        return AQLI_EDGE_PROFILE_JSON;
    }
}
