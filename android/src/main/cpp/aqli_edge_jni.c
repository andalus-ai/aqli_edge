#include <jni.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

#include "aqli_edge_runtime.h"

static int last_run_status = AQLI_EDGE_OK;
static char last_bridge_error[256];
// Android calls can arrive from different Flutter isolates; keep native model
// lifecycle operations serialized while the cached handle is in use.
static pthread_mutex_t cached_model_mutex = PTHREAD_MUTEX_INITIALIZER;
static uint64_t cached_model_handle = 0;
static char cached_model_format[64];
static char cached_model_path[2048];

static void clear_bridge_error(void) { last_bridge_error[0] = '\0'; }

static void set_bridge_error(const char *message) {
  if (message == NULL) {
    clear_bridge_error();
    return;
  }
  snprintf(last_bridge_error, sizeof(last_bridge_error), "%s", message);
}

static const char *last_error_text(void) {
  if (last_bridge_error[0] != '\0') {
    return last_bridge_error;
  }
  return aqli_edge_runtime_last_error();
}

static jstring new_utf(JNIEnv *env, const char *value) {
  return (*env)->NewStringUTF(env, value == NULL ? "" : value);
}

static const char *required_utf_chars(JNIEnv *env, jstring value,
                                      const char *name) {
  char message[128];
  const char *chars;

  if (value == NULL) {
    snprintf(message, sizeof(message), "%s is required", name);
    set_bridge_error(message);
    last_run_status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
    return NULL;
  }

  chars = (*env)->GetStringUTFChars(env, value, NULL);
  if (chars == NULL) {
    if ((*env)->ExceptionCheck(env)) {
      (*env)->ExceptionClear(env);
    }
    snprintf(message, sizeof(message), "failed to read %s", name);
    set_bridge_error(message);
    last_run_status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }
  return chars;
}

static const char *optional_utf_chars(JNIEnv *env, jstring value,
                                      const char *name) {
  char message[128];
  const char *chars;

  if (value == NULL) {
    return NULL;
  }

  chars = (*env)->GetStringUTFChars(env, value, NULL);
  if (chars == NULL) {
    if ((*env)->ExceptionCheck(env)) {
      (*env)->ExceptionClear(env);
    }
    snprintf(message, sizeof(message), "failed to read %s", name);
    set_bridge_error(message);
    last_run_status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }
  return chars;
}

static char *allocate_output_buffer(size_t out_len, const char *label,
                                    int *status) {
  char message[160];
  char *buffer;

  if (out_len == 0) {
    snprintf(message, sizeof(message), "%s output buffer length is empty",
             label);
    set_bridge_error(message);
    if (status != NULL) {
      *status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
    }
    return NULL;
  }

  buffer = (char *)malloc(out_len);
  if (buffer == NULL) {
    snprintf(message, sizeof(message), "failed to allocate %s output buffer",
             label);
    set_bridge_error(message);
    if (status != NULL) {
      *status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
    }
  }
  return buffer;
}

static void close_cached_model_unlocked(void) {
  if (cached_model_handle != 0) {
    aqli_edge_runtime_close_model(cached_model_handle);
    cached_model_handle = 0;
    cached_model_format[0] = '\0';
    cached_model_path[0] = '\0';
  }
}

static void close_cached_model(void) {
  pthread_mutex_lock(&cached_model_mutex);
  close_cached_model_unlocked();
  pthread_mutex_unlock(&cached_model_mutex);
}

