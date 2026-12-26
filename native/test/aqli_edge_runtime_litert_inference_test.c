#include "aqli_edge_runtime.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int streamed_tokens;

static void count_token(const char *text, int token_id, int is_final,
                        void *user_data) {
  (void)text;
  (void)token_id;
  (void)is_final;
  (void)user_data;
  streamed_tokens++;
}

static int contains_positive_count(const char *text, const char *key) {
  const char *value = strstr(text, key);
  char *end = NULL;
  long count;
  if (value == NULL) {
    return 0;
  }
  value += strlen(key);
  count = strtol(value, &end, 10);
  return end != value && count > 0;
}

int main(void) {
  const char *model_path = getenv("AQLI_EDGE_LITERT_TEST_MODEL");
  const char *prompt = getenv("AQLI_EDGE_LITERT_TEST_PROMPT");
  uint64_t handle = 0;
  size_t output_len = 0;
  char *output = NULL;
  int status;
  int exit_code = 1;

  if (model_path == NULL || model_path[0] == '\0') {
    puts("SKIP: set AQLI_EDGE_LITERT_TEST_MODEL to a locally provisioned, "
         "compatible LiteRT-LM model");
    return 77;
  }
  if (prompt == NULL || prompt[0] == '\0') {
    prompt = "Reply with the single word: ready";
  }

  status = aqli_edge_runtime_open_model("litert", model_path, &handle);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "LiteRT model open failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }

  status = aqli_edge_runtime_warm_model(handle, "text");
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "LiteRT model warm-up failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }

  status = aqli_edge_runtime_run_operation_streaming(
      handle, prompt, "text", NULL, NULL, 8, count_token, NULL, NULL,
      &output_len);
  if (status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || output_len == 0) {
    fprintf(stderr, "LiteRT inference sizing failed (%d): %s\n", status,
            aqli_edge_runtime_last_error());
    goto done;
  }

  output = (char *)calloc(output_len, sizeof(char));
  if (output == NULL) {
    fprintf(stderr, "could not allocate inference output buffer\n");
    goto done;
  }

  status = aqli_edge_runtime_run_operation_streaming(
      handle, prompt, "text", NULL, NULL, 8, count_token, NULL, output,
      &output_len);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "LiteRT inference failed (%d): %s\n", status,
            aqli_edge_runtime_last_error());
    goto done;
  }

  if (strstr(output, "aqli_edge LiteRT native greedy decode completed") ==
          NULL ||
      !contains_positive_count(output, "generatedTokenCount=")) {
    fprintf(stderr, "runtime did not return evidence of generated tokens: %s\n",
            output);
    goto done;
  }

  printf("LiteRT real inference passed; streamedCallbacks=%d\n", streamed_tokens);
  exit_code = 0;

done:
  free(output);
  if (handle != 0) {
    int close_status = aqli_edge_runtime_close_model(handle);
    if (close_status != AQLI_EDGE_OK) {
      fprintf(stderr, "LiteRT model close failed: %s\n",
              aqli_edge_runtime_last_error());
      exit_code = 1;
    }
  }
  return exit_code;
}
