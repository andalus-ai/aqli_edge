#define _POSIX_C_SOURCE 200809L
#include "aqli_edge_runtime.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(void) {
  char path[] = "/tmp/aqli-edge-loader-XXXXXX";
  int fd = mkstemp(path);
  int status;
  if (fd < 0) {
    perror("mkstemp");
    return 1;
  }
  close(fd);

  status = aqli_edge_runtime_set_litert_library_path(path);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "valid absolute file path rejected: %s\n",
            aqli_edge_runtime_last_error());
    remove(path);
    return 1;
  }
  status = aqli_edge_runtime_set_litert_library_path("/path/that/does/not/exist");
  if (status != AQLI_EDGE_ERROR_INVALID_ARGUMENT) {
    fprintf(stderr, "missing file path was not rejected: %d\n", status);
    remove(path);
    return 1;
  }
  status = aqli_edge_runtime_set_litert_library_path("/tmp");
  if (status != AQLI_EDGE_ERROR_INVALID_ARGUMENT) {
    fprintf(stderr, "directory path was not rejected: %d\n", status);
    remove(path);
    return 1;
  }
  status = aqli_edge_runtime_set_litert_library_path(NULL);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "clearing explicit path failed: %d\n", status);
    remove(path);
    return 1;
  }
  remove(path);
  puts("LiteRT explicit loader path contract passed");
  return 0;
}