static int cached_model_handle_for_locked(const char *format,
                                          const char *model_path,
                                          uint64_t *out_handle) {
  int status;
  uint64_t handle = 0;

  if (out_handle == NULL) {
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }
  if (format == NULL || model_path == NULL) {
    set_bridge_error("format and modelPath are required");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  if (cached_model_handle != 0 &&
      strcmp(cached_model_format, format) == 0 &&
      strcmp(cached_model_path, model_path) == 0) {
    *out_handle = cached_model_handle;
    return AQLI_EDGE_OK;
  }

  close_cached_model_unlocked();
  status = aqli_edge_runtime_open_model(format, model_path, &handle);
  if (status == AQLI_EDGE_OK) {
    cached_model_handle = handle;
    snprintf(cached_model_format, sizeof(cached_model_format), "%s", format);
    snprintf(cached_model_path, sizeof(cached_model_path), "%s", model_path);
    *out_handle = handle;
  }
  return status;
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeVersion(
    JNIEnv *env, jobject self) {
  (void)self;
  return new_utf(env, aqli_edge_runtime_version());
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeProfileJson(
    JNIEnv *env, jobject self) {
  (void)self;
  return new_utf(env, aqli_edge_runtime_profile_json());
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeDelegatesJson(
    JNIEnv *env, jobject self) {
  (void)self;
  return new_utf(env, aqli_edge_runtime_delegates_json());
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeBuildProfile(
    JNIEnv *env, jobject self) {
  (void)self;
  return new_utf(env, aqli_edge_runtime_build_profile());
}

JNIEXPORT jint JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeLastStatus(JNIEnv *env,
                                                                jobject self) {
  (void)env;
  (void)self;
  return last_run_status;
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeLastError(JNIEnv *env,
                                                               jobject self) {
  (void)self;
  return new_utf(env, last_error_text());
}

JNIEXPORT void JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeCloseModelCache(
    JNIEnv *env, jobject self) {
  (void)env;
  (void)self;
  close_cached_model();
  last_run_status = AQLI_EDGE_OK;
  clear_bridge_error();
}

JNIEXPORT void JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeWarmModel(
    JNIEnv *env, jobject self, jstring format, jstring model_path,
    jstring mode) {
  const char *format_chars = NULL;
  const char *model_path_chars = NULL;
  const char *mode_chars = NULL;
  uint64_t handle = 0;

  (void)self;
  clear_bridge_error();

  format_chars = required_utf_chars(env, format, "format");
  model_path_chars = required_utf_chars(env, model_path, "modelPath");
  mode_chars = required_utf_chars(env, mode, "mode");
  if (format_chars != NULL && model_path_chars != NULL && mode_chars != NULL) {
    pthread_mutex_lock(&cached_model_mutex);
    last_run_status =
        cached_model_handle_for_locked(format_chars, model_path_chars, &handle);
    if (last_run_status == AQLI_EDGE_OK) {
      last_run_status = aqli_edge_runtime_warm_model(handle, mode_chars);
    }
    pthread_mutex_unlock(&cached_model_mutex);
  }
  if (format_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, format, format_chars);
  }
  if (model_path_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, model_path, model_path_chars);
  }
  if (mode_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, mode, mode_chars);
  }
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeProbeModel(
    JNIEnv *env, jobject self, jstring format, jstring model_path,
    jstring mode) {
  const char *format_chars = NULL;
  const char *model_path_chars = NULL;
  const char *mode_chars = NULL;
  size_t out_len = 0;
  char *out_json = NULL;
  int status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  jstring result;

  (void)self;
  clear_bridge_error();

  format_chars = required_utf_chars(env, format, "format");
  model_path_chars = required_utf_chars(env, model_path, "modelPath");
  mode_chars = required_utf_chars(env, mode, "mode");
  if (format_chars == NULL || model_path_chars == NULL || mode_chars == NULL) {
    goto done;
  }

  status = aqli_edge_runtime_probe_model(format_chars, model_path_chars,
                                           mode_chars, NULL, &out_len);
  if (status == AQLI_EDGE_ERROR_BUFFER_TOO_SMALL) {
    out_json = allocate_output_buffer(out_len, "probe", &status);
    if (out_json != NULL) {
      status = aqli_edge_runtime_probe_model(format_chars, model_path_chars,
                                               mode_chars, out_json, &out_len);
    }
  }

done:
  if (status == AQLI_EDGE_OK && out_json != NULL) {
    result = new_utf(env, out_json);
  } else {
    result = new_utf(env, last_error_text());
  }
  last_run_status = status;

  free(out_json);
  if (format_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, format, format_chars);
  }
  if (model_path_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, model_path, model_path_chars);
  }
  if (mode_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, mode, mode_chars);
  }
  return result;
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeAdapterDiagnostics(
    JNIEnv *env, jobject self, jstring format, jstring model_path,
    jstring mode) {
  const char *format_chars = NULL;
  const char *model_path_chars = NULL;
  const char *mode_chars = NULL;
  size_t out_len = 0;
  char *out_json = NULL;
  int status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  jstring result;

  (void)self;
  clear_bridge_error();

  format_chars = required_utf_chars(env, format, "format");
  model_path_chars = required_utf_chars(env, model_path, "modelPath");
  mode_chars = required_utf_chars(env, mode, "mode");
  if (format_chars == NULL || model_path_chars == NULL || mode_chars == NULL) {
    goto done;
  }

  status = aqli_edge_runtime_adapter_diagnostics(
      format_chars, model_path_chars, mode_chars, NULL, &out_len);
  if (status == AQLI_EDGE_ERROR_BUFFER_TOO_SMALL) {
    out_json = allocate_output_buffer(out_len, "adapter diagnostics", &status);
    if (out_json != NULL) {
      status = aqli_edge_runtime_adapter_diagnostics(
          format_chars, model_path_chars, mode_chars, out_json, &out_len);
    }
  }

done:
  if (status == AQLI_EDGE_OK && out_json != NULL) {
    result = new_utf(env, out_json);
  } else {
    result = new_utf(env, last_error_text());
  }
  last_run_status = status;

  free(out_json);
  if (format_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, format, format_chars);
  }
  if (model_path_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, model_path, model_path_chars);
  }
  if (mode_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, mode, mode_chars);
  }
  return result;
}

