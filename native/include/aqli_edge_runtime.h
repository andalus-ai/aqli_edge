#ifndef AQLI_EDGE_RUNTIME_H_
#define AQLI_EDGE_RUNTIME_H_

#include <stddef.h>
#include <stdint.h>

#if defined(_WIN32)
#if defined(AQLI_EDGE_RUNTIME_BUILD)
#define AQLI_EDGE_EXPORT __declspec(dllexport)
#else
#define AQLI_EDGE_EXPORT __declspec(dllimport)
#endif
#else
#define AQLI_EDGE_EXPORT __attribute__((visibility("default")))
#endif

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

AQLI_EDGE_EXPORT const char *aqli_edge_runtime_version(void);
AQLI_EDGE_EXPORT const char *aqli_edge_runtime_profile_json(void);
AQLI_EDGE_EXPORT const char *aqli_edge_runtime_model_formats_csv(void);
AQLI_EDGE_EXPORT const char *aqli_edge_runtime_mobile_features_csv(void);
AQLI_EDGE_EXPORT const char *aqli_edge_runtime_build_profile(void);
AQLI_EDGE_EXPORT const char *aqli_edge_runtime_delegates_json(void);
AQLI_EDGE_EXPORT const char *aqli_edge_runtime_last_error(void);
/* Set an absolute, readable LiteRT dynamic-library path before model loading.
 * Pass NULL or an empty string to clear the override. */
AQLI_EDGE_EXPORT int aqli_edge_runtime_set_litert_library_path(const char *path);
/* Check the configured LiteRT library can load and exports the invocation API.
 * This does not load a model or verify inference/offline readiness. */
AQLI_EDGE_EXPORT int aqli_edge_runtime_check_litert_library(
    char *out_message, size_t message_capacity);

AQLI_EDGE_EXPORT int aqli_edge_runtime_supports_format(const char *format);
AQLI_EDGE_EXPORT int
aqli_edge_runtime_supports_feature(const char *feature);

AQLI_EDGE_EXPORT int aqli_edge_runtime_open_model(const char *format,
                                                      const char *model_path,
                                                      uint64_t *out_handle);
AQLI_EDGE_EXPORT int aqli_edge_runtime_close_model(uint64_t handle);
AQLI_EDGE_EXPORT int aqli_edge_runtime_warm_model(uint64_t handle,
                                                      const char *mode);

AQLI_EDGE_EXPORT int aqli_edge_runtime_probe_model(const char *format,
                                                       const char *model_path,
                                                       const char *mode,
                                                       char *out_json,
                                                       size_t *inout_json_len);

AQLI_EDGE_EXPORT int aqli_edge_runtime_adapter_diagnostics(
    const char *format, const char *model_path, const char *mode,
    char *out_json, size_t *inout_json_len);

typedef void (*aqli_edge_token_callback)(const char *token_text, int token_id,
                                           int is_final, void *user_data);

AQLI_EDGE_EXPORT int aqli_edge_runtime_run_operation_streaming(
    uint64_t handle, const char *prompt, const char *mode, const char *voice,
    const char *output_path, int max_generated_tokens,
    aqli_edge_token_callback callback, void *user_data, char *out_text,
    size_t *inout_text_len);

AQLI_EDGE_EXPORT int aqli_edge_runtime_infer(uint64_t handle,
                                                 const char *prompt,
                                                 const char *mode,
                                                 const char *voice,
                                                 const char *output_path,
                                                 char *out_text,
                                                 size_t *inout_text_len);

AQLI_EDGE_EXPORT int aqli_edge_runtime_infer_with_options(
    uint64_t handle, const char *prompt, const char *mode, const char *voice,
    const char *output_path, int max_generated_tokens, char *out_text,
    size_t *inout_text_len);

AQLI_EDGE_EXPORT int aqli_edge_runtime_run_operation(
    uint64_t handle, const char *prompt, const char *mode, const char *voice,
    const char *output_path, int max_generated_tokens, char *out_text,
    size_t *inout_text_len);

AQLI_EDGE_EXPORT int aqli_edge_runtime_infer_text(uint64_t handle,
                                                      const char *prompt,
                                                      char *out_text,
                                                      size_t *inout_text_len);

#ifdef __cplusplus
}
#endif

#endif // AQLI_EDGE_RUNTIME_H_
