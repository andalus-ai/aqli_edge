#include "aqli_edge_runtime.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define EXPECTED_SESSION_CAPACITY 32

static int first_format(char *out, size_t capacity) {
  const char *csv = aqli_edge_runtime_model_formats_csv();
  const char *separator;
  size_t length;
  if (csv == NULL || csv[0] == '\0' || out == NULL || capacity == 0) {
    return 0;
  }
  separator = strchr(csv, ',');
  length = separator == NULL ? strlen(csv) : (size_t)(separator - csv);
  if (length == 0 || length >= capacity) {
    return 0;
  }
  memcpy(out, csv, length);
  out[length] = '\0';
  return 1;
}

static int infer_succeeds(uint64_t handle) {
  char output[2048];
  size_t output_len = sizeof(output);
  int status;
  memset(output, 0, sizeof(output));
  status = aqli_edge_runtime_infer(handle, "session lifecycle probe", "text",
                                   NULL, NULL, output, &output_len);
  return status == AQLI_EDGE_OK &&
         strstr(output, "aqli_edge native bridge accepted prompt") != NULL;
}

int main(void) {
  char format[64];
  uint64_t handles[EXPECTED_SESSION_CAPACITY] = {0};
  size_t opened = 0;
  size_t i;
  int status;
  int exit_code = 1;

  if (!first_format(format, sizeof(format))) {
    fprintf(stderr, "runtime profile does not expose a model format\n");
    return 1;
  }

  /* Opening one model twice must create two independently owned sessions.
   * The old allocator reused the same slot and memset() invalidated the first
   * caller's live handle. */
  status = aqli_edge_runtime_open_model(format, "memory://lifecycle-shared",
                                        &handles[0]);
  if (status != AQLI_EDGE_OK || handles[0] == 0) {
    fprintf(stderr, "first open failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  opened++;

  status = aqli_edge_runtime_open_model(format, "memory://lifecycle-shared",
                                        &handles[1]);
  if (status != AQLI_EDGE_OK || handles[1] == 0 ||
      handles[1] == handles[0]) {
    fprintf(stderr, "duplicate model open did not create an independent handle: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  opened++;

  if (aqli_edge_runtime_warm_model(handles[0], "text") != AQLI_EDGE_OK ||
      aqli_edge_runtime_warm_model(handles[1], "text") != AQLI_EDGE_OK) {
    fprintf(stderr, "warm-up failed: %s\n", aqli_edge_runtime_last_error());
    goto done;
  }

  if (aqli_edge_runtime_close_model(handles[0]) != AQLI_EDGE_OK) {
    fprintf(stderr, "closing first session failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  handles[0] = 0;
  opened--;

  if (aqli_edge_runtime_close_model(handles[0]) !=
      AQLI_EDGE_ERROR_INVALID_ARGUMENT) {
    fprintf(stderr, "closing an invalidated handle should fail\n");
    goto done;
  }
  if (!infer_succeeds(handles[1])) {
    fprintf(stderr, "closing first session invalidated the second session: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  if (aqli_edge_runtime_close_model(handles[1]) != AQLI_EDGE_OK) {
    fprintf(stderr, "closing second session failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  handles[1] = 0;
  opened--;

  /* Fill the documented fixed session table and verify deterministic
   * exhaustion rather than overwriting an active session. */
  for (i = 0; i < EXPECTED_SESSION_CAPACITY; i++) {
    char path[96];
    snprintf(path, sizeof(path), "memory://capacity-%zu", i);
    status = aqli_edge_runtime_open_model(format, path, &handles[i]);
    if (status != AQLI_EDGE_OK || handles[i] == 0) {
      fprintf(stderr, "session capacity open %zu failed: %s\n", i,
              aqli_edge_runtime_last_error());
      goto done;
    }
    opened++;
  }

  {
    uint64_t overflow_handle = 0;
    status = aqli_edge_runtime_open_model(format, "memory://capacity-overflow",
                                          &overflow_handle);
    if (status != AQLI_EDGE_ERROR_INVALID_ARGUMENT || overflow_handle != 0) {
      fprintf(stderr, "session table did not reject capacity overflow\n");
      goto done;
    }
  }

  /* Closing one slot must not affect any other active handle. */
  if (aqli_edge_runtime_close_model(handles[0]) != AQLI_EDGE_OK) {
    fprintf(stderr, "capacity session close failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  handles[0] = 0;
  opened--;
  {
    uint64_t replacement = 0;
    status = aqli_edge_runtime_open_model(format, "memory://capacity-reused",
                                          &replacement);
    if (status != AQLI_EDGE_OK || replacement == 0) {
      fprintf(stderr, "released session slot was not reusable: %s\n",
              aqli_edge_runtime_last_error());
      goto done;
    }
    handles[0] = replacement;
    opened++;
  }

  exit_code = 0;
  puts("model session lifecycle contract passed");

done:
  for (i = 0; i < EXPECTED_SESSION_CAPACITY; i++) {
    if (handles[i] != 0) {
      if (aqli_edge_runtime_close_model(handles[i]) != AQLI_EDGE_OK) {
        fprintf(stderr, "cleanup failed for session %zu: %s\n", i,
                aqli_edge_runtime_last_error());
        exit_code = 1;
      }
      handles[i] = 0;
    }
  }
  (void)opened;
  return exit_code;
}
