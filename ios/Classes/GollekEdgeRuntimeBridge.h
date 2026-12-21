#ifndef AQLI_EDGE_RUNTIME_BRIDGE_H_
#define AQLI_EDGE_RUNTIME_BRIDGE_H_

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
  AQLI_EDGE_OK = 0,
  AQLI_EDGE_ERROR_INVALID_ARGUMENT = 1,
  AQLI_EDGE_ERROR_UNSUPPORTED_FORMAT = 2,
  AQLI_EDGE_ERROR_BUFFER_TOO_SMALL = 3,
  AQLI_EDGE_ERROR_BACKEND_NOT_LINKED = 4,
  AQLI_EDGE_ERROR_UNSUPPORTED_FEATURE = 5,
  AQLI_EDGE_ERROR_DELEGATE_NOT_READY = 6
};

const char *aqli_edge_runtime_version(void);
const char *aqli_edge_runtime_profile_json(void);
const char *aqli_edge_runtime_model_formats_csv(void);
const char *aqli_edge_runtime_mobile_features_csv(void);
const char *aqli_edge_runtime_build_profile(void);
const char *aqli_edge_runtime_delegates_json(void);
const char *aqli_edge_runtime_last_error(void);

int aqli_edge_runtime_open_model(const char *format,
                                   const char *model_path,
                                   uint64_t *out_handle);
int aqli_edge_runtime_close_model(uint64_t handle);
int aqli_edge_runtime_warm_model(uint64_t handle,
                                   const char *mode);
int aqli_edge_runtime_probe_model(const char *format,
                                    const char *model_path,
                                    const char *mode,
                                    char *out_json,
                                    size_t *inout_json_len);
int aqli_edge_runtime_adapter_diagnostics(const char *format,
                                            const char *model_path,
                                            const char *mode,
                                            char *out_json,
                                            size_t *inout_json_len);
int aqli_edge_runtime_infer(uint64_t handle,
                              const char *prompt,
                              const char *mode,
                              const char *voice,
                              const char *output_path,
                              char *out_text,
                              size_t *inout_text_len);
int aqli_edge_runtime_infer_with_options(uint64_t handle,
                                           const char *prompt,
                                           const char *mode,
                                           const char *voice,
                                           const char *output_path,
                                           int max_generated_tokens,
                                           char *out_text,
                                           size_t *inout_text_len);
int aqli_edge_runtime_run_operation(uint64_t handle,
                                      const char *prompt,
                                      const char *mode,
                                      const char *voice,
                                      const char *output_path,
                                      int max_generated_tokens,
                                      char *out_text,
                                      size_t *inout_text_len);
int aqli_edge_runtime_infer_text(uint64_t handle,
                                   const char *prompt,
                                   char *out_text,
                                   size_t *inout_text_len);

#ifdef __cplusplus
}
#endif

#endif  // AQLI_EDGE_RUNTIME_BRIDGE_H_
