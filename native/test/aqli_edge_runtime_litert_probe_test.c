#include "aqli_edge_runtime.h"

#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
  char message[512];
  int status;

  if (argc != 2) {
    fprintf(stderr, "expected path to incomplete LiteRT fixture\\n");
    return 2;
  }
  status = aqli_edge_runtime_set_litert_library_path(argv[1]);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "could not configure fixture path: %s\\n",
            aqli_edge_runtime_last_error());
    return 1;
  }

  status = aqli_edge_runtime_check_litert_library(message, sizeof(message));
  if (status != AQLI_EDGE_ERROR_BACKEND_NOT_LINKED) {
    fprintf(stderr, "incomplete fixture returned unexpected status %d: %s\\n",
            status, message);
    return 1;
  }
  if (strstr(message,
             "LiteRT C API compatibility failure: missing required symbol "
             "LiteRtCreateModelFromBuffer") == NULL) {
    fprintf(stderr, "unexpected loader diagnostic: %s\\n", message);
    return 1;
  }

  if (aqli_edge_runtime_set_litert_library_path(NULL) != AQLI_EDGE_OK) {
    fprintf(stderr, "could not clear fixture path\\n");
    return 1;
  }
  puts("LiteRT incomplete-library probe passed");
  return 0;
}