static jstring run_operation(JNIEnv *env, jobject self, jstring format,
                             jstring model_path, jstring prompt, jstring mode,
                             jstring voice, jstring output_path,
                             jint max_generated_tokens) {
  const char *format_chars = NULL;
  const char *model_path_chars = NULL;
  const char *prompt_chars = NULL;
  const char *mode_chars = NULL;
  const char *voice_chars = NULL;
  const char *output_path_chars = NULL;
  uint64_t handle = 0;
  size_t out_len = 0;
  char *out_text = NULL;
  int status = AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  jstring result;

  (void)self;
  clear_bridge_error();

  format_chars = required_utf_chars(env, format, "format");
  model_path_chars = required_utf_chars(env, model_path, "modelPath");
  prompt_chars = required_utf_chars(env, prompt, "prompt");
  mode_chars = required_utf_chars(env, mode, "mode");
  voice_chars = optional_utf_chars(env, voice, "voice");
  output_path_chars = optional_utf_chars(env, output_path, "outputPath");
  if (format_chars == NULL || model_path_chars == NULL ||
      prompt_chars == NULL || mode_chars == NULL ||
      last_bridge_error[0] != '\0') {
    goto done;
  }

  pthread_mutex_lock(&cached_model_mutex);
  status =
      cached_model_handle_for_locked(format_chars, model_path_chars, &handle);
  if (status == AQLI_EDGE_OK) {
    status = aqli_edge_runtime_run_operation(
        handle, prompt_chars, mode_chars, voice_chars, output_path_chars,
        (int)max_generated_tokens, NULL, &out_len);
  }
  if (status == AQLI_EDGE_ERROR_BUFFER_TOO_SMALL) {
    out_text = allocate_output_buffer(out_len, "inference", &status);
    if (out_text != NULL) {
      status = aqli_edge_runtime_run_operation(
          handle, prompt_chars, mode_chars, voice_chars, output_path_chars,
          (int)max_generated_tokens, out_text, &out_len);
    }
  }
  pthread_mutex_unlock(&cached_model_mutex);

done:
  if (status == AQLI_EDGE_OK && out_text != NULL) {
    result = new_utf(env, out_text);
  } else {
    result = new_utf(env, last_error_text());
  }
  last_run_status = status;

  free(out_text);
  if (format_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, format, format_chars);
  }
  if (model_path_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, model_path, model_path_chars);
  }
  if (prompt_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, prompt, prompt_chars);
  }
  if (mode_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, mode, mode_chars);
  }
  if (voice_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, voice, voice_chars);
  }
  if (output_path_chars != NULL) {
    (*env)->ReleaseStringUTFChars(env, output_path, output_path_chars);
  }
  return result;
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRunOperation(
    JNIEnv *env, jobject self, jstring format, jstring model_path,
    jstring prompt, jstring mode, jstring voice, jstring output_path,
    jint max_generated_tokens) {
  return run_operation(env, self, format, model_path, prompt, mode, voice,
                       output_path, max_generated_tokens);
}

JNIEXPORT jstring JNICALL
Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRunText(
    JNIEnv *env, jobject self, jstring format, jstring model_path,
    jstring prompt, jstring mode, jstring voice, jstring output_path,
    jint max_generated_tokens) {
  return run_operation(env, self, format, model_path, prompt, mode, voice,
                       output_path, max_generated_tokens);
}
