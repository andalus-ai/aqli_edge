#include "aqli_edge_runtime.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int first_csv_value(const char *csv, char *out, size_t out_len) {
  const char *end;
  size_t len;

  if (csv == NULL || csv[0] == '\0' || out == NULL || out_len == 0) {
    return 0;
  }

  end = strchr(csv, ',');
  len = end == NULL ? strlen(csv) : (size_t)(end - csv);
  if (len == 0 || len >= out_len) {
    return 0;
  }

  memcpy(out, csv, len);
  out[len] = '\0';
  return 1;
}

int main(void) {
  char format[64];
  const char *delegates_json;
  uint64_t handle = 0;
  size_t output_len = 0;
  size_t probe_len = 0;
  size_t diagnostics_len = 0;
  char *output = NULL;
  char *probe_json = NULL;
  char *diagnostics_json = NULL;
  const char *vision_input_path = "/tmp/aqli_edge_runtime_smoke_frame.png";
  char vision_prompt[256];
  int status;
  int exit_code = 1;

  if (!first_csv_value(aqli_edge_runtime_model_formats_csv(), format,
                       sizeof(format))) {
    fprintf(stderr, "missing model format in runtime profile\n");
    return 1;
  }

  if (!aqli_edge_runtime_supports_format(format)) {
    fprintf(stderr, "runtime does not support its first model format: %s\n",
            format);
    return 1;
  }

  if (!aqli_edge_runtime_supports_feature("text")) {
    fprintf(stderr, "runtime does not support text feature\n");
    return 1;
  }

  delegates_json = aqli_edge_runtime_delegates_json();
  if (delegates_json == NULL ||
      strstr(delegates_json, "\"name\":\"aqli-edge-bridge\"") == NULL ||
      strstr(delegates_json, "\"kind\":\"litert\"") == NULL ||
      strstr(delegates_json, "\"kind\":\"onnx\"") == NULL) {
    fprintf(stderr, "unexpected delegates json: %s\n",
            delegates_json == NULL ? "(null)" : delegates_json);
    return 1;
  }

  status = aqli_edge_runtime_open_model(format, "memory://smoke-model",
                                          &handle);
  if (status != AQLI_EDGE_OK || handle == 0) {
    fprintf(stderr, "open_model failed: %s\n",
            aqli_edge_runtime_last_error());
    return 1;
  }
  status = aqli_edge_runtime_warm_model(handle, "text");
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "warm_model failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }

  status = aqli_edge_runtime_probe_model(format, "memory://smoke-model",
                                           "text", NULL, &probe_len);
  if (status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || probe_len == 0) {
    fprintf(stderr, "probe_model did not report required buffer size\n");
    goto done;
  }
  probe_json = (char *)calloc(probe_len, sizeof(char));
  if (probe_json == NULL) {
    fprintf(stderr, "failed to allocate probe buffer\n");
    goto done;
  }
  status = aqli_edge_runtime_probe_model(format, "memory://smoke-model",
                                           "text", probe_json, &probe_len);
  if (status != AQLI_EDGE_OK || strstr(probe_json, "\"ready\":true") == NULL ||
      strstr(probe_json, "\"delegateName\":\"aqli-edge-bridge\"") == NULL) {
    fprintf(stderr, "unexpected probe output: %s\n", probe_json);
    goto done;
  }

  status = aqli_edge_runtime_adapter_diagnostics(
      format, "memory://smoke-model", "text", NULL, &diagnostics_len);
  if (status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || diagnostics_len == 0) {
    fprintf(stderr, "adapter diagnostics did not report required buffer size\n");
    goto done;
  }
  diagnostics_json = (char *)calloc(diagnostics_len, sizeof(char));
  if (diagnostics_json == NULL) {
    fprintf(stderr, "failed to allocate diagnostics buffer\n");
    goto done;
  }
  status = aqli_edge_runtime_adapter_diagnostics(
      format, "memory://smoke-model", "text", diagnostics_json,
      &diagnostics_len);
  if (status != AQLI_EDGE_OK ||
      strstr(diagnostics_json, "\"adapterRunnable\":true") == NULL ||
      strstr(diagnostics_json, "\"nextStep\":\"Adapter is ready.\"") == NULL) {
    fprintf(stderr, "unexpected diagnostics output: %s\n", diagnostics_json);
    goto done;
  }

  status = aqli_edge_runtime_infer(handle, "hello edge", "text", NULL, NULL,
                                     NULL, &output_len);
  if (status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || output_len == 0) {
    fprintf(stderr, "infer did not report required buffer size\n");
    goto done;
  }

  output = (char *)calloc(output_len, sizeof(char));
  if (output == NULL) {
    fprintf(stderr, "failed to allocate output buffer\n");
    goto done;
  }

  status = aqli_edge_runtime_infer(handle, "hello edge", "text", NULL, NULL,
                                     output, &output_len);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "infer failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }

  if (strstr(output, "aqli_edge native bridge accepted prompt") == NULL ||
      strstr(output, "format=") == NULL || strstr(output, "mode=text") == NULL) {
    fprintf(stderr, "unexpected output: %s\n", output);
    goto done;
  }

  free(output);
  output = NULL;
  output_len = 0;
  status = aqli_edge_runtime_run_operation(handle, "hello operation", "text",
                                             NULL, NULL, 2, NULL, &output_len);
  if (status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || output_len == 0) {
    fprintf(stderr, "run_operation did not report required buffer size\n");
    goto done;
  }
  output = (char *)calloc(output_len, sizeof(char));
  if (output == NULL) {
    fprintf(stderr, "failed to allocate operation output buffer\n");
    goto done;
  }
  status = aqli_edge_runtime_run_operation(handle, "hello operation", "text",
                                             NULL, NULL, 2, output, &output_len);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "run_operation failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  if (strstr(output, "aqli_edge native bridge accepted prompt") == NULL ||
      strstr(output, "mode=text") == NULL) {
    fprintf(stderr, "unexpected run_operation output: %s\n", output);
    goto done;
  }

  free(output);
  output = NULL;
  output_len = 0;
  {
    FILE *vision_input = fopen(vision_input_path, "wb");
    if (vision_input == NULL) {
      fprintf(stderr, "failed to create vision smoke input\n");
      goto done;
    }
    fputs("img", vision_input);
    fclose(vision_input);
  }
  snprintf(vision_prompt, sizeof(vision_prompt), "image: %s\nprompt: describe",
           vision_input_path);
  status = aqli_edge_runtime_run_operation(
      handle, vision_prompt, "vision", NULL, NULL, 2, NULL, &output_len);
  if (status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || output_len == 0) {
    fprintf(stderr, "vision run_operation did not report required buffer size\n");
    goto done;
  }
  output = (char *)calloc(output_len, sizeof(char));
  if (output == NULL) {
    fprintf(stderr, "failed to allocate vision operation output buffer\n");
    goto done;
  }
  status = aqli_edge_runtime_run_operation(
      handle, vision_prompt, "vision", NULL, NULL, 2, output, &output_len);
  if (status != AQLI_EDGE_OK) {
    fprintf(stderr, "vision run_operation failed: %s\n",
            aqli_edge_runtime_last_error());
    goto done;
  }
  if (strstr(output, "mode=vision") == NULL ||
      strstr(output, "inputPath=/tmp/aqli_edge_runtime_smoke_frame.png") ==
          NULL ||
      strstr(output, "inputPrompt=describe") == NULL ||
      strstr(output, "inputKind=image") == NULL ||
      strstr(output, "inputReadable=true") == NULL ||
      strstr(output, "inputBytes=3") == NULL) {
    fprintf(stderr, "unexpected vision run_operation output: %s\n", output);
    goto done;
  }

  {
    const char *file_probe_path = getenv("AQLI_EDGE_NATIVE_PROBE_MODEL");
    if (file_probe_path != NULL && file_probe_path[0] != '\0') {
      size_t file_probe_len = 0;
      char *file_probe_json = NULL;
      status = aqli_edge_runtime_probe_model(format, file_probe_path, "text",
                                               NULL, &file_probe_len);
      if (status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL ||
          file_probe_len == 0) {
        fprintf(stderr, "file probe did not report required buffer size\n");
        goto done;
      }
      file_probe_json = (char *)calloc(file_probe_len, sizeof(char));
      if (file_probe_json == NULL) {
        fprintf(stderr, "failed to allocate file probe buffer\n");
        goto done;
      }
      status = aqli_edge_runtime_probe_model(format, file_probe_path, "text",
                                               file_probe_json,
                                               &file_probe_len);
      if (status != AQLI_EDGE_OK) {
        fprintf(stderr, "file probe failed: %s\n",
                aqli_edge_runtime_last_error());
        free(file_probe_json);
        goto done;
      }
      if (strstr(file_probe_json, "\"modelContainer\":\"litertlm\"") == NULL ||
          strstr(file_probe_json, "\"modelSegmentCount\":0") != NULL ||
          strstr(file_probe_json, "did not expose a TFL3 segment") != NULL) {
        fprintf(stderr, "unexpected file probe output: %s\n", file_probe_json);
        free(file_probe_json);
        goto done;
      }
      fprintf(stdout, "file probe output: %s\n", file_probe_json);
      free(file_probe_json);
    }
  }

  exit_code = 0;

done:
  free(probe_json);
  free(diagnostics_json);
  free(output);
  remove(vision_input_path);
  if (handle != 0 &&
      aqli_edge_runtime_close_model(handle) != AQLI_EDGE_OK) {
    fprintf(stderr, "close_model failed: %s\n",
            aqli_edge_runtime_last_error());
    exit_code = 1;
  }
  return exit_code;
}
