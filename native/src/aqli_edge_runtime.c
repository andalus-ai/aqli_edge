#include "aqli_edge_runtime.h"

#include "aqli_edge_runtime_config.h"

#include <ctype.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#include <windows.h>
#else
#include <stdatomic.h>
#include <pthread.h>
#include <dirent.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#endif

#define AQLI_EDGE_RUNTIME_VERSION "0.1.0"
#define AQLI_EDGE_MAX_OPEN_MODELS 32
#define AQLI_EDGE_FORMAT_CAPACITY 32
#define AQLI_EDGE_MODEL_PATH_CAPACITY 1024
#define AQLI_EDGE_MAX_TFL3_SEGMENTS 32
#define AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS 64
#define AQLI_EDGE_LITERT_TENSOR_TYPE_BYTES 128
#define AQLI_EDGE_LITERT_LOCK_READ 0
#define AQLI_EDGE_LITERT_LOCK_WRITE 1
#define AQLI_EDGE_LITERT_DEFAULT_GENERATED_TOKENS 4
#define AQLI_EDGE_LITERT_MAX_GENERATED_TOKENS 32
#define AQLI_EDGE_PROMPT_TOKEN_PREVIEW_MAX 48
#define AQLI_EDGE_PROMPT_WORD_BYTES 128
#define AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES 160
#define AQLI_EDGE_PROMPT_WORD_CANDIDATES 6
#define AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS 48
#define AQLI_EDGE_TEXT_FILE_CACHE_SLOTS 8
#define AQLI_EDGE_TOKEN_ID_LOOKUP_CACHE_SLOTS 256
#define AQLI_EDGE_TOKEN_ID_LOOKUP_TOKEN_CAPACITY 192
#define AQLI_EDGE_TOKEN_TEXT_LOOKUP_CACHE_SLOTS 256
#define AQLI_EDGE_TOKEN_TEXT_LOOKUP_TOKEN_CAPACITY 192
#define AQLI_EDGE_TOKENIZER_INDEX_SLOTS 4
#define AQLI_EDGE_TOKENIZER_INDEX_MAX_ENTRIES 300000

#if defined(AQLI_EDGE_ENABLE_LITERT_RUNTIME)
#define AQLI_EDGE_LITERT_LINKED 1
#else
#define AQLI_EDGE_LITERT_LINKED 0
#endif

#if defined(AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION)
#define AQLI_EDGE_LITERT_RUNNABLE 1
#define AQLI_EDGE_LITERT_MESSAGE                                             \
  "LiteRT native text generation adapter is ready"
#elif AQLI_EDGE_LITERT_LINKED
#define AQLI_EDGE_LITERT_RUNNABLE 0
#define AQLI_EDGE_LITERT_MESSAGE                                             \
  "LiteRT native library is packaged; text generation adapter is not wired yet"
#else
#define AQLI_EDGE_LITERT_RUNNABLE 0
#define AQLI_EDGE_LITERT_MESSAGE                                             \
  "LiteRT native delegate is not linked into this runtime yet"
#endif

#if defined(AQLI_EDGE_ENABLE_ONNX_RUNTIME)
#define AQLI_EDGE_ONNX_LINKED 1
#else
#define AQLI_EDGE_ONNX_LINKED 0
#endif

#if defined(AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION)
#define AQLI_EDGE_ONNX_RUNNABLE 1
#define AQLI_EDGE_ONNX_MESSAGE "ONNX native text generation adapter is ready"
#elif AQLI_EDGE_ONNX_LINKED
#define AQLI_EDGE_ONNX_RUNNABLE 0
#define AQLI_EDGE_ONNX_MESSAGE                                               \
  "ONNX native library is packaged; text generation adapter is not wired yet"
#else
#define AQLI_EDGE_ONNX_RUNNABLE 0
#define AQLI_EDGE_ONNX_MESSAGE                                               \
  "ONNX native delegate is not linked into this runtime yet"
#endif

/* Diagnostics belong to the calling thread; concurrent callers must not
 * overwrite one another's error text. Session synchronization is separate. */
static _Thread_local char last_error[256] = "";

int aqli_edge_runtime_supports_format(const char *format);
int aqli_edge_runtime_supports_feature(const char *feature);

typedef struct AqliEdgeLiteRtDecodeContext AqliEdgeLiteRtDecodeContext;

static unsigned long long monotonic_millis(void) {
#if defined(_WIN32)
  LARGE_INTEGER frequency;
  LARGE_INTEGER counter;
  if (!QueryPerformanceFrequency(&frequency) ||
      !QueryPerformanceCounter(&counter) || frequency.QuadPart <= 0) {
    return 0;
  }
  return (unsigned long long)((counter.QuadPart * 1000ULL) /
                              frequency.QuadPart);
#else
  struct timespec timestamp;
  if (clock_gettime(CLOCK_MONOTONIC, &timestamp) != 0) {
    return 0;
  }
  return (unsigned long long)timestamp.tv_sec * 1000ULL +
         (unsigned long long)timestamp.tv_nsec / 1000000ULL;
#endif
}

typedef struct {
  int active;
  uint64_t handle;
  char format[AQLI_EDGE_FORMAT_CAPACITY];
  char model_path[AQLI_EDGE_MODEL_PATH_CAPACITY];
  AqliEdgeLiteRtDecodeContext *litert_decode_context;
  unsigned long long litert_decode_prepare_count;
  unsigned long long litert_decode_cache_hit_count;
} AqliEdgeModelSlot;

typedef struct {
  const char *name;
  const char *kind;
  const char *format;
  int linked;
  int runnable;
  const char *message;
} AqliEdgeDelegate;

typedef struct {
  int checked;
  int readable;
  int recognized;
  int native_loadable;
  int segment_count;
  int loadable_segment_index;
  unsigned long long loadable_segment_offset;
  unsigned long long loadable_segment_bytes;
  int signature_count;
  int graph_compiled;
  int graph_fully_accelerated;
  int graph_input_count;
  int graph_output_count;
  int graph_kv_cache_count;
  int graph_kv_cache_input_count;
  int graph_kv_cache_output_count;
  int graph_logits_output;
  int graph_token_input_count;
  int graph_embedding_input_count;
  int graph_per_layer_embedding_input_count;
  int graph_position_input_count;
  int graph_mask_input_count;
  int graph_param_input_count;
  int graph_decode_segment_index;
  int graph_embedder_segment_index;
  int graph_per_layer_segment_index;
  int graph_auxiliary_compiled;
  int graph_auxiliary_invoked;
  int graph_decode_compiled;
  int graph_decode_invoked;
  int graph_decode_greedy_token_id;
  unsigned long long graph_input_bytes;
  unsigned long long graph_output_bytes;
  unsigned long long graph_decode_segment_offset;
  unsigned long long graph_decode_segment_bytes;
  unsigned long long graph_embedder_segment_offset;
  unsigned long long graph_embedder_segment_bytes;
  unsigned long long graph_per_layer_segment_offset;
  unsigned long long graph_per_layer_segment_bytes;
  unsigned long long graph_auxiliary_output_bytes;
  unsigned long long graph_decode_output_bytes;
  unsigned long long graph_decode_logits_bytes;
  unsigned long long bytes;
  char container[32];
  char message[256];
  char signature_keys[256];
  char graph_layout[64];
  char graph_segments[256];
  char graph_message[256];
  char graph_auxiliary_message[256];
  char graph_decode_message[256];
  char graph_decode_top_token_ids[256];
  char graph_decode_top_logits[512];
  char graph_decode_top_token_texts[512];
  char tokenizer_path[1024];
  char generation_config_path[1024];
  char generation_stop_token_ids[128];
  char generation_stop_source[96];
  char graph_io_summary[512];
  char graph_decode_input_names[1536];
  char graph_decode_output_names[1536];
  char graph_invocation_plan[512];
} AqliEdgeModelInspection;

typedef struct {
  int checked;
  int readable;
  unsigned long long bytes;
  char kind[32];
  char message[128];
} AqliEdgeOperationInputInspection;

typedef struct {
  char path[AQLI_EDGE_MODEL_PATH_CAPACITY];
  unsigned long long bytes;
  long long modified_at;
} AqliEdgeFileSnapshot;

typedef struct {
  int valid;
  char path[AQLI_EDGE_MODEL_PATH_CAPACITY];
  unsigned long long bytes;
  long long modified_at;
  char *content;
  size_t content_len;
  unsigned long long last_used;
  int ref_count;
  int stale;
} AqliEdgeTextFileCache;

typedef struct {
  const char *content;
  size_t content_len;
  char *owned_content;
  AqliEdgeTextFileCache *cache_slot;
} AqliEdgeTextFileRead;

typedef struct {
  unsigned long long hits;
  unsigned long long misses;
  unsigned long long owned_reads;
  unsigned long long evictions;
  unsigned long long invalidations;
  int active_slots;
  int pinned_slots;
  int stale_slots;
  unsigned long long active_bytes;
} AqliEdgeTextFileCacheMetrics;

typedef struct {
  int valid;
  const char *content;
  char token[AQLI_EDGE_TOKEN_ID_LOOKUP_TOKEN_CAPACITY];
  int found;
  int token_id;
  unsigned long long last_used;
} AqliEdgeTokenIdLookupCache;

typedef struct {
  int valid;
  const char *content;
  int token_id;
  int found;
  int special_known;
  int special_token;
  char token[AQLI_EDGE_TOKEN_TEXT_LOOKUP_TOKEN_CAPACITY];
  unsigned long long last_used;
} AqliEdgeTokenTextLookupCache;

typedef struct {
  unsigned long long hits;
  unsigned long long misses;
  unsigned long long stores;
  unsigned long long evictions;
  int active_slots;
} AqliEdgeTokenIdLookupCacheMetrics;

typedef struct {
  unsigned long long hits;
  unsigned long long misses;
  unsigned long long stores;
  unsigned long long evictions;
  int active_slots;
} AqliEdgeTokenTextLookupCacheMetrics;

typedef struct {
  unsigned long long hits;
  unsigned long long misses;
  unsigned long long builds;
  unsigned long long evictions;
  int active_slots;
  unsigned long long active_entries;
  int truncated_slots;
} AqliEdgeTokenizerIndexCacheMetrics;

typedef struct {
  int token_id;
  char *token;
  int added_token;
  int special_token;
} AqliEdgeTokenizerIndexEntry;

typedef struct {
  const char *token;
  size_t entry_index;
} AqliEdgeTokenizerIndexTokenOrder;

typedef struct {
  int token_id;
  size_t entry_index;
} AqliEdgeTokenizerIndexIdOrder;

typedef struct {
  int valid;
  const char *content;
  AqliEdgeTokenizerIndexEntry *entries;
  AqliEdgeTokenizerIndexTokenOrder *token_order;
  AqliEdgeTokenizerIndexIdOrder *id_order;
  size_t entry_count;
  size_t entry_capacity;
  size_t max_token_bytes;
  int truncated;
  unsigned long long last_used;
} AqliEdgeTokenizerIndex;

typedef struct {
  int valid;
  char format[AQLI_EDGE_FORMAT_CAPACITY];
  char model_path[AQLI_EDGE_MODEL_PATH_CAPACITY];
  unsigned long long bytes;
  long long modified_at;
  AqliEdgeFileSnapshot tokenizer_file;
  AqliEdgeFileSnapshot generation_config_file;
  AqliEdgeFileSnapshot tokenizer_config_file;
  AqliEdgeFileSnapshot special_tokens_map_file;
  AqliEdgeModelInspection inspection;
} AqliEdgeModelInspectionCache;

static int find_companion_tokenizer_json(const char *model_path, char *out,
                                         size_t out_len);
static int litert_first_token_step_ready(
    const AqliEdgeModelInspection *inspection);
static void populate_model_generation_stop_info(
    const char *model_path, AqliEdgeModelInspection *inspection);
static void sibling_path(const char *path, const char *filename, char *out,
                         size_t out_len);
static int starts_with(const char *value, const char *prefix);

static AqliEdgeModelSlot open_models[AQLI_EDGE_MAX_OPEN_MODELS];
static AqliEdgeModelInspectionCache model_inspection_cache;
static AqliEdgeTextFileCache text_file_cache[AQLI_EDGE_TEXT_FILE_CACHE_SLOTS];
static AqliEdgeTokenIdLookupCache
    token_id_lookup_cache[AQLI_EDGE_TOKEN_ID_LOOKUP_CACHE_SLOTS];
static AqliEdgeTokenTextLookupCache
    token_text_lookup_cache[AQLI_EDGE_TOKEN_TEXT_LOOKUP_CACHE_SLOTS];
static AqliEdgeTokenizerIndex
    tokenizer_index_cache[AQLI_EDGE_TOKENIZER_INDEX_SLOTS];
static unsigned long long text_file_cache_tick;
static unsigned long long text_file_cache_hits;
static unsigned long long text_file_cache_misses;
static unsigned long long text_file_cache_owned_reads;
static unsigned long long text_file_cache_evictions;
static unsigned long long text_file_cache_invalidations;
static unsigned long long token_id_lookup_cache_tick;
static unsigned long long token_id_lookup_cache_hits;
static unsigned long long token_id_lookup_cache_misses;
static unsigned long long token_id_lookup_cache_stores;
static unsigned long long token_id_lookup_cache_evictions;
static unsigned long long token_text_lookup_cache_tick;
static unsigned long long token_text_lookup_cache_hits;
static unsigned long long token_text_lookup_cache_misses;
static unsigned long long token_text_lookup_cache_stores;
static unsigned long long token_text_lookup_cache_evictions;
static unsigned long long tokenizer_index_cache_tick;
static unsigned long long tokenizer_index_cache_hits;
static unsigned long long tokenizer_index_cache_misses;
static unsigned long long tokenizer_index_cache_builds;
static unsigned long long tokenizer_index_cache_evictions;
/* Process-wide cache metadata lock. Static initialization avoids a
 * first-use race and the OS mutex avoids an unbounded busy-spin while another
 * thread performs cache bookkeeping. This lock does not protect the session
 * table or model-inspection cache. */
#if defined(_WIN32)
static SRWLOCK text_file_cache_lock = SRWLOCK_INIT;
#else
static pthread_mutex_t text_file_cache_lock = PTHREAD_MUTEX_INITIALIZER;
#endif

static void lock_text_file_cache(void) {
#if defined(_WIN32)
  AcquireSRWLockExclusive(&text_file_cache_lock);
#else
  (void)pthread_mutex_lock(&text_file_cache_lock);
#endif
}

static void unlock_text_file_cache(void) {
#if defined(_WIN32)
  ReleaseSRWLockExclusive(&text_file_cache_lock);
#else
  (void)pthread_mutex_unlock(&text_file_cache_lock);
#endif
}

/* Inspection snapshots are copied under this lock. Filesystem metadata checks
 * and model inspection itself happen outside the critical section. */
#if defined(_WIN32)
static SRWLOCK model_inspection_cache_lock = SRWLOCK_INIT;
#else
static pthread_mutex_t model_inspection_cache_lock = PTHREAD_MUTEX_INITIALIZER;
#endif

static void lock_model_inspection_cache(void) {
#if defined(_WIN32)
  AcquireSRWLockExclusive(&model_inspection_cache_lock);
#else
  (void)pthread_mutex_lock(&model_inspection_cache_lock);
#endif
}

static void unlock_model_inspection_cache(void) {
#if defined(_WIN32)
  ReleaseSRWLockExclusive(&model_inspection_cache_lock);
#else
  (void)pthread_mutex_unlock(&model_inspection_cache_lock);
#endif
}


static unsigned long long unsigned_counter_delta(unsigned long long before,
                                                 unsigned long long after);
static int ensure_tokenizer_index_cached(const char *content);
static void clear_tokenizer_index_for_content_unlocked(const char *content);
static void clear_tokenizer_index_cache_unlocked(void);

static int token_id_lookup_cacheable(const char *content, const char *token) {
  return content != NULL && token != NULL && token[0] != '\0' &&
         strlen(token) < AQLI_EDGE_TOKEN_ID_LOOKUP_TOKEN_CAPACITY;
}

static void clear_token_id_lookup_cache_for_content_unlocked(
    const char *content) {
  size_t i;

  if (content == NULL) {
    return;
  }
  for (i = 0; i < AQLI_EDGE_TOKEN_ID_LOOKUP_CACHE_SLOTS; i++) {
    if (token_id_lookup_cache[i].valid &&
        token_id_lookup_cache[i].content == content) {
      memset(&token_id_lookup_cache[i], 0, sizeof(token_id_lookup_cache[i]));
    }
  }
}

static void clear_token_text_lookup_cache_for_content_unlocked(
    const char *content) {
  size_t i;

  if (content == NULL) {
    return;
  }
  for (i = 0; i < AQLI_EDGE_TOKEN_TEXT_LOOKUP_CACHE_SLOTS; i++) {
    if (token_text_lookup_cache[i].valid &&
        token_text_lookup_cache[i].content == content) {
      memset(&token_text_lookup_cache[i], 0,
             sizeof(token_text_lookup_cache[i]));
    }
  }
}

static void clear_token_id_lookup_cache_for_content(const char *content) {
  if (content == NULL) {
    return;
  }
  lock_text_file_cache();
  clear_token_id_lookup_cache_for_content_unlocked(content);
  clear_token_text_lookup_cache_for_content_unlocked(content);
  clear_tokenizer_index_for_content_unlocked(content);
  unlock_text_file_cache();
}

static void clear_token_id_lookup_cache_unlocked(void) {
  memset(token_id_lookup_cache, 0, sizeof(token_id_lookup_cache));
  memset(token_text_lookup_cache, 0, sizeof(token_text_lookup_cache));
  clear_tokenizer_index_cache_unlocked();
  token_id_lookup_cache_tick = 0;
  token_text_lookup_cache_tick = 0;
}

static int read_token_id_lookup_cache(const char *content, const char *token,
                                      int *out_found, int *out_id) {
  size_t i;

  if (out_found != NULL) {
    *out_found = 0;
  }
  if (out_id != NULL) {
    *out_id = -1;
  }
  if (!token_id_lookup_cacheable(content, token)) {
    return 0;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKEN_ID_LOOKUP_CACHE_SLOTS; i++) {
    if (token_id_lookup_cache[i].valid &&
        token_id_lookup_cache[i].content == content &&
        strcmp(token_id_lookup_cache[i].token, token) == 0) {
      token_id_lookup_cache[i].last_used = ++token_id_lookup_cache_tick;
      token_id_lookup_cache_hits++;
      if (out_found != NULL) {
        *out_found = token_id_lookup_cache[i].found;
      }
      if (out_id != NULL) {
        *out_id = token_id_lookup_cache[i].token_id;
      }
      unlock_text_file_cache();
      return 1;
    }
  }
  token_id_lookup_cache_misses++;
  unlock_text_file_cache();
  return 0;
}

static AqliEdgeTokenIdLookupCache *select_token_id_lookup_cache_slot(void) {
  AqliEdgeTokenIdLookupCache *oldest_slot = NULL;
  size_t i;

  for (i = 0; i < AQLI_EDGE_TOKEN_ID_LOOKUP_CACHE_SLOTS; i++) {
    if (!token_id_lookup_cache[i].valid) {
      return &token_id_lookup_cache[i];
    }
    if (oldest_slot == NULL ||
        token_id_lookup_cache[i].last_used < oldest_slot->last_used) {
      oldest_slot = &token_id_lookup_cache[i];
    }
  }
  return oldest_slot;
}

static void write_token_id_lookup_cache(const char *content, const char *token,
                                        int found, int token_id) {
  AqliEdgeTokenIdLookupCache *slot;
  size_t i;

  if (!token_id_lookup_cacheable(content, token)) {
    return;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKEN_ID_LOOKUP_CACHE_SLOTS; i++) {
    if (token_id_lookup_cache[i].valid &&
        token_id_lookup_cache[i].content == content &&
        strcmp(token_id_lookup_cache[i].token, token) == 0) {
      slot = &token_id_lookup_cache[i];
      slot->found = found ? 1 : 0;
      slot->token_id = found ? token_id : -1;
      slot->last_used = ++token_id_lookup_cache_tick;
      unlock_text_file_cache();
      return;
    }
  }
  slot = select_token_id_lookup_cache_slot();
  if (slot == NULL) {
    unlock_text_file_cache();
    return;
  }
  if (slot->valid) {
    token_id_lookup_cache_evictions++;
  }
  memset(slot, 0, sizeof(*slot));
  slot->valid = 1;
  slot->content = content;
  snprintf(slot->token, sizeof(slot->token), "%s", token);
  slot->found = found ? 1 : 0;
  slot->token_id = found ? token_id : -1;
  slot->last_used = ++token_id_lookup_cache_tick;
  token_id_lookup_cache_stores++;
  unlock_text_file_cache();
}

static int read_token_text_lookup_cache(const char *content, int token_id,
                                        int *out_found, char *out,
                                        size_t out_len, int *out_special_known,
                                        int *out_special) {
  size_t i;

  if (out_found != NULL) {
    *out_found = 0;
  }
  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (out_special_known != NULL) {
    *out_special_known = 0;
  }
  if (out_special != NULL) {
    *out_special = 0;
  }
  if (content == NULL || token_id < 0) {
    return 0;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKEN_TEXT_LOOKUP_CACHE_SLOTS; i++) {
    if (token_text_lookup_cache[i].valid &&
        token_text_lookup_cache[i].content == content &&
        token_text_lookup_cache[i].token_id == token_id) {
      token_text_lookup_cache[i].last_used = ++token_text_lookup_cache_tick;
      token_text_lookup_cache_hits++;
      if (out_found != NULL) {
        *out_found = token_text_lookup_cache[i].found;
      }
      if (out != NULL && out_len > 0 && token_text_lookup_cache[i].found) {
        snprintf(out, out_len, "%s", token_text_lookup_cache[i].token);
      }
      if (out_special_known != NULL) {
        *out_special_known = token_text_lookup_cache[i].special_known;
      }
      if (out_special != NULL) {
        *out_special = token_text_lookup_cache[i].special_token;
      }
      unlock_text_file_cache();
      return 1;
    }
  }
  token_text_lookup_cache_misses++;
  unlock_text_file_cache();
  return 0;
}

static AqliEdgeTokenTextLookupCache *select_token_text_lookup_cache_slot(
    void) {
  AqliEdgeTokenTextLookupCache *oldest_slot = NULL;
  size_t i;

  for (i = 0; i < AQLI_EDGE_TOKEN_TEXT_LOOKUP_CACHE_SLOTS; i++) {
    if (!token_text_lookup_cache[i].valid) {
      return &token_text_lookup_cache[i];
    }
    if (oldest_slot == NULL ||
        token_text_lookup_cache[i].last_used < oldest_slot->last_used) {
      oldest_slot = &token_text_lookup_cache[i];
    }
  }
  return oldest_slot;
}

static void write_token_text_lookup_cache(const char *content, int token_id,
                                          int found, const char *token,
                                          int special_known,
                                          int special_token) {
  AqliEdgeTokenTextLookupCache *slot;
  size_t i;

  if (content == NULL || token_id < 0) {
    return;
  }
  if (found && (token == NULL ||
                strlen(token) >=
                    AQLI_EDGE_TOKEN_TEXT_LOOKUP_TOKEN_CAPACITY)) {
    return;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKEN_TEXT_LOOKUP_CACHE_SLOTS; i++) {
    if (token_text_lookup_cache[i].valid &&
        token_text_lookup_cache[i].content == content &&
        token_text_lookup_cache[i].token_id == token_id) {
      slot = &token_text_lookup_cache[i];
      slot->found = found ? 1 : 0;
      slot->special_known = found && special_known ? 1 : 0;
      slot->special_token = slot->special_known && special_token ? 1 : 0;
      slot->token[0] = '\0';
      if (found) {
        snprintf(slot->token, sizeof(slot->token), "%s", token);
      }
      slot->last_used = ++token_text_lookup_cache_tick;
      unlock_text_file_cache();
      return;
    }
  }
  slot = select_token_text_lookup_cache_slot();
  if (slot == NULL) {
    unlock_text_file_cache();
    return;
  }
  if (slot->valid) {
    token_text_lookup_cache_evictions++;
  }
  memset(slot, 0, sizeof(*slot));
  slot->valid = 1;
  slot->content = content;
  slot->token_id = token_id;
  slot->found = found ? 1 : 0;
  slot->special_known = found && special_known ? 1 : 0;
  slot->special_token = slot->special_known && special_token ? 1 : 0;
  if (found) {
    snprintf(slot->token, sizeof(slot->token), "%s", token);
  }
  slot->last_used = ++token_text_lookup_cache_tick;
  token_text_lookup_cache_stores++;
  unlock_text_file_cache();
}

static void snapshot_token_id_lookup_cache_metrics(
    AqliEdgeTokenIdLookupCacheMetrics *metrics) {
  size_t i;

  if (metrics == NULL) {
    return;
  }
  memset(metrics, 0, sizeof(*metrics));
  lock_text_file_cache();
  metrics->hits = token_id_lookup_cache_hits;
  metrics->misses = token_id_lookup_cache_misses;
  metrics->stores = token_id_lookup_cache_stores;
  metrics->evictions = token_id_lookup_cache_evictions;
  for (i = 0; i < AQLI_EDGE_TOKEN_ID_LOOKUP_CACHE_SLOTS; i++) {
    if (token_id_lookup_cache[i].valid) {
      metrics->active_slots++;
    }
  }
  unlock_text_file_cache();
}

static void diff_token_id_lookup_cache_metrics(
    const AqliEdgeTokenIdLookupCacheMetrics *before,
    const AqliEdgeTokenIdLookupCacheMetrics *after,
    AqliEdgeTokenIdLookupCacheMetrics *delta) {
  if (delta == NULL) {
    return;
  }
  memset(delta, 0, sizeof(*delta));
  if (before == NULL || after == NULL) {
    return;
  }
  delta->hits = unsigned_counter_delta(before->hits, after->hits);
  delta->misses = unsigned_counter_delta(before->misses, after->misses);
  delta->stores = unsigned_counter_delta(before->stores, after->stores);
  delta->evictions =
      unsigned_counter_delta(before->evictions, after->evictions);
  delta->active_slots = after->active_slots;
}

static void format_token_id_lookup_cache_metrics_delta(
    char *out, size_t out_len,
    const AqliEdgeTokenIdLookupCacheMetrics *before,
    const AqliEdgeTokenIdLookupCacheMetrics *after) {
  AqliEdgeTokenIdLookupCacheMetrics delta;

  if (out == NULL || out_len == 0) {
    return;
  }
  diff_token_id_lookup_cache_metrics(before, after, &delta);
  snprintf(out, out_len,
           "hits:%llu/misses:%llu/stores:%llu/evictions:%llu/slots:%d",
           delta.hits, delta.misses, delta.stores, delta.evictions,
           delta.active_slots);
}

static void snapshot_token_text_lookup_cache_metrics(
    AqliEdgeTokenTextLookupCacheMetrics *metrics) {
  size_t i;

  if (metrics == NULL) {
    return;
  }
  memset(metrics, 0, sizeof(*metrics));
  lock_text_file_cache();
  metrics->hits = token_text_lookup_cache_hits;
  metrics->misses = token_text_lookup_cache_misses;
  metrics->stores = token_text_lookup_cache_stores;
  metrics->evictions = token_text_lookup_cache_evictions;
  for (i = 0; i < AQLI_EDGE_TOKEN_TEXT_LOOKUP_CACHE_SLOTS; i++) {
    if (token_text_lookup_cache[i].valid) {
      metrics->active_slots++;
    }
  }
  unlock_text_file_cache();
}

static void diff_token_text_lookup_cache_metrics(
    const AqliEdgeTokenTextLookupCacheMetrics *before,
    const AqliEdgeTokenTextLookupCacheMetrics *after,
    AqliEdgeTokenTextLookupCacheMetrics *delta) {
  if (delta == NULL) {
    return;
  }
  memset(delta, 0, sizeof(*delta));
  if (before == NULL || after == NULL) {
    return;
  }
  delta->hits = unsigned_counter_delta(before->hits, after->hits);
  delta->misses = unsigned_counter_delta(before->misses, after->misses);
  delta->stores = unsigned_counter_delta(before->stores, after->stores);
  delta->evictions =
      unsigned_counter_delta(before->evictions, after->evictions);
  delta->active_slots = after->active_slots;
}

static void format_token_text_lookup_cache_metrics_delta(
    char *out, size_t out_len,
    const AqliEdgeTokenTextLookupCacheMetrics *before,
    const AqliEdgeTokenTextLookupCacheMetrics *after) {
  AqliEdgeTokenTextLookupCacheMetrics delta;

  if (out == NULL || out_len == 0) {
    return;
  }
  diff_token_text_lookup_cache_metrics(before, after, &delta);
  snprintf(out, out_len,
           "hits:%llu/misses:%llu/stores:%llu/evictions:%llu/slots:%d",
           delta.hits, delta.misses, delta.stores, delta.evictions,
           delta.active_slots);
}

static void snapshot_tokenizer_index_cache_metrics(
    AqliEdgeTokenizerIndexCacheMetrics *metrics) {
  size_t i;

  if (metrics == NULL) {
    return;
  }
  memset(metrics, 0, sizeof(*metrics));
  lock_text_file_cache();
  metrics->hits = tokenizer_index_cache_hits;
  metrics->misses = tokenizer_index_cache_misses;
  metrics->builds = tokenizer_index_cache_builds;
  metrics->evictions = tokenizer_index_cache_evictions;
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid) {
      metrics->active_slots++;
      metrics->active_entries +=
          (unsigned long long)tokenizer_index_cache[i].entry_count;
      if (tokenizer_index_cache[i].truncated) {
        metrics->truncated_slots++;
      }
    }
  }
  unlock_text_file_cache();
}

static void diff_tokenizer_index_cache_metrics(
    const AqliEdgeTokenizerIndexCacheMetrics *before,
    const AqliEdgeTokenizerIndexCacheMetrics *after,
    AqliEdgeTokenizerIndexCacheMetrics *delta) {
  if (delta == NULL) {
    return;
  }
  memset(delta, 0, sizeof(*delta));
  if (before == NULL || after == NULL) {
    return;
  }
  delta->hits = unsigned_counter_delta(before->hits, after->hits);
  delta->misses = unsigned_counter_delta(before->misses, after->misses);
  delta->builds = unsigned_counter_delta(before->builds, after->builds);
  delta->evictions =
      unsigned_counter_delta(before->evictions, after->evictions);
  delta->active_slots = after->active_slots;
  delta->active_entries = after->active_entries;
  delta->truncated_slots = after->truncated_slots;
}

static void format_tokenizer_index_cache_metrics_delta(
    char *out, size_t out_len,
    const AqliEdgeTokenizerIndexCacheMetrics *before,
    const AqliEdgeTokenizerIndexCacheMetrics *after) {
  AqliEdgeTokenizerIndexCacheMetrics delta;

  if (out == NULL || out_len == 0) {
    return;
  }
  diff_tokenizer_index_cache_metrics(before, after, &delta);
  snprintf(out, out_len,
           "hits:%llu/misses:%llu/builds:%llu/evictions:%llu/slots:%d/"
           "entries:%llu/truncated:%d",
           delta.hits, delta.misses, delta.builds, delta.evictions,
           delta.active_slots, delta.active_entries, delta.truncated_slots);
}

static const AqliEdgeDelegate bridge_delegate = {
    "aqli-edge-bridge", "bridge", "*", 1, 1,
    "bridge smoke delegate is available"};
static const AqliEdgeDelegate litert_delegate = {
    "aqli-litert-native", "litert", "litert", AQLI_EDGE_LITERT_LINKED,
    AQLI_EDGE_LITERT_RUNNABLE, AQLI_EDGE_LITERT_MESSAGE};
static const AqliEdgeDelegate onnx_delegate = {
    "aqli-onnx-native", "onnx", "onnx", AQLI_EDGE_ONNX_LINKED,
    AQLI_EDGE_ONNX_RUNNABLE, AQLI_EDGE_ONNX_MESSAGE};

static char last_litert_loader_error[512] = "";
#if !defined(_WIN32)
#define AQLI_EDGE_LITERT_LIBRARY_PATH_CAPACITY 2048
static char configured_litert_library_path[AQLI_EDGE_LITERT_LIBRARY_PATH_CAPACITY] = "";
static atomic_flag configured_litert_library_path_lock = ATOMIC_FLAG_INIT;
#endif

static void clear_file_snapshot(AqliEdgeFileSnapshot *snapshot) {
  if (snapshot == NULL) {
    return;
  }
  snapshot->path[0] = '\0';
  snapshot->bytes = 0;
  snapshot->modified_at = 0;
}

static void clear_text_file_cache_slot(AqliEdgeTextFileCache *slot) {
  if (slot == NULL) {
    return;
  }
  if (slot->ref_count > 0) {
    slot->valid = 0;
    slot->stale = 1;
    return;
  }
  clear_token_id_lookup_cache_for_content_unlocked(slot->content);
  free(slot->content);
  memset(slot, 0, sizeof(*slot));
}

static void clear_tokenizer_text_cache(void) {
  size_t i;

  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TEXT_FILE_CACHE_SLOTS; i++) {
    clear_text_file_cache_slot(&text_file_cache[i]);
  }
  clear_token_id_lookup_cache_unlocked();
  text_file_cache_tick = 0;
  unlock_text_file_cache();
}

static void snapshot_text_file_cache_metrics(
    AqliEdgeTextFileCacheMetrics *metrics) {
  size_t i;

  if (metrics == NULL) {
    return;
  }
  memset(metrics, 0, sizeof(*metrics));
  lock_text_file_cache();
  metrics->hits = text_file_cache_hits;
  metrics->misses = text_file_cache_misses;
  metrics->owned_reads = text_file_cache_owned_reads;
  metrics->evictions = text_file_cache_evictions;
  metrics->invalidations = text_file_cache_invalidations;
  for (i = 0; i < AQLI_EDGE_TEXT_FILE_CACHE_SLOTS; i++) {
    if (text_file_cache[i].valid) {
      metrics->active_slots++;
      metrics->active_bytes += text_file_cache[i].bytes;
    }
    if (text_file_cache[i].ref_count > 0) {
      metrics->pinned_slots++;
    }
    if (text_file_cache[i].stale) {
      metrics->stale_slots++;
    }
  }
  unlock_text_file_cache();
}

static unsigned long long unsigned_counter_delta(unsigned long long before,
                                                 unsigned long long after) {
  return after >= before ? after - before : 0;
}

static void diff_text_file_cache_metrics(
    const AqliEdgeTextFileCacheMetrics *before,
    const AqliEdgeTextFileCacheMetrics *after,
    AqliEdgeTextFileCacheMetrics *delta) {
  if (delta == NULL) {
    return;
  }
  memset(delta, 0, sizeof(*delta));
  if (before == NULL || after == NULL) {
    return;
  }
  delta->hits = unsigned_counter_delta(before->hits, after->hits);
  delta->misses = unsigned_counter_delta(before->misses, after->misses);
  delta->owned_reads =
      unsigned_counter_delta(before->owned_reads, after->owned_reads);
  delta->evictions =
      unsigned_counter_delta(before->evictions, after->evictions);
  delta->invalidations =
      unsigned_counter_delta(before->invalidations, after->invalidations);
  delta->active_slots = after->active_slots;
  delta->pinned_slots = after->pinned_slots;
  delta->stale_slots = after->stale_slots;
  delta->active_bytes = after->active_bytes;
}

static void format_text_file_cache_metrics_value(
    char *out, size_t out_len, const AqliEdgeTextFileCacheMetrics *metrics) {
  if (out == NULL || out_len == 0) {
    return;
  }
  if (metrics == NULL) {
    out[0] = '\0';
    return;
  }
  snprintf(out, out_len,
           "hits:%llu/misses:%llu/owned:%llu/evictions:%llu/"
           "invalidations:%llu/slots:%d/pinned:%d/stale:%d/bytes:%llu",
           metrics->hits, metrics->misses, metrics->owned_reads,
           metrics->evictions, metrics->invalidations, metrics->active_slots,
           metrics->pinned_slots, metrics->stale_slots,
           metrics->active_bytes);
}

static void format_text_file_cache_metrics(char *out, size_t out_len) {
  AqliEdgeTextFileCacheMetrics metrics;

  if (out == NULL || out_len == 0) {
    return;
  }
  snapshot_text_file_cache_metrics(&metrics);
  format_text_file_cache_metrics_value(out, out_len, &metrics);
}

static void format_text_file_cache_metrics_delta(
    char *out, size_t out_len, const AqliEdgeTextFileCacheMetrics *before,
    const AqliEdgeTextFileCacheMetrics *after) {
  AqliEdgeTextFileCacheMetrics delta;

  if (out == NULL || out_len == 0) {
    return;
  }
  diff_text_file_cache_metrics(before, after, &delta);
  format_text_file_cache_metrics_value(out, out_len, &delta);
}

static void capture_file_snapshot(const char *path,
                                  AqliEdgeFileSnapshot *snapshot) {
  if (snapshot == NULL) {
    return;
  }
  clear_file_snapshot(snapshot);
#if !defined(_WIN32)
  if (path != NULL && path[0] != '\0') {
    struct stat stat_buffer;
    if (stat(path, &stat_buffer) == 0 && S_ISREG(stat_buffer.st_mode)) {
      snprintf(snapshot->path, sizeof(snapshot->path), "%s", path);
      snapshot->bytes = (unsigned long long)stat_buffer.st_size;
      snapshot->modified_at = (long long)stat_buffer.st_mtime;
    }
  }
#else
  (void)path;
#endif
}

static int file_snapshots_equal(const AqliEdgeFileSnapshot *left,
                                const AqliEdgeFileSnapshot *right) {
  if (left == NULL || right == NULL) {
    return 0;
  }
  return strcmp(left->path, right->path) == 0 && left->bytes == right->bytes &&
         left->modified_at == right->modified_at;
}

static void capture_generation_config_snapshot(
    const char *model_path, const char *tokenizer_path,
    AqliEdgeFileSnapshot *snapshot) {
  char candidate[2048];

  clear_file_snapshot(snapshot);
  if (model_path == NULL || model_path[0] == '\0') {
    return;
  }

  sibling_path(model_path, "generation_config.json", candidate,
               sizeof(candidate));
  capture_file_snapshot(candidate, snapshot);
  if (snapshot->path[0] != '\0') {
    return;
  }

  if (tokenizer_path != NULL && tokenizer_path[0] != '\0' &&
      strcmp(tokenizer_path, model_path) != 0) {
    sibling_path(tokenizer_path, "generation_config.json", candidate,
                 sizeof(candidate));
    capture_file_snapshot(candidate, snapshot);
  }
}

static void capture_tokenizer_sidecar_snapshot(
    const char *model_path, const char *tokenizer_path, const char *filename,
    AqliEdgeFileSnapshot *snapshot) {
  char candidate[2048];

  clear_file_snapshot(snapshot);
  if (model_path == NULL || model_path[0] == '\0' || filename == NULL ||
      filename[0] == '\0') {
    return;
  }

  sibling_path(model_path, filename, candidate, sizeof(candidate));
  capture_file_snapshot(candidate, snapshot);
  if (snapshot->path[0] != '\0') {
    return;
  }

  if (tokenizer_path != NULL && tokenizer_path[0] != '\0' &&
      strcmp(tokenizer_path, model_path) != 0) {
    sibling_path(tokenizer_path, filename, candidate, sizeof(candidate));
    capture_file_snapshot(candidate, snapshot);
  }
}

static void capture_model_sidecar_snapshots_with_hint(
    const char *model_path, const char *tokenizer_hint, int allow_discovery,
    AqliEdgeFileSnapshot *tokenizer_file,
    AqliEdgeFileSnapshot *generation_config_file,
    AqliEdgeFileSnapshot *tokenizer_config_file,
    AqliEdgeFileSnapshot *special_tokens_map_file) {
  char tokenizer_path[AQLI_EDGE_MODEL_PATH_CAPACITY] = "";
  char sibling_tokenizer_path[2048];

  clear_file_snapshot(tokenizer_file);
  clear_file_snapshot(generation_config_file);
  clear_file_snapshot(tokenizer_config_file);
  clear_file_snapshot(special_tokens_map_file);
  if (model_path == NULL || model_path[0] == '\0' ||
      starts_with(model_path, "memory://")) {
    return;
  }

  sibling_path(model_path, "tokenizer.json", sibling_tokenizer_path,
               sizeof(sibling_tokenizer_path));
  capture_file_snapshot(sibling_tokenizer_path, tokenizer_file);
  if (tokenizer_file != NULL && tokenizer_file->path[0] == '\0' &&
      tokenizer_hint != NULL && tokenizer_hint[0] != '\0') {
    capture_file_snapshot(tokenizer_hint, tokenizer_file);
  }
  if (tokenizer_file != NULL && tokenizer_file->path[0] == '\0' &&
      allow_discovery &&
      find_companion_tokenizer_json(model_path, tokenizer_path,
                                    sizeof(tokenizer_path))) {
    capture_file_snapshot(tokenizer_path, tokenizer_file);
  }
  capture_generation_config_snapshot(
      model_path,
      tokenizer_file == NULL ? NULL : tokenizer_file->path,
      generation_config_file);
  capture_tokenizer_sidecar_snapshot(
      model_path, tokenizer_file == NULL ? NULL : tokenizer_file->path,
      "tokenizer_config.json", tokenizer_config_file);
  capture_tokenizer_sidecar_snapshot(
      model_path, tokenizer_file == NULL ? NULL : tokenizer_file->path,
      "special_tokens_map.json", special_tokens_map_file);
}

static void capture_model_sidecar_snapshots(
    const char *model_path, AqliEdgeFileSnapshot *tokenizer_file,
    AqliEdgeFileSnapshot *generation_config_file,
    AqliEdgeFileSnapshot *tokenizer_config_file,
    AqliEdgeFileSnapshot *special_tokens_map_file) {
  capture_model_sidecar_snapshots_with_hint(model_path, NULL, 1,
                                            tokenizer_file,
                                            generation_config_file,
                                            tokenizer_config_file,
                                            special_tokens_map_file);
}

static int cached_model_inspection(const char *format, const char *model_path,
                                   unsigned long long bytes,
                                   long long modified_at,
                                   AqliEdgeModelInspection *inspection) {
  AqliEdgeModelInspectionCache snapshot;
  AqliEdgeFileSnapshot tokenizer_file;
  AqliEdgeFileSnapshot generation_config_file;
  AqliEdgeFileSnapshot tokenizer_config_file;
  AqliEdgeFileSnapshot special_tokens_map_file;

  if (inspection == NULL || format == NULL || model_path == NULL) {
    return 0;
  }

  /* Copy the complete cache record while locked. Never perform filesystem I/O
   * or copy a large inspection structure while holding a global cache lock. */
  lock_model_inspection_cache();
  snapshot = model_inspection_cache;
  unlock_model_inspection_cache();

  if (!snapshot.valid || snapshot.bytes != bytes ||
      snapshot.modified_at != modified_at ||
      strcmp(snapshot.format, format) != 0 ||
      strcmp(snapshot.model_path, model_path) != 0) {
    return 0;
  }

  capture_model_sidecar_snapshots_with_hint(
      model_path, snapshot.tokenizer_file.path,
      snapshot.tokenizer_file.path[0] == '\0', &tokenizer_file,
      &generation_config_file, &tokenizer_config_file,
      &special_tokens_map_file);
  if (!file_snapshots_equal(&snapshot.tokenizer_file, &tokenizer_file) ||
      !file_snapshots_equal(&snapshot.generation_config_file,
                            &generation_config_file) ||
      !file_snapshots_equal(&snapshot.tokenizer_config_file,
                            &tokenizer_config_file) ||
      !file_snapshots_equal(&snapshot.special_tokens_map_file,
                            &special_tokens_map_file)) {
    return 0;
  }

  *inspection = snapshot.inspection;
  return 1;
}

static void store_model_inspection_cache(
    const char *format, const char *model_path, unsigned long long bytes,
    long long modified_at, AqliEdgeModelInspection *inspection) {
  AqliEdgeModelInspectionCache candidate;

  if (format == NULL || model_path == NULL || inspection == NULL) {
    return;
  }

  populate_model_generation_stop_info(model_path, inspection);
  memset(&candidate, 0, sizeof(candidate));
  candidate.valid = 1;
  snprintf(candidate.format, sizeof(candidate.format), "%s", format);
  snprintf(candidate.model_path, sizeof(candidate.model_path), "%s",
           model_path);
  candidate.bytes = bytes;
  candidate.modified_at = modified_at;
  capture_model_sidecar_snapshots(
      model_path, &candidate.tokenizer_file,
      &candidate.generation_config_file, &candidate.tokenizer_config_file,
      &candidate.special_tokens_map_file);
  candidate.inspection = *inspection;

  /* Publish a complete immutable snapshot in one critical section. */
  lock_model_inspection_cache();
  model_inspection_cache = candidate;
  unlock_model_inspection_cache();
}

static void set_error(const char *message) {
  if (message == NULL) {
    last_error[0] = '\0';
    return;
  }
  snprintf(last_error, sizeof(last_error), "%s", message);
}

static int string_equals(const char *left, const char *right) {
  return left != NULL && right != NULL && strcmp(left, right) == 0;
}

static int starts_with(const char *value, const char *prefix) {
  size_t prefix_len;

  if (value == NULL || prefix == NULL) {
    return 0;
  }
  prefix_len = strlen(prefix);
  return strncmp(value, prefix, prefix_len) == 0;
}

static int contains_value(const char *value, const char *needle) {
  return value != NULL && needle != NULL && strstr(value, needle) != NULL;
}

static void copy_trimmed_range(const char *start, const char *end, char *out,
                               size_t out_len) {
  size_t len;

  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (start == NULL || end == NULL || end < start) {
    return;
  }
  while (start < end && isspace((unsigned char)*start)) {
    start++;
  }
  while (end > start && isspace((unsigned char)*(end - 1))) {
    end--;
  }
  len = (size_t)(end - start);
  if (len >= out_len) {
    len = out_len - 1;
  }
  if (len > 0) {
    memcpy(out, start, len);
  }
  out[len] = '\0';
}

static int extract_prompt_field(const char *prompt, const char *key, char *out,
                                size_t out_len) {
  const char *cursor;
  size_t key_len;

  if (out == NULL || out_len == 0) {
    return 0;
  }
  out[0] = '\0';
  if (prompt == NULL || key == NULL || key[0] == '\0') {
    return 0;
  }
  key_len = strlen(key);
  cursor = prompt;
  while (*cursor != '\0') {
    const char *line_start = cursor;
    const char *line_end = strchr(cursor, '\n');
    if (line_end == NULL) {
      line_end = cursor + strlen(cursor);
    }
    while (line_start < line_end &&
           isspace((unsigned char)*line_start)) {
      line_start++;
    }
    if ((size_t)(line_end - line_start) >= key_len &&
        strncmp(line_start, key, key_len) == 0) {
      copy_trimmed_range(line_start + key_len, line_end, out, out_len);
      return out[0] != '\0';
    }
    cursor = *line_end == '\n' ? line_end + 1 : line_end;
  }
  return 0;
}

static void operation_input_path_for_prompt(const char *mode,
                                            const char *prompt, char *out,
                                            size_t out_len) {
  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (prompt == NULL) {
    return;
  }

  if (string_equals(mode, "stt") || string_equals(mode, "speech-to-text") ||
      string_equals(mode, "whisper")) {
    if (extract_prompt_field(prompt, "audio:", out, out_len) ||
        extract_prompt_field(prompt, "inputPath:", out, out_len) ||
        extract_prompt_field(prompt, "input:", out, out_len)) {
      return;
    }
    copy_trimmed_range(prompt, prompt + strlen(prompt), out, out_len);
    return;
  }

  if (string_equals(mode, "vision") || string_equals(mode, "multimodal") ||
      string_equals(mode, "image-segmentation") ||
      string_equals(mode, "video-segmentation")) {
    if (extract_prompt_field(prompt, "image:", out, out_len) ||
        extract_prompt_field(prompt, "inputPath:", out, out_len) ||
        extract_prompt_field(prompt, "input:", out, out_len)) {
      return;
    }
  } else {
    (void)extract_prompt_field(prompt, "input:", out, out_len);
  }
}

static void operation_prompt_text_for_prompt(const char *mode,
                                             const char *prompt, char *out,
                                             size_t out_len) {
  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (prompt == NULL) {
    return;
  }

  if (extract_prompt_field(prompt, "prompt:", out, out_len)) {
    return;
  }
  if (string_equals(mode, "stt") || string_equals(mode, "speech-to-text") ||
      string_equals(mode, "whisper") || string_equals(mode, "vision") ||
      string_equals(mode, "multimodal") ||
      string_equals(mode, "image-segmentation") ||
      string_equals(mode, "video-segmentation")) {
    return;
  }
  copy_trimmed_range(prompt, prompt + strlen(prompt), out, out_len);
}

static int contains_signature_key(const char *signature_keys,
                                  const char *target_key) {
  const char *cursor;
  size_t target_len;

  if (signature_keys == NULL || target_key == NULL || target_key[0] == '\0') {
    return 0;
  }
  target_len = strlen(target_key);
  cursor = signature_keys;
  while (*cursor != '\0') {
    const char *start;
    const char *end;
    while (*cursor == ',' || isspace((unsigned char)*cursor)) {
      cursor++;
    }
    start = cursor;
    while (*cursor != '\0' && *cursor != ',') {
      cursor++;
    }
    end = cursor;
    while (end > start && isspace((unsigned char)*(end - 1))) {
      end--;
    }
    if ((size_t)(end - start) == target_len &&
        strncmp(start, target_key, target_len) == 0) {
      return 1;
    }
    if (*cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int has_litert_lm_signature(const char *signature_keys) {
  return contains_value(signature_keys, "decode") ||
         contains_value(signature_keys, "prefill") ||
         contains_value(signature_keys, "verify");
}

static int ends_with_ignore_case(const char *value, const char *suffix) {
  size_t value_len;
  size_t suffix_len;
  size_t i;

  if (value == NULL || suffix == NULL) {
    return 0;
  }
  value_len = strlen(value);
  suffix_len = strlen(suffix);
  if (suffix_len > value_len) {
    return 0;
  }
  value += value_len - suffix_len;
  for (i = 0; i < suffix_len; i++) {
    if (tolower((unsigned char)value[i]) !=
        tolower((unsigned char)suffix[i])) {
      return 0;
    }
  }
  return 1;
}

static int path_has_any_suffix(const char *path, const char *const *suffixes,
                               size_t suffix_count) {
  size_t i;

  if (path == NULL || path[0] == '\0' || suffixes == NULL) {
    return 0;
  }
  for (i = 0; i < suffix_count; i++) {
    if (ends_with_ignore_case(path, suffixes[i])) {
      return 1;
    }
  }
  return 0;
}

static const char *operation_input_kind_for_path(const char *mode,
                                                 const char *path) {
  static const char *const image_suffixes[] = {
      ".jpg", ".jpeg", ".png", ".webp", ".bmp",
      ".gif", ".heic", ".heif", ".tif",  ".tiff"};
  static const char *const audio_suffixes[] = {".wav",  ".mp3", ".m4a",
                                               ".aac",  ".flac", ".ogg",
                                               ".opus"};
  static const char *const video_suffixes[] = {".mp4", ".mov", ".m4v",
                                               ".webm", ".mkv", ".avi"};

  if (path == NULL || path[0] == '\0') {
    return "none";
  }
  if (string_equals(mode, "stt") || string_equals(mode, "speech-to-text") ||
      string_equals(mode, "whisper")) {
    return "audio";
  }
  if (string_equals(mode, "image-segmentation")) {
    return "image";
  }
  if (string_equals(mode, "video-segmentation")) {
    return "video";
  }
  if (path_has_any_suffix(path, image_suffixes,
                          sizeof(image_suffixes) / sizeof(image_suffixes[0]))) {
    return "image";
  }
  if (path_has_any_suffix(path, audio_suffixes,
                          sizeof(audio_suffixes) / sizeof(audio_suffixes[0]))) {
    return "audio";
  }
  if (path_has_any_suffix(path, video_suffixes,
                          sizeof(video_suffixes) / sizeof(video_suffixes[0]))) {
    return "video";
  }
  return "file";
}

static void inspect_operation_input_file(
    const char *mode, const char *path,
    AqliEdgeOperationInputInspection *inspection) {
  FILE *file;
  long size;

  if (inspection == NULL) {
    return;
  }
  memset(inspection, 0, sizeof(*inspection));
  snprintf(inspection->kind, sizeof(inspection->kind), "%s",
           operation_input_kind_for_path(mode, path));
  if (path == NULL || path[0] == '\0') {
    snprintf(inspection->message, sizeof(inspection->message), "%s", "none");
    return;
  }

  inspection->checked = 1;
  file = fopen(path, "rb");
  if (file == NULL) {
    snprintf(inspection->message, sizeof(inspection->message),
             "open failed: %s", strerror(errno));
    return;
  }

  inspection->readable = 1;
  size = 0;
  if (fseek(file, 0, SEEK_END) == 0) {
    size = ftell(file);
    if (size > 0) {
      inspection->bytes = (unsigned long long)size;
    }
  }
  fclose(file);
  snprintf(inspection->message, sizeof(inspection->message), "%s", "readable");
}

static void json_escape(const char *input, char *out, size_t out_len) {
  size_t written = 0;
  const unsigned char *cursor;

  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (input == NULL) {
    return;
  }

  for (cursor = (const unsigned char *)input; *cursor != '\0'; cursor++) {
    char escaped[8];
    const char *part = escaped;
    size_t part_len;

    if (*cursor == '"' || *cursor == '\\') {
      escaped[0] = '\\';
      escaped[1] = (char)*cursor;
      escaped[2] = '\0';
    } else if (*cursor == '\n') {
      escaped[0] = '\\';
      escaped[1] = 'n';
      escaped[2] = '\0';
    } else if (*cursor == '\r') {
      escaped[0] = '\\';
      escaped[1] = 'r';
      escaped[2] = '\0';
    } else if (*cursor == '\t') {
      escaped[0] = '\\';
      escaped[1] = 't';
      escaped[2] = '\0';
    } else {
      escaped[0] = (char)*cursor;
      escaped[1] = '\0';
    }

    part_len = strlen(part);
    if (written + part_len + 1 >= out_len) {
      break;
    }
    memcpy(out + written, part, part_len);
    written += part_len;
    out[written] = '\0';
  }
}

static int csv_contains(const char *csv, const char *needle) {
  const char *cursor;
  size_t needle_len;

  if (csv == NULL || needle == NULL || needle[0] == '\0') {
    return 0;
  }

  cursor = csv;
  needle_len = strlen(needle);
  while (*cursor != '\0') {
    const char *end = strchr(cursor, ',');
    size_t item_len = end == NULL ? strlen(cursor) : (size_t)(end - cursor);
    if (item_len == needle_len && strncmp(cursor, needle, needle_len) == 0) {
      return 1;
    }
    if (end == NULL) {
      break;
    }
    cursor = end + 1;
  }
  return 0;
}

static const char *status_code_name(int status) {
  switch (status) {
  case AQLI_EDGE_OK:
    return "AQLI_EDGE_OK";
  case AQLI_EDGE_ERROR_INVALID_ARGUMENT:
    return "AQLI_EDGE_INVALID_ARGUMENT";
  case AQLI_EDGE_ERROR_UNSUPPORTED_FORMAT:
    return "AQLI_EDGE_UNSUPPORTED_FORMAT";
  case AQLI_EDGE_ERROR_BACKEND_NOT_LINKED:
    return "AQLI_EDGE_BACKEND_NOT_LINKED";
  case AQLI_EDGE_ERROR_UNSUPPORTED_FEATURE:
    return "AQLI_EDGE_UNSUPPORTED_FEATURE";
  case AQLI_EDGE_ERROR_DELEGATE_NOT_READY:
    return "AQLI_EDGE_DELEGATE_NOT_READY";
  default:
    return "AQLI_EDGE_ERROR";
  }
}

static const char *feature_for_mode(const char *mode) {
  if (string_equals(mode, "tts") || string_equals(mode, "text-to-speech")) {
    return "tts";
  }
  if (string_equals(mode, "ml") || string_equals(mode, "generic-ml") ||
      string_equals(mode, "inference") || string_equals(mode, "generic")) {
    return "ml";
  }
  if (string_equals(mode, "speech-to-text") || string_equals(mode, "stt") ||
      string_equals(mode, "whisper")) {
    return "speech-to-text";
  }
  if (string_equals(mode, "vision") ||
      string_equals(mode, "image-segmentation") ||
      string_equals(mode, "video-segmentation") ||
      string_equals(mode, "multimodal")) {
    return mode;
  }
  return "text";
}

static const AqliEdgeDelegate *delegate_for_request(const char *format,
                                                      const char *model_path) {
  if (starts_with(model_path, "memory://")) {
    return &bridge_delegate;
  }
  if (string_equals(format, "litert")) {
    return &litert_delegate;
  }
  if (string_equals(format, "onnx")) {
    return &onnx_delegate;
  }
  return NULL;
}

#if !defined(_WIN32)
typedef int (*LiteRtCreateModelFromFileFn)(const char *, void **);
typedef int (*LiteRtCreateModelFromBufferFn)(const void *, size_t, void **);
typedef void (*LiteRtDestroyModelFn)(void *);
typedef const char *(*LiteRtGetStatusStringFn)(int);
typedef int (*LiteRtGetNumModelSignaturesFn)(void *, size_t *);
typedef int (*LiteRtGetModelSignatureFn)(void *, size_t, void **);
typedef int (*LiteRtGetSignatureKeyFn)(void *, const char **);
typedef int (*LiteRtCreateEnvironmentFn)(int, void *, void **);
typedef void (*LiteRtDestroyEnvironmentFn)(void *);
typedef int (*LiteRtCreateOptionsFn)(void **);
typedef void (*LiteRtDestroyOptionsFn)(void *);
typedef int (*LiteRtSetOptionsHardwareAcceleratorsFn)(void *, int);
typedef int (*LiteRtCreateCompiledModelFn)(void *, void *, void *, void **);
typedef void (*LiteRtDestroyCompiledModelFn)(void *);
typedef int (*LiteRtCompiledModelIsFullyAcceleratedFn)(void *, int *);
typedef int (*LiteRtGetNumSignatureInputsFn)(void *, size_t *);
typedef int (*LiteRtGetNumSignatureOutputsFn)(void *, size_t *);
typedef int (*LiteRtGetSignatureInputNameFn)(void *, size_t, const char **);
typedef int (*LiteRtGetSignatureOutputNameFn)(void *, size_t, const char **);
typedef int (*LiteRtGetSignatureInputTensorByIndexFn)(void *, size_t, void **);
typedef int (*LiteRtGetSignatureOutputTensorByIndexFn)(void *, size_t, void **);
typedef int (*LiteRtGetRankedTensorTypeFn)(void *, void *);
typedef int (*LiteRtGetCompiledModelInputBufferRequirementsFn)(void *, size_t,
                                                               size_t, void **);
typedef int (*LiteRtGetCompiledModelOutputBufferRequirementsFn)(void *, size_t,
                                                                size_t,
                                                                void **);
typedef int (*LiteRtGetTensorBufferRequirementsBufferSizeFn)(void *, size_t *);
typedef void (*LiteRtDestroyTensorBufferRequirementsFn)(void *);
typedef int (*LiteRtCreateManagedTensorBufferFromRequirementsFn)(void *, void *,
                                                                 void *,
                                                                 void **);
typedef void (*LiteRtDestroyTensorBufferFn)(void *);
typedef int (*LiteRtLockTensorBufferFn)(void *, void **, int);
typedef int (*LiteRtUnlockTensorBufferFn)(void *);
typedef int (*LiteRtGetTensorBufferSizeFn)(void *, size_t *);
typedef int (*LiteRtRunCompiledModelFn)(void *, size_t, size_t, void **, size_t,
                                        void **);

static void remember_litert_dlopen_failure(const char *candidate) {
  const char *error = dlerror();
  size_t used;

  if (candidate == NULL || candidate[0] == '\0') {
    candidate = "libLiteRt";
  }
  used = strlen(last_litert_loader_error);
  if (used > 0 && used + 2 < sizeof(last_litert_loader_error)) {
    snprintf(last_litert_loader_error + used,
             sizeof(last_litert_loader_error) - used, "; ");
    used = strlen(last_litert_loader_error);
  }
  if (used < sizeof(last_litert_loader_error)) {
    snprintf(last_litert_loader_error + used,
             sizeof(last_litert_loader_error) - used, "%s: %s", candidate,
             error == NULL ? "unknown loader error" : error);
  }
}

static void *try_open_litert_library_candidate(const char *candidate) {
  void *handle;

  dlerror();
  handle = dlopen(candidate, RTLD_LAZY | RTLD_LOCAL);
  if (handle == NULL) {
    remember_litert_dlopen_failure(candidate);
  }
  return handle;
}

static void write_litert_loader_message(char *message, size_t message_len) {
  if (message == NULL || message_len == 0) {
    return;
  }
  if (last_litert_loader_error[0] == '\0') {
    snprintf(message, message_len, "LiteRT C library could not be opened");
    return;
  }
  snprintf(message, message_len, "LiteRT C library could not be opened: %s",
           last_litert_loader_error);
}

static void *open_litert_library(void) {
  char configured_path[AQLI_EDGE_LITERT_LIBRARY_PATH_CAPACITY];
  last_litert_loader_error[0] = '\0';
  while (atomic_flag_test_and_set_explicit(
      &configured_litert_library_path_lock, memory_order_acquire)) {
  }
  snprintf(configured_path, sizeof(configured_path), "%s",
           configured_litert_library_path);
  atomic_flag_clear_explicit(&configured_litert_library_path_lock,
                             memory_order_release);
  if (configured_path[0] != '\0') {
    /* An explicit bundle path is authoritative: do not silently fall back to
       another system copy when the packaged runtime cannot be loaded. */
    return try_open_litert_library_candidate(configured_path);
  }
#if defined(__APPLE__)
  void *handle = try_open_litert_library_candidate(
      "@loader_path/libLiteRt.dylib");
  if (handle != NULL) {
    return handle;
  }
  return try_open_litert_library_candidate("libLiteRt.dylib");
#else
  return try_open_litert_library_candidate("libLiteRt.so");
#endif
}

static int scan_for_tfl3_segments(const char *path, unsigned long long *offsets,
                                  size_t capacity, size_t *out_count,
                                  char *out_error, size_t out_error_len) {
  FILE *file;
  unsigned char buffer[8192 + 8];
  size_t carry = 0;
  unsigned long long base = 0;
  unsigned long long last_offset = 0;
  int have_last_offset = 0;
  size_t count = 0;

  if (out_error != NULL && out_error_len > 0) {
    out_error[0] = '\0';
  }
  file = fopen(path, "rb");
  if (file == NULL) {
    if (out_error != NULL && out_error_len > 0) {
      snprintf(out_error, out_error_len, "open failed: %s", strerror(errno));
    }
    return 0;
  }

  while (1) {
    size_t read = fread(buffer + carry, 1, 8192, file);
    size_t total = carry + read;
    size_t i;

    if (total >= 8) {
      for (i = 4; i + 3 < total; i++) {
        if (buffer[i] == 'T' && buffer[i + 1] == 'F' &&
            buffer[i + 2] == 'L' && buffer[i + 3] == '3') {
          unsigned long long offset = base + (unsigned long long)i - 4ULL;
          if (!have_last_offset || offset != last_offset) {
            if (offsets != NULL && count < capacity) {
              offsets[count] = offset;
            }
            count++;
            last_offset = offset;
            have_last_offset = 1;
          }
          i += 4096;
        }
      }
    }

    if (read < 8192) {
      if (ferror(file) != 0 && out_error != NULL && out_error_len > 0) {
        snprintf(out_error, out_error_len, "read failed: %s", strerror(errno));
      }
      break;
    }
    if (total >= 8) {
      memcpy(buffer, buffer + total - 8, 8);
      carry = 8;
      base += (unsigned long long)(total - 8);
    } else {
      carry = total;
    }
  }

  fclose(file);
  if (out_count != NULL) {
    *out_count = count;
  }
  return count > 0 && (out_error == NULL || out_error[0] == '\0');
}

static void summarize_tfl3_offsets(char *out, size_t out_len,
                                   const unsigned long long *offsets,
                                   size_t stored_count, size_t total_count) {
  size_t i;
  size_t printed;

  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (offsets == NULL || stored_count == 0 || total_count == 0) {
    return;
  }

  snprintf(out, out_len, "tfl3Offsets=");
  printed = stored_count < 8 ? stored_count : 8;
  for (i = 0; i < printed; i++) {
    size_t used = strlen(out);
    if (used >= out_len) {
      return;
    }
    snprintf(out + used, out_len - used, "%s%llu", i == 0 ? "" : ",",
             offsets[i]);
  }
  if (total_count > printed) {
    size_t used = strlen(out);
    if (used < out_len) {
      snprintf(out + used, out_len - used, ",...(+%zu more)",
               total_count - printed);
    }
  }
}

static void append_signature_key(char *out, size_t out_len,
                                 const char *signature_key) {
  size_t used;
  size_t key_len;

  if (out == NULL || out_len == 0 || signature_key == NULL ||
      signature_key[0] == '\0') {
    return;
  }
  used = strlen(out);
  key_len = strlen(signature_key);
  if (used > 0) {
    if (used + 2 >= out_len) {
      return;
    }
    out[used++] = ',';
    out[used++] = ' ';
    out[used] = '\0';
  }
  if (used + key_len + 1 >= out_len) {
    key_len = out_len - used - 1;
  }
  memcpy(out + used, signature_key, key_len);
  out[used + key_len] = '\0';
}

static void collect_litert_signature_summary(
    void *model, LiteRtGetNumModelSignaturesFn get_num_signatures,
    LiteRtGetModelSignatureFn get_signature,
    LiteRtGetSignatureKeyFn get_signature_key, int *signature_count,
    char *signature_keys, size_t signature_keys_len) {
  size_t count = 0;
  size_t i;

  if (signature_count != NULL) {
    *signature_count = 0;
  }
  if (signature_keys != NULL && signature_keys_len > 0) {
    signature_keys[0] = '\0';
  }
  if (model == NULL || get_num_signatures == NULL ||
      get_num_signatures(model, &count) != 0) {
    return;
  }
  if (signature_count != NULL) {
    *signature_count = (int)count;
  }
  if (get_signature == NULL || get_signature_key == NULL) {
    return;
  }
  for (i = 0; i < count && i < 8; i++) {
    void *signature = NULL;
    const char *key = NULL;
    if (get_signature(model, i, &signature) == 0 && signature != NULL &&
        get_signature_key(signature, &key) == 0) {
      append_signature_key(signature_keys, signature_keys_len, key);
    }
  }
  if (count > 8) {
    append_signature_key(signature_keys, signature_keys_len, "...");
  }
}

static void append_summary_part(char *out, size_t out_len, const char *part) {
  size_t used;
  size_t part_len;

  if (out == NULL || out_len == 0 || part == NULL || part[0] == '\0') {
    return;
  }
  used = strlen(out);
  part_len = strlen(part);
  if (used > 0) {
    if (used + 2 >= out_len) {
      return;
    }
    out[used++] = ';';
    out[used++] = ' ';
    out[used] = '\0';
  }
  if (used + part_len + 1 >= out_len) {
    part_len = out_len - used - 1;
  }
  memcpy(out + used, part, part_len);
  out[used + part_len] = '\0';
}

static void append_name_part(char *out, size_t out_len, const char *name) {
  size_t used;
  size_t name_len;

  if (out == NULL || out_len == 0 || name == NULL || name[0] == '\0') {
    return;
  }
  used = strlen(out);
  name_len = strlen(name);
  if (used > 0) {
    if (used + 2 >= out_len) {
      return;
    }
    out[used++] = ',';
    out[used++] = ' ';
    out[used] = '\0';
  }
  if (used + name_len + 1 >= out_len) {
    name_len = out_len - used - 1;
  }
  memcpy(out + used, name, name_len);
  out[used + name_len] = '\0';
}

static int name_contains_any(const char *name, const char *first,
                             const char *second, const char *third) {
  return contains_value(name, first) || contains_value(name, second) ||
         contains_value(name, third);
}

static unsigned long long litert_requirement_size(
    void *requirements,
    LiteRtGetTensorBufferRequirementsBufferSizeFn get_requirement_size,
    LiteRtDestroyTensorBufferRequirementsFn destroy_requirements) {
  size_t bytes = 0;

  (void)destroy_requirements;
  if (requirements == NULL || get_requirement_size == NULL) {
    return 0;
  }
  if (get_requirement_size(requirements, &bytes) != 0) {
    bytes = 0;
  }
  return (unsigned long long)bytes;
}

static void collect_litert_compiled_io_summary(
    void *model, void *compiled_model,
    LiteRtGetNumModelSignaturesFn get_num_signatures,
    LiteRtGetModelSignatureFn get_signature,
    LiteRtGetSignatureKeyFn get_signature_key,
    LiteRtGetNumSignatureInputsFn get_num_inputs,
    LiteRtGetNumSignatureOutputsFn get_num_outputs,
    LiteRtGetSignatureInputNameFn get_input_name,
    LiteRtGetSignatureOutputNameFn get_output_name,
    LiteRtGetCompiledModelInputBufferRequirementsFn get_input_requirements,
    LiteRtGetCompiledModelOutputBufferRequirementsFn get_output_requirements,
    LiteRtGetTensorBufferRequirementsBufferSizeFn get_requirement_size,
    LiteRtDestroyTensorBufferRequirementsFn destroy_requirements,
    AqliEdgeModelInspection *inspection) {
  size_t signature_count = 0;
  size_t signature_index;

  if (inspection == NULL) {
    return;
  }
  inspection->graph_io_summary[0] = '\0';
  inspection->graph_decode_input_names[0] = '\0';
  inspection->graph_decode_output_names[0] = '\0';
  inspection->graph_invocation_plan[0] = '\0';
  if (model == NULL || compiled_model == NULL || get_num_signatures == NULL ||
      get_signature == NULL || get_signature_key == NULL ||
      get_num_inputs == NULL || get_num_outputs == NULL) {
    snprintf(inspection->graph_io_summary,
             sizeof(inspection->graph_io_summary),
             "LiteRT graph I/O introspection symbols are incomplete");
    return;
  }
  if (get_num_signatures(model, &signature_count) != 0) {
    snprintf(inspection->graph_io_summary,
             sizeof(inspection->graph_io_summary),
             "LiteRT graph signature count is unavailable");
    return;
  }

  for (signature_index = 0; signature_index < signature_count;
       signature_index++) {
    void *signature = NULL;
    const char *signature_key = NULL;
    size_t input_count = 0;
    size_t output_count = 0;
    size_t i;
    unsigned long long input_bytes = 0;
    unsigned long long output_bytes = 0;
    int kv_cache_input_count = 0;
    int kv_cache_output_count = 0;
    int logits_output = 0;
    int token_input_count = 0;
    int embedding_input_count = 0;
    int per_layer_embedding_input_count = 0;
    int position_input_count = 0;
    int mask_input_count = 0;
    int param_input_count = 0;
    char part[192];

    if (get_signature(model, signature_index, &signature) != 0 ||
        signature == NULL ||
        get_signature_key(signature, &signature_key) != 0 ||
        signature_key == NULL) {
      continue;
    }
    if (!has_litert_lm_signature(signature_key)) {
      continue;
    }
    if (get_num_inputs(signature, &input_count) != 0 ||
        get_num_outputs(signature, &output_count) != 0) {
      continue;
    }

    for (i = 0; i < input_count; i++) {
      const char *name = NULL;
      void *requirements = NULL;
      if (get_input_name != NULL &&
          get_input_name(signature, i, &name) == 0 && name != NULL) {
        if (contains_value(name, "kv_cache")) {
          kv_cache_input_count++;
        }
        if (name_contains_any(name, "token", "input_id", "input_ids")) {
          token_input_count++;
        }
        if (contains_value(name, "per_layer_embeddings")) {
          per_layer_embedding_input_count++;
        } else if (contains_value(name, "embeddings")) {
          embedding_input_count++;
        }
        if (name_contains_any(name, "position", "pos", "step")) {
          position_input_count++;
        }
        if (contains_value(name, "mask")) {
          mask_input_count++;
        }
        if (contains_value(name, "param")) {
          param_input_count++;
        }
        if (string_equals(signature_key, "decode")) {
          append_name_part(inspection->graph_decode_input_names,
                           sizeof(inspection->graph_decode_input_names), name);
        }
      }
      if (get_input_requirements != NULL &&
          get_input_requirements(compiled_model, signature_index, i,
                                 &requirements) == 0) {
        input_bytes += litert_requirement_size(
            requirements, get_requirement_size, destroy_requirements);
      }
    }

    for (i = 0; i < output_count; i++) {
      const char *name = NULL;
      void *requirements = NULL;
      if (get_output_name != NULL &&
          get_output_name(signature, i, &name) == 0 && name != NULL) {
        if (contains_value(name, "kv_cache")) {
          kv_cache_output_count++;
        }
        if (contains_value(name, "logits")) {
          logits_output = 1;
        }
        if (string_equals(signature_key, "decode")) {
          append_name_part(inspection->graph_decode_output_names,
                           sizeof(inspection->graph_decode_output_names), name);
        }
      }
      if (get_output_requirements != NULL &&
          get_output_requirements(compiled_model, signature_index, i,
                                  &requirements) == 0) {
        output_bytes += litert_requirement_size(
            requirements, get_requirement_size, destroy_requirements);
      }
    }

    snprintf(part, sizeof(part),
             "%s in=%zu out=%zu kv=%d logits=%s inBytes=%llu outBytes=%llu",
             signature_key, input_count, output_count,
             kv_cache_input_count + kv_cache_output_count,
             logits_output ? "yes" : "no", input_bytes, output_bytes);
    append_summary_part(inspection->graph_io_summary,
                        sizeof(inspection->graph_io_summary), part);

    if (string_equals(signature_key, "decode")) {
      inspection->graph_input_count = (int)input_count;
      inspection->graph_output_count = (int)output_count;
      inspection->graph_kv_cache_input_count = kv_cache_input_count;
      inspection->graph_kv_cache_output_count = kv_cache_output_count;
      inspection->graph_kv_cache_count =
          kv_cache_input_count + kv_cache_output_count;
      inspection->graph_logits_output = logits_output;
      inspection->graph_token_input_count = token_input_count;
      inspection->graph_embedding_input_count = embedding_input_count;
      inspection->graph_per_layer_embedding_input_count =
          per_layer_embedding_input_count;
      inspection->graph_position_input_count = position_input_count;
      inspection->graph_mask_input_count = mask_input_count;
      inspection->graph_param_input_count = param_input_count;
      inspection->graph_input_bytes = input_bytes;
      inspection->graph_output_bytes = output_bytes;
      snprintf(inspection->graph_invocation_plan,
               sizeof(inspection->graph_invocation_plan),
               "decode token=%d embeddings=%d perLayerEmbeddings=%d "
               "position=%d mask=%d param=%d kv_in=%d kv_out=%d logits=%s",
               token_input_count, embedding_input_count,
               per_layer_embedding_input_count, position_input_count,
               mask_input_count, param_input_count, kv_cache_input_count,
               kv_cache_output_count, logits_output ? "yes" : "no");
    }
  }
}

static int map_model_slice(const char *path, unsigned long long offset,
                           unsigned long long bytes, int *out_fd,
                           void **out_mapping, size_t *out_map_len,
                           size_t *out_delta, char *message,
                           size_t message_len) {
  int fd;
  long page_size;
  unsigned long long aligned_offset;
  unsigned long long delta;
  size_t map_len;
  void *mapped;

  if (out_fd == NULL || out_mapping == NULL || out_map_len == NULL ||
      out_delta == NULL) {
    snprintf(message, message_len, "internal LiteRT mapping arguments missing");
    return 0;
  }
  *out_fd = -1;
  *out_mapping = NULL;
  *out_map_len = 0;
  *out_delta = 0;
  if (bytes == 0 || bytes > (unsigned long long)SIZE_MAX) {
    snprintf(message, message_len, "LiteRT segment size is not mappable");
    return 0;
  }

  fd = open(path, O_RDONLY);
  if (fd < 0) {
    snprintf(message, message_len, "model file could not be opened");
    return 0;
  }

  page_size = sysconf(_SC_PAGESIZE);
  if (page_size <= 0) {
    page_size = 4096;
  }
  aligned_offset = offset - (offset % (unsigned long long)page_size);
  delta = offset - aligned_offset;
  if (bytes + delta > (unsigned long long)SIZE_MAX) {
    snprintf(message, message_len, "LiteRT segment mapping is too large");
    close(fd);
    return 0;
  }
  map_len = (size_t)(bytes + delta);
  mapped = mmap(NULL, map_len, PROT_READ, MAP_PRIVATE, fd, (off_t)aligned_offset);
  if (mapped == MAP_FAILED) {
    snprintf(message, message_len, "LiteRT segment mmap failed: %s",
             strerror(errno));
    close(fd);
    return 0;
  }

  *out_fd = fd;
  *out_mapping = mapped;
  *out_map_len = map_len;
  *out_delta = (size_t)delta;
  return 1;
}

static void unmap_model_slice(int fd, void *mapping, size_t map_len) {
  if (mapping != NULL && mapping != MAP_FAILED && map_len > 0) {
    munmap(mapping, map_len);
  }
  if (fd >= 0) {
    close(fd);
  }
}

static void destroy_litert_tensor_buffers(
    void **buffers, size_t count, LiteRtDestroyTensorBufferFn destroy_buffer) {
  size_t i;

  if (buffers == NULL || destroy_buffer == NULL) {
    return;
  }
  for (i = 0; i < count; i++) {
    if (buffers[i] != NULL) {
      destroy_buffer(buffers[i]);
      buffers[i] = NULL;
    }
  }
}

static const char *litert_status_message(LiteRtGetStatusStringFn status_string,
                                         int status) {
  const char *message;

  if (status_string == NULL) {
    return "";
  }
  message = status_string(status);
  return message == NULL ? "" : message;
}

typedef struct {
  void *library;
  LiteRtCreateModelFromBufferFn create_model;
  LiteRtDestroyModelFn destroy_model;
  LiteRtGetStatusStringFn status_string;
  LiteRtCreateEnvironmentFn create_environment;
  LiteRtDestroyEnvironmentFn destroy_environment;
  LiteRtCreateOptionsFn create_options;
  LiteRtDestroyOptionsFn destroy_options;
  LiteRtSetOptionsHardwareAcceleratorsFn set_hardware_accelerators;
  LiteRtCreateCompiledModelFn create_compiled_model;
  LiteRtDestroyCompiledModelFn destroy_compiled_model;
  LiteRtGetNumModelSignaturesFn get_num_signatures;
  LiteRtGetModelSignatureFn get_signature;
  LiteRtGetSignatureKeyFn get_signature_key;
  LiteRtGetNumSignatureInputsFn get_num_inputs;
  LiteRtGetNumSignatureOutputsFn get_num_outputs;
  LiteRtGetSignatureInputNameFn get_input_name;
  LiteRtGetSignatureOutputNameFn get_output_name;
  LiteRtGetSignatureInputTensorByIndexFn get_input_tensor;
  LiteRtGetSignatureOutputTensorByIndexFn get_output_tensor;
  LiteRtGetRankedTensorTypeFn get_ranked_tensor_type;
  LiteRtGetCompiledModelInputBufferRequirementsFn get_input_requirements;
  LiteRtGetCompiledModelOutputBufferRequirementsFn get_output_requirements;
  LiteRtCreateManagedTensorBufferFromRequirementsFn create_buffer;
  LiteRtDestroyTensorBufferFn destroy_buffer;
  LiteRtLockTensorBufferFn lock_buffer;
  LiteRtUnlockTensorBufferFn unlock_buffer;
  LiteRtGetTensorBufferSizeFn get_buffer_size;
  LiteRtRunCompiledModelFn run_compiled_model;
} AqliEdgeLiteRtInvocationApi;

typedef struct {
  int fd;
  size_t delta;
  size_t map_len;
  void *mapping;
  void *model;
  void *compiled_model;
} AqliEdgeLiteRtCompiledSlice;

typedef struct {
  void *signature;
  size_t signature_index;
  size_t input_count;
  size_t output_count;
  char input_names[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS][96];
  char output_names[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS][96];
  void *input_buffers[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS];
  void *output_buffers[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS];
  size_t input_buffer_sizes[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS];
  size_t output_buffer_sizes[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS];
} AqliEdgeLiteRtSignatureBuffers;

typedef struct {
  size_t count;
  int input_indices[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS];
  int output_indices[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS];
  char names[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS][96];
} AqliEdgeLiteRtKvCacheBindings;

struct AqliEdgeLiteRtDecodeContext {
  int initialized;
  int ready;
  char model_path[AQLI_EDGE_MODEL_PATH_CAPACITY];
  int embedder_index;
  int per_layer_index;
  int decode_index;
  unsigned long long embedder_offset;
  unsigned long long embedder_bytes;
  unsigned long long per_layer_offset;
  unsigned long long per_layer_bytes;
  unsigned long long decode_offset;
  unsigned long long decode_bytes;
  AqliEdgeLiteRtInvocationApi api;
  void *environment;
  void *options;
  AqliEdgeLiteRtCompiledSlice embedder_slice;
  AqliEdgeLiteRtCompiledSlice per_layer_slice;
  AqliEdgeLiteRtCompiledSlice decode_slice;
  AqliEdgeLiteRtSignatureBuffers embedder_buffers;
  AqliEdgeLiteRtSignatureBuffers per_layer_buffers;
  AqliEdgeLiteRtSignatureBuffers decode_buffers;
  AqliEdgeLiteRtKvCacheBindings decode_kv_bindings;
  int embedder_token_input_index;
  int embedder_embeddings_output_index;
  int per_layer_token_input_index;
  int per_layer_embeddings_output_index;
  int decode_embeddings_input_index;
  int decode_per_layer_embeddings_input_index;
  int decode_input_pos_index;
  int decode_mask_input_index;
  int decode_logits_output_index;
  int compiled_count;
};

static void init_litert_decode_context_storage(
    AqliEdgeLiteRtDecodeContext *context) {
  if (context == NULL) {
    return;
  }
  memset(context, 0, sizeof(*context));
  context->initialized = 1;
  context->embedder_slice.fd = -1;
  context->per_layer_slice.fd = -1;
  context->decode_slice.fd = -1;
  context->embedder_token_input_index = -1;
  context->embedder_embeddings_output_index = -1;
  context->per_layer_token_input_index = -1;
  context->per_layer_embeddings_output_index = -1;
  context->decode_embeddings_input_index = -1;
  context->decode_per_layer_embeddings_input_index = -1;
  context->decode_input_pos_index = -1;
  context->decode_mask_input_index = -1;
  context->decode_logits_output_index = -1;
}

static void close_litert_invocation_api(AqliEdgeLiteRtInvocationApi *api) {
  if (api != NULL && api->library != NULL) {
    dlclose(api->library);
    api->library = NULL;
  }
}

static const char *missing_litert_invocation_symbol(
    const AqliEdgeLiteRtInvocationApi *api) {
#define AQLI_EDGE_REQUIRE_SYMBOL(field, symbol) \
  do {                                             \
    if (api->field == NULL) {                      \
      return symbol;                               \
    }                                              \
  } while (0)
  if (api == NULL) {
    return "LiteRT API holder";
  }
  AQLI_EDGE_REQUIRE_SYMBOL(create_model, "LiteRtCreateModelFromBuffer");
  AQLI_EDGE_REQUIRE_SYMBOL(destroy_model, "LiteRtDestroyModel");
  AQLI_EDGE_REQUIRE_SYMBOL(create_environment, "LiteRtCreateEnvironment");
  AQLI_EDGE_REQUIRE_SYMBOL(destroy_environment, "LiteRtDestroyEnvironment");
  AQLI_EDGE_REQUIRE_SYMBOL(create_options, "LiteRtCreateOptions");
  AQLI_EDGE_REQUIRE_SYMBOL(destroy_options, "LiteRtDestroyOptions");
  AQLI_EDGE_REQUIRE_SYMBOL(set_hardware_accelerators,
                           "LiteRtSetOptionsHardwareAccelerators");
  AQLI_EDGE_REQUIRE_SYMBOL(create_compiled_model, "LiteRtCreateCompiledModel");
  AQLI_EDGE_REQUIRE_SYMBOL(destroy_compiled_model, "LiteRtDestroyCompiledModel");
  AQLI_EDGE_REQUIRE_SYMBOL(get_num_signatures, "LiteRtGetNumModelSignatures");
  AQLI_EDGE_REQUIRE_SYMBOL(get_signature, "LiteRtGetModelSignature");
  AQLI_EDGE_REQUIRE_SYMBOL(get_signature_key, "LiteRtGetSignatureKey");
  AQLI_EDGE_REQUIRE_SYMBOL(get_num_inputs, "LiteRtGetNumSignatureInputs");
  AQLI_EDGE_REQUIRE_SYMBOL(get_num_outputs, "LiteRtGetNumSignatureOutputs");
  AQLI_EDGE_REQUIRE_SYMBOL(get_input_name, "LiteRtGetSignatureInputName");
  AQLI_EDGE_REQUIRE_SYMBOL(get_output_name, "LiteRtGetSignatureOutputName");
  AQLI_EDGE_REQUIRE_SYMBOL(get_input_tensor,
                           "LiteRtGetSignatureInputTensorByIndex");
  AQLI_EDGE_REQUIRE_SYMBOL(get_output_tensor,
                           "LiteRtGetSignatureOutputTensorByIndex");
  AQLI_EDGE_REQUIRE_SYMBOL(get_ranked_tensor_type, "LiteRtGetRankedTensorType");
  AQLI_EDGE_REQUIRE_SYMBOL(get_input_requirements,
                           "LiteRtGetCompiledModelInputBufferRequirements");
  AQLI_EDGE_REQUIRE_SYMBOL(get_output_requirements,
                           "LiteRtGetCompiledModelOutputBufferRequirements");
  AQLI_EDGE_REQUIRE_SYMBOL(create_buffer,
                           "LiteRtCreateManagedTensorBufferFromRequirements");
  AQLI_EDGE_REQUIRE_SYMBOL(destroy_buffer, "LiteRtDestroyTensorBuffer");
  AQLI_EDGE_REQUIRE_SYMBOL(lock_buffer, "LiteRtLockTensorBuffer");
  AQLI_EDGE_REQUIRE_SYMBOL(unlock_buffer, "LiteRtUnlockTensorBuffer");
  AQLI_EDGE_REQUIRE_SYMBOL(get_buffer_size, "LiteRtGetTensorBufferSize");
  AQLI_EDGE_REQUIRE_SYMBOL(run_compiled_model, "LiteRtRunCompiledModel");
#undef AQLI_EDGE_REQUIRE_SYMBOL
  return NULL;
}

static int load_litert_invocation_api(AqliEdgeLiteRtInvocationApi *api,
                                      char *message, size_t message_len) {
  if (api == NULL) {
    snprintf(message, message_len, "internal LiteRT API holder missing");
    return 0;
  }
  memset(api, 0, sizeof(*api));
  api->library = open_litert_library();
  if (api->library == NULL) {
    write_litert_loader_message(message, message_len);
    return 0;
  }

  api->create_model = (LiteRtCreateModelFromBufferFn)dlsym(
      api->library, "LiteRtCreateModelFromBuffer");
  api->destroy_model =
      (LiteRtDestroyModelFn)dlsym(api->library, "LiteRtDestroyModel");
  api->status_string =
      (LiteRtGetStatusStringFn)dlsym(api->library, "LiteRtGetStatusString");
  api->create_environment =
      (LiteRtCreateEnvironmentFn)dlsym(api->library, "LiteRtCreateEnvironment");
  api->destroy_environment = (LiteRtDestroyEnvironmentFn)dlsym(
      api->library, "LiteRtDestroyEnvironment");
  api->create_options =
      (LiteRtCreateOptionsFn)dlsym(api->library, "LiteRtCreateOptions");
  api->destroy_options =
      (LiteRtDestroyOptionsFn)dlsym(api->library, "LiteRtDestroyOptions");
  api->set_hardware_accelerators =
      (LiteRtSetOptionsHardwareAcceleratorsFn)dlsym(
          api->library, "LiteRtSetOptionsHardwareAccelerators");
  api->create_compiled_model = (LiteRtCreateCompiledModelFn)dlsym(
      api->library, "LiteRtCreateCompiledModel");
  api->destroy_compiled_model = (LiteRtDestroyCompiledModelFn)dlsym(
      api->library, "LiteRtDestroyCompiledModel");
  api->get_num_signatures = (LiteRtGetNumModelSignaturesFn)dlsym(
      api->library, "LiteRtGetNumModelSignatures");
  api->get_signature =
      (LiteRtGetModelSignatureFn)dlsym(api->library, "LiteRtGetModelSignature");
  api->get_signature_key =
      (LiteRtGetSignatureKeyFn)dlsym(api->library, "LiteRtGetSignatureKey");
  api->get_num_inputs = (LiteRtGetNumSignatureInputsFn)dlsym(
      api->library, "LiteRtGetNumSignatureInputs");
  api->get_num_outputs = (LiteRtGetNumSignatureOutputsFn)dlsym(
      api->library, "LiteRtGetNumSignatureOutputs");
  api->get_input_name = (LiteRtGetSignatureInputNameFn)dlsym(
      api->library, "LiteRtGetSignatureInputName");
  api->get_output_name = (LiteRtGetSignatureOutputNameFn)dlsym(
      api->library, "LiteRtGetSignatureOutputName");
  api->get_input_tensor = (LiteRtGetSignatureInputTensorByIndexFn)dlsym(
      api->library, "LiteRtGetSignatureInputTensorByIndex");
  api->get_output_tensor = (LiteRtGetSignatureOutputTensorByIndexFn)dlsym(
      api->library, "LiteRtGetSignatureOutputTensorByIndex");
  api->get_ranked_tensor_type = (LiteRtGetRankedTensorTypeFn)dlsym(
      api->library, "LiteRtGetRankedTensorType");
  api->get_input_requirements =
      (LiteRtGetCompiledModelInputBufferRequirementsFn)dlsym(
          api->library, "LiteRtGetCompiledModelInputBufferRequirements");
  api->get_output_requirements =
      (LiteRtGetCompiledModelOutputBufferRequirementsFn)dlsym(
          api->library, "LiteRtGetCompiledModelOutputBufferRequirements");
  api->create_buffer = (LiteRtCreateManagedTensorBufferFromRequirementsFn)dlsym(
      api->library, "LiteRtCreateManagedTensorBufferFromRequirements");
  api->destroy_buffer = (LiteRtDestroyTensorBufferFn)dlsym(
      api->library, "LiteRtDestroyTensorBuffer");
  api->lock_buffer =
      (LiteRtLockTensorBufferFn)dlsym(api->library, "LiteRtLockTensorBuffer");
  api->unlock_buffer = (LiteRtUnlockTensorBufferFn)dlsym(
      api->library, "LiteRtUnlockTensorBuffer");
  api->get_buffer_size = (LiteRtGetTensorBufferSizeFn)dlsym(
      api->library, "LiteRtGetTensorBufferSize");
  api->run_compiled_model = (LiteRtRunCompiledModelFn)dlsym(
      api->library, "LiteRtRunCompiledModel");

  {
    const char *missing_symbol = missing_litert_invocation_symbol(api);
    if (missing_symbol != NULL) {
      snprintf(message, message_len,
               "LiteRT C API compatibility failure: missing required symbol %s",
               missing_symbol);
      snprintf(last_litert_loader_error, sizeof(last_litert_loader_error),
               "missing required symbol %s", missing_symbol);
      close_litert_invocation_api(api);
      return 0;
    }
  }

  return 1;
}

/* Validate the explicitly configured LiteRT library against the C API
 * required by the invocation adapter. This checks loading and symbol presence,
 * not model compatibility or successful inference. */
int aqli_edge_runtime_check_litert_library(char *out_message,
                                           size_t message_capacity) {
  if (out_message == NULL || message_capacity == 0) {
    set_error("out_message and message_capacity are required");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }
  out_message[0] = '\0';
#if defined(_WIN32)
  snprintf(out_message, message_capacity,
           "LiteRT dynamic-library probing is unsupported on Windows");
  set_error(out_message);
  return AQLI_EDGE_ERROR_UNSUPPORTED_FEATURE;
#else
  {
    AqliEdgeLiteRtInvocationApi api;
    char message[512] = "";
    if (!load_litert_invocation_api(&api, message, sizeof(message))) {
      snprintf(out_message, message_capacity, "%s",
               message[0] == '\0' ? "LiteRT C API could not be loaded" : message);
      set_error(out_message);
      return AQLI_EDGE_ERROR_BACKEND_NOT_LINKED;
    }
    close_litert_invocation_api(&api);
    snprintf(out_message, message_capacity,
             "LiteRT library loaded and required invocation symbols are present");
    set_error(NULL);
    return AQLI_EDGE_OK;
  }
#endif
}

static void close_litert_compiled_slice(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtCompiledSlice *slice) {
  if (api == NULL || slice == NULL) {
    return;
  }
  if (slice->compiled_model != NULL && api->destroy_compiled_model != NULL) {
    api->destroy_compiled_model(slice->compiled_model);
  }
  if (slice->model != NULL && api->destroy_model != NULL) {
    api->destroy_model(slice->model);
  }
  unmap_model_slice(slice->fd, slice->mapping, slice->map_len);
  memset(slice, 0, sizeof(*slice));
  slice->fd = -1;
}

static int open_litert_compiled_slice(
    const AqliEdgeLiteRtInvocationApi *api, const char *path,
    unsigned long long offset, unsigned long long bytes, void *environment,
    void *options, AqliEdgeLiteRtCompiledSlice *slice, char *message,
    size_t message_len) {
  int status;

  if (slice == NULL) {
    snprintf(message, message_len, "internal LiteRT slice holder missing");
    return 0;
  }
  memset(slice, 0, sizeof(*slice));
  slice->fd = -1;
  if (api == NULL || environment == NULL || options == NULL) {
    snprintf(message, message_len, "internal LiteRT compile arguments missing");
    return 0;
  }
  if (!map_model_slice(path, offset, bytes, &slice->fd, &slice->mapping,
                       &slice->map_len, &slice->delta, message, message_len)) {
    return 0;
  }
  status = api->create_model((const unsigned char *)slice->mapping +
                                 slice->delta,
                             (size_t)bytes, &slice->model);
  if (status != 0 || slice->model == NULL) {
    snprintf(message, message_len, "LiteRT model load failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    close_litert_compiled_slice(api, slice);
    return 0;
  }
  status = api->create_compiled_model(environment, slice->model, options,
                                      &slice->compiled_model);
  if (status != 0 || slice->compiled_model == NULL) {
    snprintf(message, message_len, "LiteRT graph compilation failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    close_litert_compiled_slice(api, slice);
    return 0;
  }
  return 1;
}

static void close_litert_signature_buffers(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtSignatureBuffers *buffers) {
  if (api == NULL || buffers == NULL) {
    return;
  }
  destroy_litert_tensor_buffers(buffers->input_buffers, buffers->input_count,
                                api->destroy_buffer);
  destroy_litert_tensor_buffers(buffers->output_buffers, buffers->output_count,
                                api->destroy_buffer);
  memset(buffers, 0, sizeof(*buffers));
}

static int create_litert_signature_buffers(
    const AqliEdgeLiteRtInvocationApi *api, void *environment,
    void *compiled_model, void *model, const char *signature_key,
    AqliEdgeLiteRtSignatureBuffers *buffers, char *message,
    size_t message_len) {
  size_t signature_count = 0;
  size_t i;
  int status;

  if (buffers == NULL) {
    snprintf(message, message_len, "internal LiteRT buffer holder missing");
    return 0;
  }
  memset(buffers, 0, sizeof(*buffers));
  if (api == NULL || environment == NULL || compiled_model == NULL ||
      model == NULL || signature_key == NULL) {
    snprintf(message, message_len, "internal LiteRT signature arguments missing");
    return 0;
  }

  status = api->get_num_signatures(model, &signature_count);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT signature count failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  for (i = 0; i < signature_count; i++) {
    void *candidate = NULL;
    const char *key = NULL;
    status = api->get_signature(model, i, &candidate);
    if (status != 0 || candidate == NULL ||
        api->get_signature_key(candidate, &key) != 0 || key == NULL) {
      continue;
    }
    if (string_equals(key, signature_key)) {
      buffers->signature = candidate;
      buffers->signature_index = i;
      break;
    }
  }
  if (buffers->signature == NULL) {
    snprintf(message, message_len, "LiteRT signature '%s' was not found",
             signature_key);
    return 0;
  }
  if (api->get_num_inputs(buffers->signature, &buffers->input_count) != 0 ||
      api->get_num_outputs(buffers->signature, &buffers->output_count) != 0) {
    snprintf(message, message_len,
             "LiteRT signature '%s' I/O count is unavailable", signature_key);
    return 0;
  }
  if (buffers->input_count > AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS ||
      buffers->output_count > AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS) {
    snprintf(message, message_len,
             "LiteRT signature '%s' I/O count is too large: %zu/%zu",
             signature_key, buffers->input_count, buffers->output_count);
    return 0;
  }

  for (i = 0; i < buffers->input_count; i++) {
    const char *name = NULL;
    void *tensor = NULL;
    void *requirements = NULL;
    unsigned long long tensor_type_words[AQLI_EDGE_LITERT_TENSOR_TYPE_BYTES /
                                         sizeof(unsigned long long)];

    memset(tensor_type_words, 0, sizeof(tensor_type_words));
    status = api->get_input_name(buffers->signature, i, &name);
    if (status == 0) {
      status = api->get_input_tensor(buffers->signature, i, &tensor);
    }
    if (status == 0) {
      status = api->get_ranked_tensor_type(tensor, tensor_type_words);
    }
    if (status == 0) {
      status = api->get_input_requirements(compiled_model,
                                           buffers->signature_index, i,
                                           &requirements);
    }
    if (status == 0) {
      status = api->create_buffer(environment, tensor_type_words, requirements,
                                  &buffers->input_buffers[i]);
    }
    if (status != 0 || buffers->input_buffers[i] == NULL) {
      snprintf(message, message_len,
               "LiteRT input buffer creation failed for '%s'%s%s",
               signature_key, api->status_string == NULL ? "" : ": ",
               litert_status_message(api->status_string, status));
      close_litert_signature_buffers(api, buffers);
      return 0;
    }
    status = api->get_buffer_size(buffers->input_buffers[i],
                                  &buffers->input_buffer_sizes[i]);
    if (status != 0) {
      snprintf(message, message_len,
               "LiteRT input buffer size failed for '%s'%s%s", signature_key,
               api->status_string == NULL ? "" : ": ",
               litert_status_message(api->status_string, status));
      close_litert_signature_buffers(api, buffers);
      return 0;
    }
    snprintf(buffers->input_names[i], sizeof(buffers->input_names[i]), "%s",
             name == NULL ? "" : name);
  }

  for (i = 0; i < buffers->output_count; i++) {
    const char *name = NULL;
    void *tensor = NULL;
    void *requirements = NULL;
    unsigned long long tensor_type_words[AQLI_EDGE_LITERT_TENSOR_TYPE_BYTES /
                                         sizeof(unsigned long long)];

    memset(tensor_type_words, 0, sizeof(tensor_type_words));
    status = api->get_output_name(buffers->signature, i, &name);
    if (status == 0) {
      status = api->get_output_tensor(buffers->signature, i, &tensor);
    }
    if (status == 0) {
      status = api->get_ranked_tensor_type(tensor, tensor_type_words);
    }
    if (status == 0) {
      status = api->get_output_requirements(compiled_model,
                                            buffers->signature_index, i,
                                            &requirements);
    }
    if (status == 0) {
      status = api->create_buffer(environment, tensor_type_words, requirements,
                                  &buffers->output_buffers[i]);
    }
    if (status != 0 || buffers->output_buffers[i] == NULL) {
      snprintf(message, message_len,
               "LiteRT output buffer creation failed for '%s'%s%s",
               signature_key, api->status_string == NULL ? "" : ": ",
               litert_status_message(api->status_string, status));
      close_litert_signature_buffers(api, buffers);
      return 0;
    }
    status = api->get_buffer_size(buffers->output_buffers[i],
                                  &buffers->output_buffer_sizes[i]);
    if (status != 0) {
      snprintf(message, message_len,
               "LiteRT output buffer size failed for '%s'%s%s", signature_key,
               api->status_string == NULL ? "" : ": ",
               litert_status_message(api->status_string, status));
      close_litert_signature_buffers(api, buffers);
      return 0;
    }
    snprintf(buffers->output_names[i], sizeof(buffers->output_names[i]), "%s",
             name == NULL ? "" : name);
  }

  return 1;
}

static int find_litert_buffer_name_index(const char names[][96], size_t count,
                                         const char *name) {
  size_t i;

  for (i = 0; i < count; i++) {
    if (string_equals(names[i], name)) {
      return (int)i;
    }
  }
  return -1;
}

static int zero_litert_input_buffer(
    const AqliEdgeLiteRtInvocationApi *api, void *buffer, size_t buffer_size,
    char *message, size_t message_len) {
  void *locked = NULL;
  int status;

  if (api == NULL || buffer == NULL) {
    snprintf(message, message_len, "internal LiteRT input buffer missing");
    return 0;
  }
  status = api->lock_buffer(buffer, &locked, AQLI_EDGE_LITERT_LOCK_WRITE);
  if (status != 0 || locked == NULL) {
    snprintf(message, message_len, "LiteRT input buffer lock failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  memset(locked, 0, buffer_size);
  status = api->unlock_buffer(buffer);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT input buffer unlock failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  return 1;
}

static int write_litert_input_i32_at(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtSignatureBuffers *buffers, int index, const char *name,
    int32_t value, char *message, size_t message_len) {
  void *locked = NULL;
  size_t buffer_size;
  int status;

  if (api == NULL || buffers == NULL || index < 0 ||
      (size_t)index >= buffers->input_count) {
    snprintf(message, message_len, "LiteRT input '%s' was not found",
             name == NULL ? "" : name);
    return 0;
  }
  buffer_size = buffers->input_buffer_sizes[index];
  status = api->lock_buffer(buffers->input_buffers[index], &locked,
                            AQLI_EDGE_LITERT_LOCK_WRITE);
  if (status != 0 || locked == NULL) {
    snprintf(message, message_len, "LiteRT input '%s' lock failed%s%s",
             name == NULL ? "" : name,
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  memset(locked, 0, buffer_size);
  if (buffer_size >= sizeof(value)) {
    memcpy(locked, &value, sizeof(value));
  }
  status = api->unlock_buffer(buffers->input_buffers[index]);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT input '%s' unlock failed%s%s",
             name == NULL ? "" : name,
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  return 1;
}

static int copy_litert_output_to_input_by_index(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtSignatureBuffers *source_buffers, int output_index,
    const char *source_name, AqliEdgeLiteRtSignatureBuffers *target_buffers,
    int input_index, const char *target_name, char *message,
    size_t message_len) {
  void *output_locked = NULL;
  void *input_locked = NULL;
  size_t output_size;
  size_t input_size;
  int status;

  if (api == NULL || source_buffers == NULL || target_buffers == NULL ||
      output_index < 0 || input_index < 0 ||
      (size_t)output_index >= source_buffers->output_count ||
      (size_t)input_index >= target_buffers->input_count) {
    snprintf(message, message_len,
             "internal LiteRT direct buffer copy arguments missing");
    return 0;
  }
  output_size = source_buffers->output_buffer_sizes[output_index];
  input_size = target_buffers->input_buffer_sizes[input_index];
  if (output_size != input_size) {
    snprintf(message, message_len,
             "LiteRT direct copy size mismatch: %s=%zu %s=%zu", source_name,
             output_size, target_name, input_size);
    return 0;
  }
  status = api->lock_buffer(source_buffers->output_buffers[output_index],
                            &output_locked, AQLI_EDGE_LITERT_LOCK_READ);
  if (status == 0) {
    status = api->lock_buffer(target_buffers->input_buffers[input_index],
                              &input_locked, AQLI_EDGE_LITERT_LOCK_WRITE);
  }
  if (status != 0 || output_locked == NULL || input_locked == NULL) {
    if (output_locked != NULL) {
      api->unlock_buffer(source_buffers->output_buffers[output_index]);
    }
    snprintf(message, message_len, "LiteRT direct copy lock failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  if (output_size > 0) {
    memcpy(input_locked, output_locked, output_size);
  }
  status = api->unlock_buffer(target_buffers->input_buffers[input_index]);
  if (api->unlock_buffer(source_buffers->output_buffers[output_index]) != 0 &&
      status == 0) {
    status = -1;
  }
  if (status != 0) {
    snprintf(message, message_len, "LiteRT direct copy unlock failed");
    return 0;
  }
  return 1;
}

static void collect_litert_kv_cache_bindings(
    const AqliEdgeLiteRtSignatureBuffers *buffers,
    AqliEdgeLiteRtKvCacheBindings *bindings) {
  size_t i;

  if (bindings == NULL) {
    return;
  }
  memset(bindings, 0, sizeof(*bindings));
  if (buffers == NULL) {
    return;
  }
  for (i = 0; i < buffers->output_count &&
              bindings->count < AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS;
       i++) {
    const char *name = buffers->output_names[i];
    int input_index;

    if (!contains_value(name, "kv_cache")) {
      continue;
    }
    input_index = find_litert_buffer_name_index(buffers->input_names,
                                                buffers->input_count, name);
    if (input_index < 0) {
      continue;
    }
    bindings->input_indices[bindings->count] = input_index;
    bindings->output_indices[bindings->count] = (int)i;
    snprintf(bindings->names[bindings->count],
             sizeof(bindings->names[bindings->count]), "%s", name);
    bindings->count++;
  }
}

static int carry_litert_kv_cache_outputs_by_bindings(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtSignatureBuffers *buffers,
    const AqliEdgeLiteRtKvCacheBindings *bindings, int *out_copied_count,
    char *message, size_t message_len) {
  size_t i;

  if (out_copied_count != NULL) {
    *out_copied_count = 0;
  }
  if (api == NULL || buffers == NULL || bindings == NULL) {
    snprintf(message, message_len, "internal LiteRT KV cache buffers missing");
    return 0;
  }
  for (i = 0; i < bindings->count; i++) {
    if (!copy_litert_output_to_input_by_index(
            api, buffers, bindings->output_indices[i], bindings->names[i],
            buffers, bindings->input_indices[i], bindings->names[i], message,
            message_len)) {
      return 0;
    }
  }
  if (out_copied_count != NULL) {
    *out_copied_count = (int)bindings->count;
  }
  return 1;
}

static void append_text(char *out, size_t out_len, const char *text) {
  size_t used;

  if (out == NULL || out_len == 0 || text == NULL) {
    return;
  }
  used = strlen(out);
  if (used >= out_len) {
    return;
  }
  snprintf(out + used, out_len - used, "%s", text);
}

#if !defined(_WIN32)
static int file_is_readable(const char *path) {
  struct stat stat_buffer;

  return path != NULL && path[0] != '\0' && stat(path, &stat_buffer) == 0 &&
         S_ISREG(stat_buffer.st_mode);
}

static void dirname_copy(const char *path, char *out, size_t out_len) {
  const char *slash;
  size_t len;

  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (path == NULL || path[0] == '\0') {
    return;
  }
  slash = strrchr(path, '/');
  if (slash == NULL) {
    snprintf(out, out_len, ".");
    return;
  }
  len = (size_t)(slash - path);
  if (len >= out_len) {
    len = out_len - 1;
  }
  memcpy(out, path, len);
  out[len] = '\0';
}

static const char *basename_pointer(const char *path) {
  const char *base;
  const char *windows_base;

  if (path == NULL) {
    return "";
  }
  base = strrchr(path, '/');
  windows_base = strrchr(path, '\\');
  if (windows_base != NULL && (base == NULL || windows_base > base)) {
    base = windows_base;
  }
  return base == NULL ? path : base + 1;
}

static void remove_substring_in_place(char *value, const char *needle) {
  char *position;
  size_t needle_len;

  if (value == NULL || needle == NULL || needle[0] == '\0') {
    return;
  }
  needle_len = strlen(needle);
  while ((position = strstr(value, needle)) != NULL) {
    memmove(position, position + needle_len,
            strlen(position + needle_len) + 1);
  }
}

static void strip_mobile_model_suffix(char *value) {
  const char *extensions[] = {".litertlm", ".task", ".tflite", ".tfl"};
  size_t i;

  if (value == NULL || value[0] == '\0') {
    return;
  }
  for (i = 0; i < sizeof(extensions) / sizeof(extensions[0]); i++) {
    const char *extension = extensions[i];
    size_t value_len = strlen(value);
    size_t extension_len = strlen(extension);
    char *extension_start;
    char *qualcomm_start;

    if (extension_len > value_len ||
        strcmp(value + value_len - extension_len, extension) != 0) {
      continue;
    }

    extension_start = value + value_len - extension_len;
    qualcomm_start = strstr(value, "_qualcomm_");
    if (qualcomm_start != NULL && qualcomm_start < extension_start) {
      *qualcomm_start = '\0';
    } else {
      *extension_start = '\0';
    }
    return;
  }
}

static void normalize_tokenizer_search_hint(const char *raw, char *out,
                                            size_t out_len) {
  char working[512];
  size_t i;
  size_t written = 0;
  int last_was_dash = 0;
  const char *base;

  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (raw == NULL || raw[0] == '\0') {
    return;
  }

  base = basename_pointer(raw);
  for (i = 0; base[i] != '\0' && i < sizeof(working) - 1; i++) {
    working[i] = (char)tolower((unsigned char)base[i]);
  }
  working[i] = '\0';

  strip_mobile_model_suffix(working);
  remove_substring_in_place(working, "-web");
  remove_substring_in_place(working, "-litert-lm");
  remove_substring_in_place(working, "-litert");
  if (starts_with(working, "litert-community__")) {
    memmove(working, working + strlen("litert-community__"),
            strlen(working + strlen("litert-community__")) + 1);
  } else if (starts_with(working, "litert-community-")) {
    memmove(working, working + strlen("litert-community-"),
            strlen(working + strlen("litert-community-")) + 1);
  }

  for (i = 0; working[i] != '\0' && written + 1 < out_len; i++) {
    unsigned char ch = (unsigned char)working[i];
    int allowed = isalnum(ch) || ch == '.' || ch == '_' || ch == '-';
    char next = allowed ? (char)ch : '-';
    if (next == '-') {
      if (last_was_dash || written == 0) {
        last_was_dash = 1;
        continue;
      }
      last_was_dash = 1;
    } else {
      last_was_dash = 0;
    }
    out[written++] = next;
  }
  while (written > 0 &&
         (out[written - 1] == '-' || out[written - 1] == '_' ||
          out[written - 1] == '.')) {
    written--;
  }
  out[written] = '\0';
}

static int add_tokenizer_search_hint(char hints[][256], size_t *hint_count,
                                     size_t max_hints, const char *raw) {
  char normalized[256];
  char suffix_hint[256];
  char *separator = NULL;
  char *cursor;
  size_t i;

  if (hints == NULL || hint_count == NULL || *hint_count >= max_hints) {
    return 0;
  }
  normalize_tokenizer_search_hint(raw, normalized, sizeof(normalized));
  if (normalized[0] == '\0') {
    return 0;
  }
  for (i = 0; i < *hint_count; i++) {
    if (string_equals(hints[i], normalized)) {
      return 0;
    }
  }
  snprintf(hints[*hint_count], 256, "%s", normalized);
  (*hint_count)++;

  cursor = normalized;
  while ((cursor = strstr(cursor, "__")) != NULL) {
    separator = cursor;
    cursor += 2;
  }
  if (separator != NULL && separator[2] != '\0' && *hint_count < max_hints) {
    snprintf(suffix_hint, sizeof(suffix_hint), "%s", separator + 2);
    return add_tokenizer_search_hint(hints, hint_count, max_hints, suffix_hint);
  }
  return 1;
}

static int should_use_parent_tokenizer_hint(const char *raw_parent_name,
                                            const char *parent_hint,
                                            char hints[][256],
                                            size_t hint_count) {
  char lower_parent[256];
  size_t i;

  if (raw_parent_name == NULL || parent_hint == NULL ||
      parent_hint[0] == '\0') {
    return 0;
  }
  for (i = 0; i < hint_count; i++) {
    if (string_equals(hints[i], parent_hint)) {
      return 0;
    }
  }
  for (i = 0; raw_parent_name[i] != '\0' && i < sizeof(lower_parent) - 1; i++) {
    lower_parent[i] = (char)tolower((unsigned char)raw_parent_name[i]);
  }
  lower_parent[i] = '\0';
  return strstr(lower_parent, "__") != NULL ||
         strstr(lower_parent, "litert-community") != NULL ||
         strstr(parent_hint, "gemma") != NULL ||
         strstr(lower_parent, "-litert-lm") != NULL;
}

static size_t tokenizer_search_hints_for_model(const char *model_path,
                                               char hints[][256],
                                               size_t max_hints) {
  char model_dir[1024];
  char parent_hint[256];
  const char *parent_name;
  size_t hint_count = 0;

  add_tokenizer_search_hint(hints, &hint_count, max_hints,
                            basename_pointer(model_path));
  dirname_copy(model_path, model_dir, sizeof(model_dir));
  parent_name = basename_pointer(model_dir);
  normalize_tokenizer_search_hint(parent_name, parent_hint,
                                  sizeof(parent_hint));
  if (should_use_parent_tokenizer_hint(parent_name, parent_hint, hints,
                                       hint_count)) {
    add_tokenizer_search_hint(hints, &hint_count, max_hints, parent_name);
  }
  return hint_count;
}

static int path_contains_any_hint(const char *path, char hints[][256],
                                  size_t hint_count) {
  char lower_path[2048];
  size_t i;
  size_t len;

  if (path == NULL || hints == NULL || hint_count == 0) {
    return 0;
  }
  len = strlen(path);
  if (len >= sizeof(lower_path)) {
    len = sizeof(lower_path) - 1;
  }
  for (i = 0; i < len; i++) {
    lower_path[i] = (char)tolower((unsigned char)path[i]);
  }
  lower_path[len] = '\0';
  for (i = 0; i < hint_count; i++) {
    if (hints[i][0] != '\0' && strstr(lower_path, hints[i]) != NULL) {
      return 1;
    }
  }
  return 0;
}

static int find_tokenizer_json_recursive(const char *dir, char hints[][256],
                                         size_t hint_count,
                                         int depth, char *out,
                                         size_t out_len) {
  DIR *handle;
  struct dirent *entry;

  if (dir == NULL || dir[0] == '\0' || hints == NULL || hint_count == 0 ||
      depth < 0) {
    return 0;
  }
  handle = opendir(dir);
  if (handle == NULL) {
    return 0;
  }
  while ((entry = readdir(handle)) != NULL) {
    char child[2048];
    struct stat stat_buffer;

    if (string_equals(entry->d_name, ".") || string_equals(entry->d_name, "..")) {
      continue;
    }
    snprintf(child, sizeof(child), "%s/%s", dir, entry->d_name);
    if (stat(child, &stat_buffer) != 0) {
      continue;
    }
    if (S_ISREG(stat_buffer.st_mode) &&
        string_equals(entry->d_name, "tokenizer.json") &&
        path_contains_any_hint(child, hints, hint_count)) {
      snprintf(out, out_len, "%s", child);
      closedir(handle);
      return 1;
    }
    if (S_ISDIR(stat_buffer.st_mode) && depth > 0 &&
        find_tokenizer_json_recursive(child, hints, hint_count, depth - 1, out,
                                      out_len)) {
      closedir(handle);
      return 1;
    }
  }
  closedir(handle);
  return 0;
}

static int find_likely_tokenizer_json(const char *root, char hints[][256],
                                      size_t hint_count, char *out,
                                      size_t out_len) {
  const char *owners[] = {"google", "litert-community"};
  char candidate[2048];
  size_t i;
  size_t owner_index;

  if (root == NULL || root[0] == '\0' || hints == NULL || hint_count == 0) {
    return 0;
  }
  for (i = 0; i < hint_count; i++) {
    if (hints[i][0] == '\0') {
      continue;
    }
    snprintf(candidate, sizeof(candidate), "%s/%s/tokenizer.json", root,
             hints[i]);
    if (file_is_readable(candidate)) {
      snprintf(out, out_len, "%s", candidate);
      return 1;
    }
    for (owner_index = 0; owner_index < sizeof(owners) / sizeof(owners[0]);
         owner_index++) {
      const char *owner = owners[owner_index];
      snprintf(candidate, sizeof(candidate), "%s/%s/%s/tokenizer.json", root,
               owner, hints[i]);
      if (file_is_readable(candidate)) {
        snprintf(out, out_len, "%s", candidate);
        return 1;
      }
      snprintf(candidate, sizeof(candidate), "%s/%s/%s/%s__%s/tokenizer.json",
               root, owner, hints[i], owner, hints[i]);
      if (file_is_readable(candidate)) {
        snprintf(out, out_len, "%s", candidate);
        return 1;
      }
      snprintf(candidate, sizeof(candidate), "%s/%s/%s-litert-lm/tokenizer.json",
               root, owner, hints[i]);
      if (file_is_readable(candidate)) {
        snprintf(out, out_len, "%s", candidate);
        return 1;
      }
    }
  }
  return 0;
}

static int find_companion_tokenizer_json(const char *model_path, char *out,
                                         size_t out_len) {
  char model_dir[1024];
  char candidate[2048];
  char hints[6][256] = {{0}};
  size_t hint_count;
  const char *home;

  if (out == NULL || out_len == 0) {
    return 0;
  }
  out[0] = '\0';
  dirname_copy(model_path, model_dir, sizeof(model_dir));
  snprintf(candidate, sizeof(candidate), "%s/tokenizer.json", model_dir);
  if (file_is_readable(candidate)) {
    snprintf(out, out_len, "%s", candidate);
    return 1;
  }

  hint_count =
      tokenizer_search_hints_for_model(model_path, hints,
                                       sizeof(hints) / sizeof(hints[0]));
  if (hint_count == 0) {
    return 0;
  }
  if (find_likely_tokenizer_json(model_dir, hints, hint_count, out, out_len) ||
      find_tokenizer_json_recursive(model_dir, hints, hint_count, 5, out,
                                    out_len)) {
    return 1;
  }
  home = getenv("HOME");
  if (home == NULL || home[0] == '\0') {
    return 0;
  }
  snprintf(candidate, sizeof(candidate), "%s/.aqli/models/blobs", home);
  if (find_likely_tokenizer_json(candidate, hints, hint_count, out, out_len) ||
      find_tokenizer_json_recursive(candidate, hints, hint_count, 5, out,
                                    out_len)) {
    return 1;
  }
  return 0;
}
#else
static int find_companion_tokenizer_json(const char *model_path, char *out,
                                         size_t out_len) {
  (void)model_path;
  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  return 0;
}
#endif

static int hex_value(char ch) {
  if (ch >= '0' && ch <= '9') {
    return ch - '0';
  }
  if (ch >= 'a' && ch <= 'f') {
    return 10 + ch - 'a';
  }
  if (ch >= 'A' && ch <= 'F') {
    return 10 + ch - 'A';
  }
  return -1;
}

static int parse_hex4(const char *cursor, unsigned int *out_value) {
  unsigned int value = 0;
  int i;

  if (cursor == NULL || out_value == NULL) {
    return 0;
  }
  for (i = 0; i < 4; i++) {
    int nibble = hex_value(cursor[i]);
    if (nibble < 0) {
      return 0;
    }
    value = (value << 4) | (unsigned int)nibble;
  }
  *out_value = value;
  return 1;
}

static void append_utf8_codepoint(unsigned int codepoint, char *out,
                                  size_t out_len, size_t *written) {
  unsigned char bytes[4];
  size_t byte_count = 0;

  if (out == NULL || out_len == 0 || written == NULL || codepoint == 0) {
    return;
  }
  if (codepoint <= 0x7F) {
    bytes[byte_count++] = (unsigned char)codepoint;
  } else if (codepoint <= 0x7FF) {
    bytes[byte_count++] = (unsigned char)(0xC0 | (codepoint >> 6));
    bytes[byte_count++] = (unsigned char)(0x80 | (codepoint & 0x3F));
  } else if (codepoint <= 0xFFFF) {
    bytes[byte_count++] = (unsigned char)(0xE0 | (codepoint >> 12));
    bytes[byte_count++] =
        (unsigned char)(0x80 | ((codepoint >> 6) & 0x3F));
    bytes[byte_count++] = (unsigned char)(0x80 | (codepoint & 0x3F));
  } else if (codepoint <= 0x10FFFF) {
    bytes[byte_count++] = (unsigned char)(0xF0 | (codepoint >> 18));
    bytes[byte_count++] =
        (unsigned char)(0x80 | ((codepoint >> 12) & 0x3F));
    bytes[byte_count++] =
        (unsigned char)(0x80 | ((codepoint >> 6) & 0x3F));
    bytes[byte_count++] = (unsigned char)(0x80 | (codepoint & 0x3F));
  } else {
    append_utf8_codepoint(0xFFFD, out, out_len, written);
    return;
  }
  if (*written + byte_count >= out_len) {
    return;
  }
  memcpy(out + *written, bytes, byte_count);
  *written += byte_count;
}

static const char *parse_json_string(const char *cursor, char *out,
                                     size_t out_len) {
  size_t written = 0;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (cursor == NULL || *cursor != '"') {
    return NULL;
  }
  cursor++;
  while (*cursor != '\0') {
    unsigned char ch = (unsigned char)*cursor++;
    if (ch == '"') {
      if (out != NULL && out_len > 0) {
        out[written < out_len ? written : out_len - 1] = '\0';
      }
      return cursor;
    }
    if (ch == '\\' && *cursor != '\0') {
      ch = (unsigned char)*cursor++;
      if (ch == 'u') {
        unsigned int code_unit;
        unsigned int codepoint;

        if (!parse_hex4(cursor, &code_unit)) {
          ch = 'u';
        } else {
          cursor += 4;
          codepoint = code_unit;
          if (code_unit >= 0xD800 && code_unit <= 0xDBFF &&
              cursor[0] == '\\' && cursor[1] == 'u') {
            unsigned int low_surrogate;
            if (parse_hex4(cursor + 2, &low_surrogate) &&
                low_surrogate >= 0xDC00 && low_surrogate <= 0xDFFF) {
              codepoint = 0x10000 +
                          (((code_unit - 0xD800) << 10) |
                           (low_surrogate - 0xDC00));
              cursor += 6;
            }
          }
          append_utf8_codepoint(codepoint, out, out_len, &written);
          continue;
        }
      } else if (ch == 'n') {
        ch = '\n';
      } else if (ch == 't') {
        ch = '\t';
      } else if (ch == 'r') {
        ch = '\r';
      } else if (ch == 'b') {
        ch = '\b';
      } else if (ch == 'f') {
        ch = '\f';
      }
    }
    if (out != NULL && out_len > 0 && written + 1 < out_len) {
      out[written++] = (char)ch;
    }
  }
  return NULL;
}

static char *read_limited_text_file(const char *path, long max_bytes,
                                    size_t *out_len);
static int read_cached_text_file(const char *path, long max_bytes,
                                 AqliEdgeTextFileRead *out_read);
static int read_cached_tokenizer_text_file(const char *path, long max_bytes,
                                           AqliEdgeTextFileRead *out_read);
static void release_text_file_read(AqliEdgeTextFileRead *read);

static int parse_token_ids_csv(const char *csv, int *ids, size_t max_ids) {
  const char *cursor = csv;
  int count = 0;

  if (csv == NULL || ids == NULL || max_ids == 0) {
    return 0;
  }
  while (*cursor != '\0' && (size_t)count < max_ids) {
    char *end = NULL;
    long value = strtol(cursor, &end, 10);

    if (end == cursor) {
      break;
    }
    ids[count++] = (int)value;
    cursor = end;
    while (*cursor == ',' || isspace((unsigned char)*cursor)) {
      cursor++;
    }
  }
  return count;
}

static int find_json_object_for_key(const char *content, const char *key,
                                    const char **out_start,
                                    const char **out_end) {
  const char *cursor;

  if (out_start != NULL) {
    *out_start = NULL;
  }
  if (out_end != NULL) {
    *out_end = NULL;
  }
  if (content == NULL || key == NULL || key[0] == '\0') {
    return 0;
  }

  cursor = content;
  while (*cursor != '\0') {
    char parsed[96];
    const char *after_string;
    const char *value_cursor;

    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_string = parse_json_string(cursor, parsed, sizeof(parsed));
    if (after_string == NULL) {
      return 0;
    }
    if (!string_equals(parsed, key)) {
      cursor = after_string;
      continue;
    }
    value_cursor = after_string;
    while (isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (*value_cursor != ':') {
      cursor = after_string;
      continue;
    }
    value_cursor++;
    while (isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (*value_cursor != '{') {
      cursor = after_string;
      continue;
    }
    {
      const char *object_cursor = value_cursor;
      int depth = 0;

      while (*object_cursor != '\0') {
        if (*object_cursor == '"') {
          const char *after_nested_string =
              parse_json_string(object_cursor, NULL, 0);
          if (after_nested_string == NULL) {
            return 0;
          }
          object_cursor = after_nested_string;
          continue;
        }
        if (*object_cursor == '{') {
          depth++;
        } else if (*object_cursor == '}') {
          depth--;
          if (depth == 0) {
            if (out_start != NULL) {
              *out_start = value_cursor + 1;
            }
            if (out_end != NULL) {
              *out_end = object_cursor;
            }
            return 1;
          }
        }
        object_cursor++;
      }
    }
    return 0;
  }
  return 0;
}

static int find_json_array_for_key(const char *content, const char *key,
                                   const char **out_start,
                                   const char **out_end) {
  const char *cursor;

  if (out_start != NULL) {
    *out_start = NULL;
  }
  if (out_end != NULL) {
    *out_end = NULL;
  }
  if (content == NULL || key == NULL || key[0] == '\0') {
    return 0;
  }

  cursor = content;
  while (*cursor != '\0') {
    char parsed[96];
    const char *after_string;
    const char *value_cursor;

    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_string = parse_json_string(cursor, parsed, sizeof(parsed));
    if (after_string == NULL) {
      return 0;
    }
    if (!string_equals(parsed, key)) {
      cursor = after_string;
      continue;
    }
    value_cursor = after_string;
    while (isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (*value_cursor != ':') {
      cursor = after_string;
      continue;
    }
    value_cursor++;
    while (isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (*value_cursor != '[') {
      cursor = after_string;
      continue;
    }
    {
      const char *array_cursor = value_cursor;
      int depth = 0;

      while (*array_cursor != '\0') {
        if (*array_cursor == '"') {
          const char *after_nested_string =
              parse_json_string(array_cursor, NULL, 0);
          if (after_nested_string == NULL) {
            return 0;
          }
          array_cursor = after_nested_string;
          continue;
        }
        if (*array_cursor == '[') {
          depth++;
        } else if (*array_cursor == ']') {
          depth--;
          if (depth == 0) {
            if (out_start != NULL) {
              *out_start = value_cursor + 1;
            }
            if (out_end != NULL) {
              *out_end = array_cursor;
            }
            return 1;
          }
        }
        array_cursor++;
      }
    }
    return 0;
  }
  return 0;
}

static const char *skip_json_array_value(const char *cursor,
                                         const char *end) {
  int array_depth = 0;
  int object_depth = 0;

  while (cursor != NULL && cursor < end && *cursor != '\0') {
    if (*cursor == '"') {
      cursor = parse_json_string(cursor, NULL, 0);
      if (cursor == NULL) {
        return end;
      }
      continue;
    }
    if (*cursor == '[') {
      array_depth++;
    } else if (*cursor == ']') {
      if (array_depth <= 0 && object_depth == 0) {
        return cursor;
      }
      array_depth--;
    } else if (*cursor == '{') {
      object_depth++;
    } else if (*cursor == '}') {
      if (object_depth > 0) {
        object_depth--;
      }
    } else if (*cursor == ',' && array_depth == 0 && object_depth == 0) {
      return cursor;
    }
    cursor++;
  }
  return cursor;
}

static const char *skip_json_object_value(const char *cursor,
                                          const char *end) {
  int array_depth = 0;
  int object_depth = 0;

  while (cursor != NULL && cursor < end && *cursor != '\0') {
    if (*cursor == '"') {
      cursor = parse_json_string(cursor, NULL, 0);
      if (cursor == NULL) {
        return end;
      }
      continue;
    }
    if (*cursor == '[') {
      array_depth++;
    } else if (*cursor == ']') {
      if (array_depth > 0) {
        array_depth--;
      }
    } else if (*cursor == '{') {
      object_depth++;
    } else if (*cursor == '}') {
      if (array_depth == 0 && object_depth == 0) {
        return cursor;
      }
      if (object_depth > 0) {
        object_depth--;
      }
    } else if (*cursor == ',' && array_depth == 0 && object_depth == 0) {
      return cursor;
    }
    cursor++;
  }
  return cursor;
}

static int parse_vocab_array_token_value(const char *cursor, const char *end,
                                         char *out, size_t out_len) {
  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (cursor == NULL || end == NULL || cursor >= end) {
    return 0;
  }
  while (cursor < end && isspace((unsigned char)*cursor)) {
    cursor++;
  }
  if (cursor >= end) {
    return 0;
  }
  if (*cursor == '"') {
    return parse_json_string(cursor, out, out_len) != NULL;
  }
  if (*cursor == '[') {
    cursor++;
    while (cursor < end && isspace((unsigned char)*cursor)) {
      cursor++;
    }
    if (cursor < end && *cursor == '"') {
      return parse_json_string(cursor, out, out_len) != NULL;
    }
  }
  return 0;
}

static int parse_json_bool_literal(const char *cursor, const char *end,
                                   int *out_value) {
  if (out_value != NULL) {
    *out_value = 0;
  }
  if (cursor == NULL || end == NULL || cursor >= end) {
    return 0;
  }
  while (cursor < end && isspace((unsigned char)*cursor)) {
    cursor++;
  }
  if (cursor + 4 <= end && strncmp(cursor, "true", 4) == 0) {
    if (out_value != NULL) {
      *out_value = 1;
    }
    return 1;
  }
  if (cursor + 5 <= end && strncmp(cursor, "false", 5) == 0) {
    if (out_value != NULL) {
      *out_value = 0;
    }
    return 1;
  }
  return 0;
}

static int parse_added_token_object_range_ext(
    const char *start, const char *end, int *out_id, char *out_content,
    size_t out_content_len, int fallback_id, int *out_special) {
  const char *cursor;
  int id = fallback_id;
  int found_content = 0;
  int special = 0;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (out_content != NULL && out_content_len > 0) {
    out_content[0] = '\0';
  }
  if (out_special != NULL) {
    *out_special = 0;
  }
  if (start == NULL || end == NULL || start >= end) {
    return 0;
  }
  cursor = start;
  while (cursor < end && isspace((unsigned char)*cursor)) {
    cursor++;
  }
  if (cursor < end && *cursor == '{') {
    cursor++;
  }
  while (cursor < end && *cursor != '\0') {
    char key[64];
    const char *after_key;
    const char *value_cursor;

    while (cursor < end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= end || *cursor == '}') {
      break;
    }
    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_key = parse_json_string(cursor, key, sizeof(key));
    if (after_key == NULL || after_key > end) {
      break;
    }
    value_cursor = after_key;
    while (value_cursor < end && isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= end || *value_cursor != ':') {
      cursor = after_key;
      continue;
    }
    value_cursor++;
    while (value_cursor < end && isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (string_equals(key, "id")) {
      char *number_end = NULL;
      long value = strtol(value_cursor, &number_end, 10);
      if (number_end != value_cursor) {
        id = (int)value;
      }
    } else if (string_equals(key, "content") && value_cursor < end &&
               *value_cursor == '"') {
      if (parse_json_string(value_cursor, out_content, out_content_len) !=
          NULL) {
        found_content = 1;
      }
    } else if (string_equals(key, "special")) {
      parse_json_bool_literal(value_cursor, end, &special);
    }
    cursor = skip_json_object_value(value_cursor, end);
    if (cursor < end && *cursor == ',') {
      cursor++;
    }
  }
  if (id < 0 || !found_content) {
    return 0;
  }
  if (out_id != NULL) {
    *out_id = id;
  }
  if (out_special != NULL) {
    *out_special = special;
  }
  return 1;
}

static int parse_added_token_object_range(const char *start, const char *end,
                                          int *out_id, char *out_content,
                                          size_t out_content_len,
                                          int fallback_id) {
  return parse_added_token_object_range_ext(start, end, out_id, out_content,
                                            out_content_len, fallback_id, NULL);
}

static int lookup_token_id_in_added_tokens_range(const char *tokens_start,
                                                 const char *tokens_end,
                                                 const char *token,
                                                 int *out_id) {
  const char *cursor;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end || token == NULL || token[0] == '\0') {
    return 0;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    const char *value_start;
    const char *value_end;
    char content[192];
    int id = -1;
    int special = 0;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end) {
      break;
    }
    value_start = cursor;
    value_end = skip_json_array_value(value_start, tokens_end);
    if (parse_added_token_object_range(value_start, value_end, &id, content,
                                       sizeof(content), -1) &&
        string_equals(content, token)) {
      if (out_id != NULL) {
        *out_id = id;
      }
      return 1;
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int lookup_token_text_in_added_tokens_range(const char *tokens_start,
                                                   const char *tokens_end,
                                                   int token_id, char *out,
                                                   size_t out_len) {
  const char *cursor;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end || token_id < 0) {
    return 0;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    const char *value_start;
    const char *value_end;
    char content[192];
    int id = -1;
    int special = 0;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end) {
      break;
    }
    value_start = cursor;
    value_end = skip_json_array_value(value_start, tokens_end);
    if (parse_added_token_object_range(value_start, value_end, &id, content,
                                       sizeof(content), -1) &&
        id == token_id) {
      if (out != NULL && out_len > 0) {
        snprintf(out, out_len, "%s", content);
      }
      return 1;
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int lookup_token_special_in_added_tokens_range(
    const char *tokens_start, const char *tokens_end, int token_id,
    const char *token, int *out_special) {
  const char *cursor;

  if (out_special != NULL) {
    *out_special = 0;
  }
  if (tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end || token_id < 0 || token == NULL ||
      token[0] == '\0') {
    return 0;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    const char *value_start;
    const char *value_end;
    char content[192];
    int id = -1;
    int special = 0;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end) {
      break;
    }
    value_start = cursor;
    value_end = skip_json_array_value(value_start, tokens_end);
    if (parse_added_token_object_range_ext(
            value_start, value_end, &id, content, sizeof(content), -1,
            &special) &&
        id == token_id && string_equals(content, token)) {
      if (out_special != NULL) {
        *out_special = special;
      }
      return 1;
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int lookup_token_id_in_added_tokens_decoder_range(
    const char *tokens_start, const char *tokens_end, const char *token,
    int *out_id) {
  const char *cursor;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end || token == NULL || token[0] == '\0') {
    return 0;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    char id_key[32];
    char content[192];
    const char *after_key;
    const char *value_cursor;
    const char *value_end;
    char *number_end = NULL;
    long key_id;
    int parsed_id = -1;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end || *cursor == '}') {
      break;
    }
    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_key = parse_json_string(cursor, id_key, sizeof(id_key));
    if (after_key == NULL || after_key > tokens_end) {
      break;
    }
    key_id = strtol(id_key, &number_end, 10);
    value_cursor = after_key;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= tokens_end || *value_cursor != ':') {
      cursor = after_key;
      continue;
    }
    value_cursor++;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value_end = skip_json_object_value(value_cursor, tokens_end);
    if (number_end != id_key && *number_end == '\0' &&
        parse_added_token_object_range(value_cursor, value_end, &parsed_id,
                                       content, sizeof(content), (int)key_id) &&
        string_equals(content, token)) {
      if (out_id != NULL) {
        *out_id = parsed_id;
      }
      return 1;
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int lookup_token_special_in_added_tokens_decoder_range(
    const char *tokens_start, const char *tokens_end, int token_id,
    const char *token, int *out_special) {
  const char *cursor;

  if (out_special != NULL) {
    *out_special = 0;
  }
  if (tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end || token_id < 0 || token == NULL ||
      token[0] == '\0') {
    return 0;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    char id_key[32];
    char content[192];
    const char *after_key;
    const char *value_cursor;
    const char *value_end;
    char *number_end = NULL;
    long key_id;
    int parsed_id = -1;
    int special = 0;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end || *cursor == '}') {
      break;
    }
    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_key = parse_json_string(cursor, id_key, sizeof(id_key));
    if (after_key == NULL || after_key > tokens_end) {
      break;
    }
    key_id = strtol(id_key, &number_end, 10);
    value_cursor = after_key;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= tokens_end || *value_cursor != ':') {
      cursor = after_key;
      continue;
    }
    value_cursor++;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value_end = skip_json_object_value(value_cursor, tokens_end);
    if (number_end != id_key && *number_end == '\0' &&
        parse_added_token_object_range_ext(value_cursor, value_end, &parsed_id,
                                           content, sizeof(content),
                                           (int)key_id, &special) &&
        parsed_id == token_id && string_equals(content, token)) {
      if (out_special != NULL) {
        *out_special = special;
      }
      return 1;
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int lookup_token_text_in_added_tokens_decoder_range(
    const char *tokens_start, const char *tokens_end, int token_id, char *out,
    size_t out_len) {
  const char *cursor;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end || token_id < 0) {
    return 0;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    char id_key[32];
    char content[192];
    const char *after_key;
    const char *value_cursor;
    const char *value_end;
    char *number_end = NULL;
    long key_id;
    int parsed_id = -1;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end || *cursor == '}') {
      break;
    }
    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_key = parse_json_string(cursor, id_key, sizeof(id_key));
    if (after_key == NULL || after_key > tokens_end) {
      break;
    }
    key_id = strtol(id_key, &number_end, 10);
    value_cursor = after_key;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= tokens_end || *value_cursor != ':') {
      cursor = after_key;
      continue;
    }
    value_cursor++;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value_end = skip_json_object_value(value_cursor, tokens_end);
    if (number_end != id_key && *number_end == '\0' &&
        parse_added_token_object_range(value_cursor, value_end, &parsed_id,
                                       content, sizeof(content), (int)key_id) &&
        parsed_id == token_id) {
      if (out != NULL && out_len > 0) {
        snprintf(out, out_len, "%s", content);
      }
      return 1;
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int lookup_token_special_in_added_tokens_content(const char *content,
                                                        int token_id,
                                                        const char *token) {
  const char *tokens_start = NULL;
  const char *tokens_end = NULL;
  int special = 0;

  if (find_json_array_for_key(content, "added_tokens", &tokens_start,
                              &tokens_end) &&
      lookup_token_special_in_added_tokens_range(
          tokens_start, tokens_end, token_id, token, &special)) {
    return special;
  }
  if (find_json_object_for_key(content, "added_tokens_decoder", &tokens_start,
                               &tokens_end) &&
      lookup_token_special_in_added_tokens_decoder_range(
          tokens_start, tokens_end, token_id, token, &special)) {
    return special;
  }
  return 0;
}

static int lookup_token_id_in_added_tokens_content(const char *content,
                                                   const char *token,
                                                   int *out_id) {
  const char *tokens_start = NULL;
  const char *tokens_end = NULL;

  if (find_json_array_for_key(content, "added_tokens", &tokens_start,
                              &tokens_end) &&
      lookup_token_id_in_added_tokens_range(tokens_start, tokens_end, token,
                                            out_id)) {
    return 1;
  }
  if (find_json_object_for_key(content, "added_tokens_decoder", &tokens_start,
                               &tokens_end)) {
    return lookup_token_id_in_added_tokens_decoder_range(
        tokens_start, tokens_end, token, out_id);
  }
  return 0;
}

static int lookup_token_text_in_added_tokens_content(const char *content,
                                                     int token_id, char *out,
                                                     size_t out_len) {
  const char *tokens_start = NULL;
  const char *tokens_end = NULL;

  if (find_json_array_for_key(content, "added_tokens", &tokens_start,
                              &tokens_end) &&
      lookup_token_text_in_added_tokens_range(tokens_start, tokens_end, token_id,
                                              out, out_len)) {
    return 1;
  }
  if (find_json_object_for_key(content, "added_tokens_decoder", &tokens_start,
                               &tokens_end)) {
    return lookup_token_text_in_added_tokens_decoder_range(
        tokens_start, tokens_end, token_id, out, out_len);
  }
  return 0;
}

static char *duplicate_tokenizer_index_token(const char *token) {
  size_t len;
  char *copy;

  if (token == NULL) {
    return NULL;
  }
  len = strlen(token);
  copy = (char *)malloc(len + 1);
  if (copy == NULL) {
    return NULL;
  }
  memcpy(copy, token, len + 1);
  return copy;
}

static int tokenizer_index_token_order_compare(const void *left,
                                               const void *right) {
  const AqliEdgeTokenizerIndexTokenOrder *a =
      (const AqliEdgeTokenizerIndexTokenOrder *)left;
  const AqliEdgeTokenizerIndexTokenOrder *b =
      (const AqliEdgeTokenizerIndexTokenOrder *)right;
  int token_compare = strcmp(a->token, b->token);

  if (token_compare != 0) {
    return token_compare;
  }
  if (a->entry_index < b->entry_index) {
    return -1;
  }
  if (a->entry_index > b->entry_index) {
    return 1;
  }
  return 0;
}

static int tokenizer_index_id_order_compare(const void *left,
                                            const void *right) {
  const AqliEdgeTokenizerIndexIdOrder *a =
      (const AqliEdgeTokenizerIndexIdOrder *)left;
  const AqliEdgeTokenizerIndexIdOrder *b =
      (const AqliEdgeTokenizerIndexIdOrder *)right;

  if (a->token_id < b->token_id) {
    return -1;
  }
  if (a->token_id > b->token_id) {
    return 1;
  }
  if (a->entry_index < b->entry_index) {
    return -1;
  }
  if (a->entry_index > b->entry_index) {
    return 1;
  }
  return 0;
}

static void clear_tokenizer_index_slot_unlocked(
    AqliEdgeTokenizerIndex *index) {
  size_t i;

  if (index == NULL) {
    return;
  }
  for (i = 0; i < index->entry_count; i++) {
    free(index->entries[i].token);
  }
  free(index->entries);
  free(index->token_order);
  free(index->id_order);
  memset(index, 0, sizeof(*index));
}

static void clear_tokenizer_index_for_content_unlocked(const char *content) {
  size_t i;

  if (content == NULL) {
    return;
  }
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid &&
        tokenizer_index_cache[i].content == content) {
      clear_tokenizer_index_slot_unlocked(&tokenizer_index_cache[i]);
    }
  }
}

static void clear_tokenizer_index_cache_unlocked(void) {
  size_t i;

  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    clear_tokenizer_index_slot_unlocked(&tokenizer_index_cache[i]);
  }
  tokenizer_index_cache_tick = 0;
}

static int tokenizer_index_append(AqliEdgeTokenizerIndex *index,
                                  int token_id, const char *token,
                                  int added_token, int special_token) {
  AqliEdgeTokenizerIndexEntry *entries;
  char *token_copy;
  size_t next_capacity;

  if (index == NULL || token_id < 0 || token == NULL) {
    return 0;
  }
  if (index->entry_count >= AQLI_EDGE_TOKENIZER_INDEX_MAX_ENTRIES) {
    index->truncated = 1;
    return 0;
  }
  if (index->entry_count >= index->entry_capacity) {
    next_capacity = index->entry_capacity == 0 ? 4096
                                               : index->entry_capacity * 2;
    if (next_capacity > AQLI_EDGE_TOKENIZER_INDEX_MAX_ENTRIES) {
      next_capacity = AQLI_EDGE_TOKENIZER_INDEX_MAX_ENTRIES;
    }
    entries = (AqliEdgeTokenizerIndexEntry *)realloc(
        index->entries, next_capacity * sizeof(*entries));
    if (entries == NULL) {
      index->truncated = 1;
      return 0;
    }
    index->entries = entries;
    index->entry_capacity = next_capacity;
  }
  token_copy = duplicate_tokenizer_index_token(token);
  if (token_copy == NULL) {
    index->truncated = 1;
    return 0;
  }
  index->entries[index->entry_count].token_id = token_id;
  index->entries[index->entry_count].token = token_copy;
  index->entries[index->entry_count].added_token = added_token ? 1 : 0;
  index->entries[index->entry_count].special_token =
      special_token ? 1 : 0;
  if (strlen(token_copy) > index->max_token_bytes) {
    index->max_token_bytes = strlen(token_copy);
  }
  index->entry_count++;
  return 1;
}

static void tokenizer_index_parse_vocab_object(AqliEdgeTokenizerIndex *index,
                                               const char *vocab_start,
                                               const char *vocab_end) {
  const char *cursor;

  if (index == NULL || vocab_start == NULL || vocab_end == NULL ||
      vocab_start >= vocab_end) {
    return;
  }
  cursor = vocab_start;
  while (cursor < vocab_end && *cursor != '\0') {
    char token[192];
    const char *after_string;
    const char *value_cursor;
    long value;
    char *end = NULL;

    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_string = parse_json_string(cursor, token, sizeof(token));
    if (after_string == NULL || after_string > vocab_end) {
      index->truncated = 1;
      return;
    }
    value_cursor = after_string;
    while (value_cursor < vocab_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= vocab_end || *value_cursor != ':') {
      cursor = after_string;
      continue;
    }
    value_cursor++;
    while (value_cursor < vocab_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value = strtol(value_cursor, &end, 10);
    if (end != value_cursor) {
      tokenizer_index_append(index, (int)value, token, 0, 0);
    }
    cursor = after_string;
  }
}

static void tokenizer_index_parse_vocab_array(AqliEdgeTokenizerIndex *index,
                                              const char *vocab_start,
                                              const char *vocab_end) {
  const char *cursor;
  int token_id = 0;

  if (index == NULL || vocab_start == NULL || vocab_end == NULL ||
      vocab_start >= vocab_end) {
    return;
  }
  cursor = vocab_start;
  while (cursor < vocab_end && *cursor != '\0') {
    const char *value_start;
    char token[192];

    while (cursor < vocab_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= vocab_end) {
      break;
    }
    value_start = cursor;
    if (parse_vocab_array_token_value(value_start, vocab_end, token,
                                      sizeof(token))) {
      tokenizer_index_append(index, token_id, token, 0, 0);
    }
    cursor = skip_json_array_value(value_start, vocab_end);
    if (cursor < vocab_end && *cursor == ',') {
      cursor++;
    }
    token_id++;
  }
}

static void tokenizer_index_parse_added_tokens_array(
    AqliEdgeTokenizerIndex *index, const char *tokens_start,
    const char *tokens_end) {
  const char *cursor;

  if (index == NULL || tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end) {
    return;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    const char *value_start;
    const char *value_end;
    char content[192];
    int id = -1;
    int special = 0;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end) {
      break;
    }
    value_start = cursor;
    value_end = skip_json_array_value(value_start, tokens_end);
    if (parse_added_token_object_range_ext(value_start, value_end, &id, content,
                                           sizeof(content), -1, &special)) {
      tokenizer_index_append(index, id, content, 1, special);
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
}

static void tokenizer_index_parse_added_tokens_decoder(
    AqliEdgeTokenizerIndex *index, const char *tokens_start,
    const char *tokens_end) {
  const char *cursor;

  if (index == NULL || tokens_start == NULL || tokens_end == NULL ||
      tokens_start >= tokens_end) {
    return;
  }
  cursor = tokens_start;
  while (cursor < tokens_end && *cursor != '\0') {
    char id_key[32];
    char content[192];
    const char *after_key;
    const char *value_cursor;
    const char *value_end;
    char *number_end = NULL;
    long key_id;
    int parsed_id = -1;
    int special = 0;

    while (cursor < tokens_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= tokens_end || *cursor == '}') {
      break;
    }
    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_key = parse_json_string(cursor, id_key, sizeof(id_key));
    if (after_key == NULL || after_key > tokens_end) {
      break;
    }
    key_id = strtol(id_key, &number_end, 10);
    value_cursor = after_key;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= tokens_end || *value_cursor != ':') {
      cursor = after_key;
      continue;
    }
    value_cursor++;
    while (value_cursor < tokens_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value_end = skip_json_object_value(value_cursor, tokens_end);
    if (number_end != id_key && *number_end == '\0' &&
        parse_added_token_object_range_ext(value_cursor, value_end, &parsed_id,
                                           content, sizeof(content),
                                           (int)key_id, &special)) {
      tokenizer_index_append(index, parsed_id, content, 1, special);
    }
    cursor = value_end;
    if (cursor < tokens_end && *cursor == ',') {
      cursor++;
    }
  }
}

static int build_tokenizer_index_search_orders(AqliEdgeTokenizerIndex *index) {
  size_t i;

  if (index == NULL || index->entry_count == 0) {
    return 0;
  }
  index->token_order = (AqliEdgeTokenizerIndexTokenOrder *)malloc(
      index->entry_count * sizeof(*index->token_order));
  index->id_order = (AqliEdgeTokenizerIndexIdOrder *)malloc(
      index->entry_count * sizeof(*index->id_order));
  if (index->token_order == NULL || index->id_order == NULL) {
    free(index->token_order);
    free(index->id_order);
    index->token_order = NULL;
    index->id_order = NULL;
    return 0;
  }
  for (i = 0; i < index->entry_count; i++) {
    index->token_order[i].token = index->entries[i].token;
    index->token_order[i].entry_index = i;
    index->id_order[i].token_id = index->entries[i].token_id;
    index->id_order[i].entry_index = i;
  }
  qsort(index->token_order, index->entry_count, sizeof(*index->token_order),
        tokenizer_index_token_order_compare);
  qsort(index->id_order, index->entry_count, sizeof(*index->id_order),
        tokenizer_index_id_order_compare);
  return 1;
}

static int build_tokenizer_index(const char *content,
                                 AqliEdgeTokenizerIndex *index) {
  const char *vocab_start = NULL;
  const char *vocab_end = NULL;
  const char *tokens_start = NULL;
  const char *tokens_end = NULL;

  if (content == NULL || index == NULL) {
    return 0;
  }
  memset(index, 0, sizeof(*index));
  index->valid = 1;
  index->content = content;
  if (find_json_object_for_key(content, "vocab", &vocab_start, &vocab_end)) {
    tokenizer_index_parse_vocab_object(index, vocab_start, vocab_end);
  } else if (find_json_array_for_key(content, "vocab", &vocab_start,
                                     &vocab_end)) {
    tokenizer_index_parse_vocab_array(index, vocab_start, vocab_end);
  }
  if (find_json_array_for_key(content, "added_tokens", &tokens_start,
                              &tokens_end)) {
    tokenizer_index_parse_added_tokens_array(index, tokens_start, tokens_end);
  }
  if (find_json_object_for_key(content, "added_tokens_decoder", &tokens_start,
                               &tokens_end)) {
    tokenizer_index_parse_added_tokens_decoder(index, tokens_start, tokens_end);
  }
  if (index->entry_count == 0) {
    clear_tokenizer_index_slot_unlocked(index);
    return 0;
  }
  if (!build_tokenizer_index_search_orders(index)) {
    clear_tokenizer_index_slot_unlocked(index);
    return 0;
  }
  return 1;
}

static int lookup_token_id_in_tokenizer_index_slot(
    const AqliEdgeTokenizerIndex *index, const char *token, int *out_id) {
  size_t low = 0;
  size_t high;
  size_t scan;
  size_t best_entry_index = 0;
  int found = 0;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (index == NULL || token == NULL || token[0] == '\0' ||
      index->token_order == NULL || index->entry_count == 0) {
    return 0;
  }
  high = index->entry_count;
  while (low < high) {
    size_t mid = low + (high - low) / 2;
    int compare = strcmp(index->token_order[mid].token, token);

    if (compare < 0) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  if (low >= index->entry_count ||
      !string_equals(index->token_order[low].token, token)) {
    return 0;
  }
  for (scan = low; scan < index->entry_count &&
                 string_equals(index->token_order[scan].token, token);
       scan++) {
    best_entry_index = index->token_order[scan].entry_index;
    found = 1;
  }
  if (found && out_id != NULL) {
    *out_id = index->entries[best_entry_index].token_id;
  }
  return found;
}

static int find_tokenizer_index_entry_by_id_slot(
    const AqliEdgeTokenizerIndex *index, int token_id, const char *token,
    int require_token_match, size_t *out_entry_index) {
  size_t low = 0;
  size_t high;
  size_t scan;
  size_t best_entry_index = 0;
  int found = 0;

  if (out_entry_index != NULL) {
    *out_entry_index = 0;
  }
  if (index == NULL || token_id < 0 || index->id_order == NULL ||
      index->entry_count == 0) {
    return 0;
  }
  if (require_token_match && (token == NULL || token[0] == '\0')) {
    return 0;
  }
  high = index->entry_count;
  while (low < high) {
    size_t mid = low + (high - low) / 2;

    if (index->id_order[mid].token_id < token_id) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  if (low >= index->entry_count ||
      index->id_order[low].token_id != token_id) {
    return 0;
  }
  for (scan = low; scan < index->entry_count &&
                 index->id_order[scan].token_id == token_id;
       scan++) {
    size_t entry_index = index->id_order[scan].entry_index;

    if (!require_token_match ||
        string_equals(index->entries[entry_index].token, token)) {
      best_entry_index = entry_index;
      found = 1;
    }
  }
  if (found && out_entry_index != NULL) {
    *out_entry_index = best_entry_index;
  }
  return found;
}

static int lookup_token_text_in_tokenizer_index_slot(
    const AqliEdgeTokenizerIndex *index, int token_id, char *out,
    size_t out_len, int *out_special) {
  size_t entry_index = 0;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (out_special != NULL) {
    *out_special = 0;
  }
  if (!find_tokenizer_index_entry_by_id_slot(index, token_id, NULL, 0,
                                             &entry_index)) {
    return 0;
  }
  if (out != NULL && out_len > 0) {
    snprintf(out, out_len, "%s", index->entries[entry_index].token);
  }
  if (out_special != NULL) {
    *out_special = index->entries[entry_index].special_token;
  }
  return 1;
}

static int lookup_token_special_in_tokenizer_index_slot(
    const AqliEdgeTokenizerIndex *index, int token_id, const char *token,
    int *out_special) {
  size_t entry_index = 0;

  if (out_special != NULL) {
    *out_special = 0;
  }
  if (!find_tokenizer_index_entry_by_id_slot(index, token_id, token, 1,
                                             &entry_index)) {
    return 0;
  }
  if (out_special != NULL) {
    *out_special = index->entries[entry_index].special_token;
  }
  return 1;
}

static size_t tokenizer_index_max_token_bytes(const char *content) {
  size_t i;
  size_t max_token_bytes = 0;

  if (content == NULL || !ensure_tokenizer_index_cached(content)) {
    return 0;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid &&
        tokenizer_index_cache[i].content == content) {
      tokenizer_index_cache[i].last_used = ++tokenizer_index_cache_tick;
      max_token_bytes = tokenizer_index_cache[i].max_token_bytes;
      break;
    }
  }
  unlock_text_file_cache();
  return max_token_bytes;
}

static AqliEdgeTokenizerIndex *select_tokenizer_index_slot_unlocked(void) {
  AqliEdgeTokenizerIndex *oldest_slot = NULL;
  size_t i;

  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (!tokenizer_index_cache[i].valid) {
      return &tokenizer_index_cache[i];
    }
    if (oldest_slot == NULL ||
        tokenizer_index_cache[i].last_used < oldest_slot->last_used) {
      oldest_slot = &tokenizer_index_cache[i];
    }
  }
  return oldest_slot;
}

static int ensure_tokenizer_index_cached(const char *content) {
  AqliEdgeTokenizerIndex built_index;
  AqliEdgeTokenizerIndex *slot;
  size_t i;

  if (content == NULL) {
    return 0;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid &&
        tokenizer_index_cache[i].content == content) {
      tokenizer_index_cache[i].last_used = ++tokenizer_index_cache_tick;
      tokenizer_index_cache_hits++;
      unlock_text_file_cache();
      return 1;
    }
  }
  tokenizer_index_cache_misses++;
  unlock_text_file_cache();

  if (!build_tokenizer_index(content, &built_index)) {
    return 0;
  }

  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid &&
        tokenizer_index_cache[i].content == content) {
      tokenizer_index_cache[i].last_used = ++tokenizer_index_cache_tick;
      tokenizer_index_cache_hits++;
      unlock_text_file_cache();
      clear_tokenizer_index_slot_unlocked(&built_index);
      return 1;
    }
  }
  slot = select_tokenizer_index_slot_unlocked();
  if (slot == NULL) {
    unlock_text_file_cache();
    clear_tokenizer_index_slot_unlocked(&built_index);
    return 0;
  }
  if (slot->valid) {
    tokenizer_index_cache_evictions++;
    clear_tokenizer_index_slot_unlocked(slot);
  }
  *slot = built_index;
  slot->last_used = ++tokenizer_index_cache_tick;
  tokenizer_index_cache_builds++;
  unlock_text_file_cache();
  return 1;
}

static int lookup_token_id_in_tokenizer_index(const char *content,
                                              const char *token, int *out_id,
                                              int *out_complete) {
  size_t i;
  int found = 0;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (out_complete != NULL) {
    *out_complete = 0;
  }
  if (content == NULL || token == NULL || token[0] == '\0' ||
      !ensure_tokenizer_index_cached(content)) {
    return 0;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid &&
        tokenizer_index_cache[i].content == content) {
      tokenizer_index_cache[i].last_used = ++tokenizer_index_cache_tick;
      if (out_complete != NULL) {
        *out_complete = !tokenizer_index_cache[i].truncated;
      }
      found = lookup_token_id_in_tokenizer_index_slot(
          &tokenizer_index_cache[i], token, out_id);
      if (!found) {
        size_t entry_index = tokenizer_index_cache[i].entry_count;

        while (entry_index > 0) {
          entry_index--;
          if (string_equals(tokenizer_index_cache[i].entries[entry_index].token,
                            token)) {
            if (out_id != NULL) {
              *out_id = tokenizer_index_cache[i].entries[entry_index].token_id;
            }
            found = 1;
            break;
          }
        }
      }
      break;
    }
  }
  unlock_text_file_cache();
  return found;
}

static int lookup_token_text_in_tokenizer_index(const char *content,
                                                int token_id, char *out,
                                                size_t out_len,
                                                int *out_complete,
                                                int *out_special) {
  size_t i;
  int found = 0;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (out_complete != NULL) {
    *out_complete = 0;
  }
  if (out_special != NULL) {
    *out_special = 0;
  }
  if (content == NULL || token_id < 0 ||
      !ensure_tokenizer_index_cached(content)) {
    return 0;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid &&
        tokenizer_index_cache[i].content == content) {
      tokenizer_index_cache[i].last_used = ++tokenizer_index_cache_tick;
      if (out_complete != NULL) {
        *out_complete = !tokenizer_index_cache[i].truncated;
      }
      found = lookup_token_text_in_tokenizer_index_slot(
          &tokenizer_index_cache[i], token_id, out, out_len, out_special);
      if (!found) {
        size_t entry_index = tokenizer_index_cache[i].entry_count;

        while (entry_index > 0) {
          entry_index--;
          if (tokenizer_index_cache[i].entries[entry_index].token_id ==
              token_id) {
            if (out != NULL && out_len > 0) {
              snprintf(out, out_len, "%s",
                       tokenizer_index_cache[i].entries[entry_index].token);
            }
            if (out_special != NULL) {
              *out_special =
                  tokenizer_index_cache[i].entries[entry_index].special_token;
            }
            found = 1;
            break;
          }
        }
      }
      break;
    }
  }
  unlock_text_file_cache();
  return found;
}

static int lookup_token_special_in_tokenizer_index(
    const char *content, int token_id, const char *token, int *out_special,
    int *out_complete) {
  size_t i;
  int found = 0;

  if (out_special != NULL) {
    *out_special = 0;
  }
  if (out_complete != NULL) {
    *out_complete = 0;
  }
  if (content == NULL || token_id < 0 || token == NULL || token[0] == '\0' ||
      !ensure_tokenizer_index_cached(content)) {
    return 0;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TOKENIZER_INDEX_SLOTS; i++) {
    if (tokenizer_index_cache[i].valid &&
        tokenizer_index_cache[i].content == content) {
      tokenizer_index_cache[i].last_used = ++tokenizer_index_cache_tick;
      if (out_complete != NULL) {
        *out_complete = !tokenizer_index_cache[i].truncated;
      }
      found = lookup_token_special_in_tokenizer_index_slot(
          &tokenizer_index_cache[i], token_id, token, out_special);
      if (!found) {
        size_t entry_index = tokenizer_index_cache[i].entry_count;

        while (entry_index > 0) {
          entry_index--;
          if (tokenizer_index_cache[i].entries[entry_index].token_id ==
                  token_id &&
              string_equals(tokenizer_index_cache[i].entries[entry_index].token,
                            token)) {
            if (out_special != NULL) {
              *out_special =
                  tokenizer_index_cache[i].entries[entry_index].special_token;
            }
            found = 1;
            break;
          }
        }
      }
      break;
    }
  }
  unlock_text_file_cache();
  return found;
}

static int lookup_token_id_in_vocab_array_range(const char *vocab_start,
                                                const char *vocab_end,
                                                const char *token,
                                                int *out_id) {
  const char *cursor;
  int index = 0;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (vocab_start == NULL || vocab_end == NULL || vocab_start >= vocab_end ||
      token == NULL || token[0] == '\0') {
    return 0;
  }
  cursor = vocab_start;
  while (cursor < vocab_end && *cursor != '\0') {
    char parsed[192];
    const char *value_start;

    while (cursor < vocab_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= vocab_end) {
      break;
    }
    value_start = cursor;
    if (parse_vocab_array_token_value(value_start, vocab_end, parsed,
                                      sizeof(parsed)) &&
        string_equals(parsed, token)) {
      if (out_id != NULL) {
        *out_id = index;
      }
      return 1;
    }
    cursor = skip_json_array_value(value_start, vocab_end);
    if (cursor < vocab_end && *cursor == ',') {
      cursor++;
    }
    index++;
  }
  return 0;
}

static int lookup_token_text_in_vocab_array_range(const char *vocab_start,
                                                  const char *vocab_end,
                                                  int token_id, char *out,
                                                  size_t out_len) {
  const char *cursor;
  int index = 0;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (vocab_start == NULL || vocab_end == NULL || vocab_start >= vocab_end ||
      token_id < 0) {
    return 0;
  }
  cursor = vocab_start;
  while (cursor < vocab_end && *cursor != '\0') {
    const char *value_start;

    while (cursor < vocab_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= vocab_end) {
      break;
    }
    value_start = cursor;
    if (index == token_id) {
      return parse_vocab_array_token_value(value_start, vocab_end, out,
                                           out_len);
    }
    cursor = skip_json_array_value(value_start, vocab_end);
    if (cursor < vocab_end && *cursor == ',') {
      cursor++;
    }
    index++;
  }
  return 0;
}

static int lookup_token_text_in_vocab_object_range(const char *vocab_start,
                                                   const char *vocab_end,
                                                   int token_id, char *out,
                                                   size_t out_len) {
  const char *cursor;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (vocab_start == NULL || vocab_end == NULL || vocab_start >= vocab_end ||
      token_id < 0) {
    return 0;
  }
  cursor = vocab_start;
  while (cursor < vocab_end && *cursor != '\0') {
    char token[192];
    const char *after_string;
    const char *value_cursor;
    long value;
    char *end = NULL;

    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_string = parse_json_string(cursor, token, sizeof(token));
    if (after_string == NULL || after_string > vocab_end) {
      return 0;
    }
    value_cursor = after_string;
    while (value_cursor < vocab_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= vocab_end || *value_cursor != ':') {
      cursor = after_string;
      continue;
    }
    value_cursor++;
    while (value_cursor < vocab_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value = strtol(value_cursor, &end, 10);
    if (end != value_cursor && (int)value == token_id) {
      if (out != NULL && out_len > 0) {
        snprintf(out, out_len, "%s", token);
      }
      return 1;
    }
    cursor = after_string;
  }
  return 0;
}

static int lookup_token_id_in_vocab_range(const char *vocab_start,
                                          const char *vocab_end,
                                          const char *token, int *out_id) {
  const char *cursor;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (vocab_start == NULL || vocab_end == NULL || vocab_start >= vocab_end ||
      token == NULL || token[0] == '\0') {
    return 0;
  }
  cursor = vocab_start;
  while (cursor < vocab_end && *cursor != '\0') {
    char parsed[192];
    const char *after_string;
    const char *value_cursor;
    long value;
    char *end = NULL;

    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_string = parse_json_string(cursor, parsed, sizeof(parsed));
    if (after_string == NULL || after_string > vocab_end) {
      return 0;
    }
    if (!string_equals(parsed, token)) {
      cursor = after_string;
      continue;
    }
    value_cursor = after_string;
    while (value_cursor < vocab_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= vocab_end || *value_cursor != ':') {
      cursor = after_string;
      continue;
    }
    value_cursor++;
    while (value_cursor < vocab_end &&
           isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value = strtol(value_cursor, &end, 10);
    if (end == value_cursor) {
      cursor = after_string;
      continue;
    }
    if (out_id != NULL) {
      *out_id = (int)value;
    }
    return 1;
  }
  return lookup_token_id_in_vocab_array_range(vocab_start, vocab_end, token,
                                              out_id);
}

static void append_raw_byte(char *out, size_t out_len, unsigned char byte) {
  size_t used;

  if (out == NULL || out_len == 0 || byte == 0) {
    return;
  }
  used = strlen(out);
  if (used + 1 >= out_len) {
    return;
  }
  out[used] = (char)byte;
  out[used + 1] = '\0';
}

static int decode_hex_byte_token(const char *piece, unsigned char *out_byte) {
  int hi;
  int lo;

  if (piece == NULL || strlen(piece) != 6 || piece[0] != '<' ||
      piece[1] != '0' || piece[2] != 'x' || piece[5] != '>') {
    return 0;
  }
  hi = hex_value(piece[3]);
  lo = hex_value(piece[4]);
  if (hi < 0 || lo < 0) {
    return 0;
  }
  if (out_byte != NULL) {
    *out_byte = (unsigned char)((hi << 4) | lo);
  }
  return 1;
}

static void append_detokenized_text_segment(char *out, size_t out_len,
                                            const char *text,
                                            int *pending_word_boundary) {
  if (out == NULL || out_len == 0 || text == NULL || text[0] == '\0') {
    return;
  }
  if (pending_word_boundary != NULL && *pending_word_boundary) {
    if (out[0] != '\0') {
      append_text(out, out_len, " ");
    }
    *pending_word_boundary = 0;
  }
  append_text(out, out_len, text);
}

static void append_detokenized_byte_segment(char *out, size_t out_len,
                                            unsigned char byte,
                                            int *pending_word_boundary) {
  if (byte == 0) {
    return;
  }
  if (pending_word_boundary != NULL && *pending_word_boundary) {
    if (out != NULL && out[0] != '\0') {
      append_text(out, out_len, " ");
    }
    *pending_word_boundary = 0;
  }
  append_raw_byte(out, out_len, byte);
}

static void mark_detokenized_word_boundary(char *out, size_t out_len,
                                           int *pending_word_boundary) {
  if (pending_word_boundary == NULL) {
    return;
  }
  if (*pending_word_boundary && out != NULL && out[0] != '\0') {
    append_text(out, out_len, " ");
  }
  *pending_word_boundary = 1;
}

static void flush_detokenized_pending_bytes(char *out, size_t out_len,
                                            unsigned char *pending_bytes,
                                            size_t *pending_byte_count,
                                            int *pending_word_boundary) {
  size_t i;

  if (pending_bytes == NULL || pending_byte_count == NULL) {
    return;
  }
  for (i = 0; i < *pending_byte_count; i++) {
    append_detokenized_byte_segment(out, out_len, pending_bytes[i],
                                    pending_word_boundary);
  }
  *pending_byte_count = 0;
}

static void append_detokenized_byte_with_state(
    char *out, size_t out_len, unsigned char byte,
    unsigned char *pending_bytes, size_t *pending_byte_count,
    int *pending_word_boundary) {
  if (pending_bytes == NULL || pending_byte_count == NULL) {
    append_detokenized_byte_segment(out, out_len, byte, pending_word_boundary);
    return;
  }
  if (*pending_byte_count == 0) {
    if (byte == 0xE2) {
      pending_bytes[0] = byte;
      *pending_byte_count = 1;
    } else {
      append_detokenized_byte_segment(out, out_len, byte,
                                      pending_word_boundary);
    }
    return;
  }
  if (*pending_byte_count == 1 && byte == 0x96) {
    pending_bytes[1] = byte;
    *pending_byte_count = 2;
    return;
  }
  if (*pending_byte_count == 2 && byte == 0x81) {
    *pending_byte_count = 0;
    mark_detokenized_word_boundary(out, out_len, pending_word_boundary);
    return;
  }
  flush_detokenized_pending_bytes(out, out_len, pending_bytes,
                                  pending_byte_count, pending_word_boundary);
  if (byte == 0xE2) {
    pending_bytes[0] = byte;
    *pending_byte_count = 1;
  } else {
    append_detokenized_byte_segment(out, out_len, byte, pending_word_boundary);
  }
}

static int is_bracketed_detokenized_special_piece(const char *piece) {
  if (piece == NULL || piece[0] == '\0') {
    return 0;
  }
  return string_equals(piece, "[PAD]") || string_equals(piece, "[UNK]") ||
         string_equals(piece, "[CLS]") || string_equals(piece, "[SEP]") ||
         string_equals(piece, "[MASK]") || string_equals(piece, "[BOS]") ||
         string_equals(piece, "[EOS]");
}

static const char *consume_detokenized_prefix_markers(
    char *out, size_t out_len, const char *piece,
    int *pending_word_boundary) {
  const char *sentence_piece_space = "\xE2\x96\x81";
  const char *gpt2_space = "\xC4\xA0";
  const char *gpt2_newline = "\xC4\x8A";
  const char *cursor = piece;
  size_t sentence_piece_space_len = strlen(sentence_piece_space);
  size_t gpt2_space_len = strlen(gpt2_space);
  size_t gpt2_newline_len = strlen(gpt2_newline);

  while (cursor != NULL && cursor[0] != '\0') {
    if (starts_with(cursor, sentence_piece_space)) {
      mark_detokenized_word_boundary(out, out_len, pending_word_boundary);
      cursor += sentence_piece_space_len;
      continue;
    }
    if (starts_with(cursor, gpt2_space)) {
      mark_detokenized_word_boundary(out, out_len, pending_word_boundary);
      cursor += gpt2_space_len;
      continue;
    }
    if (starts_with(cursor, gpt2_newline)) {
      if (pending_word_boundary != NULL) {
        *pending_word_boundary = 0;
      }
      append_text(out, out_len, "\n");
      cursor += gpt2_newline_len;
      continue;
    }
    break;
  }
  return cursor;
}

static void append_detokenized_piece_with_state(
    char *out, size_t out_len, const char *piece,
    unsigned char *pending_bytes, size_t *pending_byte_count,
    int *pending_word_boundary) {
  unsigned char byte_value;
  const char *text;
  size_t piece_len;

  if (out == NULL || out_len == 0 || piece == NULL || piece[0] == '\0') {
    return;
  }
  if (decode_hex_byte_token(piece, &byte_value)) {
    append_detokenized_byte_with_state(out, out_len, byte_value, pending_bytes,
                                       pending_byte_count,
                                       pending_word_boundary);
    return;
  }
  flush_detokenized_pending_bytes(out, out_len, pending_bytes,
                                  pending_byte_count, pending_word_boundary);
  piece_len = strlen(piece);
  if (piece[0] == '<' && piece_len > 1 && piece[piece_len - 1] == '>') {
    if (pending_word_boundary != NULL) {
      *pending_word_boundary = 0;
    }
    return;
  }
  if (is_bracketed_detokenized_special_piece(piece)) {
    if (pending_word_boundary != NULL) {
      *pending_word_boundary = 0;
    }
    return;
  }
  text = consume_detokenized_prefix_markers(out, out_len, piece,
                                            pending_word_boundary);
  if (text != piece) {
    append_detokenized_text_segment(out, out_len, text, pending_word_boundary);
    return;
  }
  append_detokenized_text_segment(out, out_len, piece, pending_word_boundary);
}

static void append_detokenized_piece(char *out, size_t out_len,
                                     const char *piece) {
  unsigned char pending_bytes[3] = {0};
  size_t pending_byte_count = 0;
  int pending_word_boundary = 0;

  append_detokenized_piece_with_state(out, out_len, piece, pending_bytes,
                                      &pending_byte_count,
                                      &pending_word_boundary);
  flush_detokenized_pending_bytes(out, out_len, pending_bytes,
                                  &pending_byte_count,
                                  &pending_word_boundary);
}

static int is_prompt_preview_role_piece(const char *piece, const char *role) {
  const char *sentence_piece_space = "\xE2\x96\x81";

  if (piece == NULL || role == NULL) {
    return 0;
  }
  if (string_equals(piece, role)) {
    return 1;
  }
  return starts_with(piece, sentence_piece_space) &&
         string_equals(piece + strlen(sentence_piece_space), role);
}

static int is_prompt_preview_structural_newline_piece(const char *piece) {
  return string_equals(piece, "\n") || string_equals(piece, "\r") ||
         string_equals(piece, "\t") || string_equals(piece, "<0x0A>") ||
         string_equals(piece, "<0x0D>") || string_equals(piece, "<0x09>");
}

static int is_prompt_preview_special_piece(const char *piece) {
  size_t len;
  unsigned char byte_value;

  if (piece == NULL || piece[0] != '<') {
    return 0;
  }
  if (decode_hex_byte_token(piece, &byte_value)) {
    return 0;
  }
  len = strlen(piece);
  return len > 1 && piece[len - 1] == '>';
}

static int is_generation_stop_piece(const char *piece) {
  if (piece == NULL || piece[0] == '\0') {
    return 0;
  }
  return string_equals(piece, "<turn|>") || string_equals(piece, "<end>") ||
         string_equals(piece, "<eos>") || string_equals(piece, "<end_of_turn>") ||
         string_equals(piece, "<|eot_id|>") ||
         string_equals(piece, "<|im_end|>") ||
         string_equals(piece, "<|endoftext|>") || string_equals(piece, "</s>") ||
         string_equals(piece, "[EOS]") || string_equals(piece, "[SEP]");
}

static const char *generated_text_status(const char *generated_text,
                                         int generated_token_count,
                                         const char *tokenizer_path,
                                         int stop_token_id) {
  if (generated_text != NULL && generated_text[0] != '\0') {
    return "text";
  }
  if (stop_token_id >= 0) {
    return "empty-stop";
  }
  if (generated_token_count > 0 &&
      (tokenizer_path == NULL || tokenizer_path[0] == '\0')) {
    return "tokenizer-unresolved";
  }
  if (generated_token_count > 0) {
    return "empty";
  }
  return "none";
}

static int generated_token_id_is_stop(int token_id, const int32_t *stop_token_ids,
                                      size_t stop_token_count) {
  size_t i;

  if (token_id < 0) {
    return 0;
  }
  for (i = 0; i < stop_token_count; i++) {
    if (stop_token_ids[i] == token_id) {
      return 1;
    }
  }
  return stop_token_count == 0 && (token_id == 1 || token_id == 106);
}

static void describe_tokenizer_ids_from_content_options_ext(
    const char *content, const char *token_ids, char *out_description,
    size_t out_description_len, char *out_text, size_t out_text_len,
    int prompt_content_only, int generation_content_only,
    const int32_t *stop_token_ids, size_t stop_token_count,
    int *out_stop_token_id, char *out_stop_token_text,
    size_t out_stop_token_text_len) {
  int ids[AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS];
  char tokens[AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS][128];
  int id_count;
  const char *cursor;
  const char *vocab_start = NULL;
  const char *vocab_end = NULL;
  int found = 0;
  int i;
  int pending_turn = 0;
  int after_end_turn = 0;
  int seen_prompt_content = 0;
  int vocab_is_array = 0;
  int has_added_tokens = 0;
  int cached_token_text[AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS];
  int indexed_token_special[AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS];
  int indexed_token_special_known[AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS];
  unsigned char detokenized_pending_bytes[3] = {0};
  size_t detokenized_pending_byte_count = 0;
  int detokenized_pending_word_boundary = 0;

  if (out_description != NULL && out_description_len > 0) {
    out_description[0] = '\0';
  }
  if (out_text != NULL && out_text_len > 0) {
    out_text[0] = '\0';
  }
  if (out_stop_token_id != NULL) {
    *out_stop_token_id = -1;
  }
  if (out_stop_token_text != NULL && out_stop_token_text_len > 0) {
    out_stop_token_text[0] = '\0';
  }
  for (i = 0; i < AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS; i++) {
    ids[i] = -1;
    cached_token_text[i] = 0;
    indexed_token_special[i] = 0;
    indexed_token_special_known[i] = 0;
  }
  id_count = parse_token_ids_csv(token_ids, ids,
                                 AQLI_EDGE_TOKENIZER_DESCRIBE_MAX_IDS);
  if (content == NULL || id_count <= 0) {
    return;
  }
  if (!find_json_object_for_key(content, "vocab", &vocab_start, &vocab_end)) {
    vocab_is_array =
        find_json_array_for_key(content, "vocab", &vocab_start, &vocab_end);
  }
  has_added_tokens =
      find_json_array_for_key(content, "added_tokens", NULL, NULL) ||
      find_json_object_for_key(content, "added_tokens_decoder", NULL, NULL);
  if ((vocab_start == NULL || vocab_end == NULL) && !has_added_tokens) {
    return;
  }
  memset(tokens, 0, sizeof(tokens));
  for (i = 0; i < id_count; i++) {
    int cached_found = 0;
    int cached_special = 0;
    int cached_special_known = 0;

    if (read_token_text_lookup_cache(content, ids[i], &cached_found, tokens[i],
                                     sizeof(tokens[i]), &cached_special_known,
                                     &cached_special)) {
      cached_token_text[i] = 1;
      if (cached_found && cached_special_known) {
        indexed_token_special[i] = cached_special;
        indexed_token_special_known[i] = 1;
      }
      if (cached_found) {
        found++;
      }
    }
  }
  for (i = 0; i < id_count; i++) {
    int index_complete = 0;
    int index_special = 0;

    if (cached_token_text[i]) {
      continue;
    }
    if (lookup_token_text_in_tokenizer_index(
            content, ids[i], tokens[i], sizeof(tokens[i]), &index_complete,
            &index_special)) {
      cached_token_text[i] = 1;
      indexed_token_special[i] = index_special;
      indexed_token_special_known[i] = 1;
      found++;
      write_token_text_lookup_cache(content, ids[i], 1, tokens[i], 1,
                                    index_special);
    } else if (index_complete) {
      cached_token_text[i] = 1;
      write_token_text_lookup_cache(content, ids[i], 0, NULL, 0, 0);
    }
  }

  if (vocab_start != NULL && vocab_end != NULL && vocab_is_array) {
    for (i = 0; i < id_count; i++) {
      if (!cached_token_text[i] &&
          lookup_token_text_in_vocab_array_range(vocab_start, vocab_end, ids[i],
                                                 tokens[i],
                                                 sizeof(tokens[i]))) {
        found++;
      }
    }
  } else if (vocab_start != NULL && vocab_end != NULL) {
    cursor = vocab_start;
    while (cursor < vocab_end && *cursor != '\0' && found < id_count) {
      char token[128];
      const char *after_string;
      const char *value_cursor;
      long value;
      char *end = NULL;

      if (*cursor != '"') {
        cursor++;
        continue;
      }
      after_string = parse_json_string(cursor, token, sizeof(token));
      if (after_string == NULL || after_string > vocab_end) {
        break;
      }
      value_cursor = after_string;
      while (value_cursor < vocab_end &&
             isspace((unsigned char)*value_cursor)) {
        value_cursor++;
      }
      if (value_cursor >= vocab_end || *value_cursor != ':') {
        cursor = after_string;
        continue;
      }
      value_cursor++;
      while (value_cursor < vocab_end &&
             isspace((unsigned char)*value_cursor)) {
        value_cursor++;
      }
      value = strtol(value_cursor, &end, 10);
      if (end != value_cursor) {
        for (i = 0; i < id_count; i++) {
          if (!cached_token_text[i] && ids[i] == (int)value &&
              tokens[i][0] == '\0') {
            snprintf(tokens[i], sizeof(tokens[i]), "%s", token);
            found++;
          }
        }
      }
      cursor = after_string;
    }
  }
  if (has_added_tokens) {
    for (i = 0; i < id_count; i++) {
      char added_token[128];

      if (!cached_token_text[i] &&
          lookup_token_text_in_added_tokens_content(
              content, ids[i], added_token, sizeof(added_token))) {
        snprintf(tokens[i], sizeof(tokens[i]), "%s", added_token);
        found++;
      }
    }
  }
  for (i = 0; i < id_count; i++) {
    if (!cached_token_text[i]) {
      write_token_text_lookup_cache(content, ids[i], tokens[i][0] != '\0',
                                    tokens[i], 0, 0);
    }
  }

  for (i = 0; i < id_count; i++) {
    char part[192];
    char escaped_token[144];
    int declared_special = 0;
    int indexed_special = 0;
    int index_complete = 0;
    int stop_by_id =
        generation_content_only &&
        generated_token_id_is_stop(ids[i], stop_token_ids, stop_token_count);

    if (tokens[i][0] == '\0') {
      if (stop_by_id) {
        flush_detokenized_pending_bytes(
            out_text, out_text_len, detokenized_pending_bytes,
            &detokenized_pending_byte_count,
            &detokenized_pending_word_boundary);
        if (out_stop_token_id != NULL) {
          *out_stop_token_id = ids[i];
        }
        break;
      }
      continue;
    }
    if (prompt_content_only) {
      if (string_equals(tokens[i], "<bos>")) {
        continue;
      }
      if (string_equals(tokens[i], "[INST]") ||
          string_equals(tokens[i], "[/INST]")) {
        continue;
      }
      if (string_equals(tokens[i], "<|end_header_id|>")) {
        continue;
      }
      if (string_equals(tokens[i], "<turn|>") ||
          string_equals(tokens[i], "<end_of_turn>") ||
          string_equals(tokens[i], "<|im_end|>") ||
          string_equals(tokens[i], "<|eot_id|>")) {
        after_end_turn = 1;
        pending_turn = 0;
        continue;
      }
      if (string_equals(tokens[i], "<|turn>") ||
          string_equals(tokens[i], "<start_of_turn>") ||
          string_equals(tokens[i], "<|im_start|>") ||
          string_equals(tokens[i], "<|start_header_id|>")) {
        pending_turn = 1;
        continue;
      }
      if (!seen_prompt_content && is_prompt_preview_special_piece(tokens[i])) {
        continue;
      }
      if (pending_turn && !seen_prompt_content &&
          is_prompt_preview_role_piece(tokens[i], "user")) {
        pending_turn = 0;
        continue;
      }
      if (pending_turn && after_end_turn &&
          (is_prompt_preview_role_piece(tokens[i], "model") ||
           is_prompt_preview_role_piece(tokens[i], "assistant"))) {
        pending_turn = 0;
        continue;
      }
      if ((!seen_prompt_content || after_end_turn) &&
          is_prompt_preview_structural_newline_piece(tokens[i])) {
        continue;
      }
      pending_turn = 0;
      after_end_turn = 0;
      seen_prompt_content = 1;
    }
    if (generation_content_only) {
      if (indexed_token_special_known[i]) {
        declared_special = indexed_token_special[i];
      } else if (lookup_token_special_in_tokenizer_index(
              content, ids[i], tokens[i], &indexed_special, &index_complete)) {
        declared_special = indexed_special;
      } else if (!index_complete) {
        declared_special =
            lookup_token_special_in_added_tokens_content(content, ids[i],
                                                         tokens[i]);
      }
    }
    json_escape(tokens[i], escaped_token, sizeof(escaped_token));
    snprintf(part, sizeof(part), "%s%d=%s",
             out_description == NULL || out_description[0] == '\0' ? "" : ",",
             ids[i], escaped_token);
    append_text(out_description, out_description_len, part);
    if (generation_content_only &&
        (stop_by_id || is_generation_stop_piece(tokens[i]))) {
      flush_detokenized_pending_bytes(out_text, out_text_len,
                                      detokenized_pending_bytes,
                                      &detokenized_pending_byte_count,
                                      &detokenized_pending_word_boundary);
      if (out_stop_token_id != NULL) {
        *out_stop_token_id = ids[i];
      }
      if (out_stop_token_text != NULL && out_stop_token_text_len > 0) {
        snprintf(out_stop_token_text, out_stop_token_text_len, "%s", tokens[i]);
      }
      break;
    }
    if (declared_special) {
      flush_detokenized_pending_bytes(out_text, out_text_len,
                                      detokenized_pending_bytes,
                                      &detokenized_pending_byte_count,
                                      &detokenized_pending_word_boundary);
      detokenized_pending_word_boundary = 0;
      continue;
    }
    append_detokenized_piece_with_state(
        out_text, out_text_len, tokens[i], detokenized_pending_bytes,
        &detokenized_pending_byte_count, &detokenized_pending_word_boundary);
  }
  flush_detokenized_pending_bytes(out_text, out_text_len,
                                  detokenized_pending_bytes,
                                  &detokenized_pending_byte_count,
                                  &detokenized_pending_word_boundary);
}

static void describe_tokenizer_ids_from_content_options(
    const char *content, const char *token_ids, char *out_description,
    size_t out_description_len, char *out_text, size_t out_text_len,
    int prompt_content_only) {
  describe_tokenizer_ids_from_content_options_ext(
      content, token_ids, out_description, out_description_len, out_text,
      out_text_len, prompt_content_only, 0, NULL, 0, NULL, NULL, 0);
}

static void describe_tokenizer_ids_from_content(
    const char *content, const char *token_ids, char *out_description,
    size_t out_description_len, char *out_text, size_t out_text_len) {
  describe_tokenizer_ids_from_content_options(content, token_ids,
                                              out_description,
                                              out_description_len, out_text,
                                              out_text_len, 0);
}

static void describe_tokenizer_ids_and_text(
    const char *tokenizer_path, const char *token_ids, char *out_description,
    size_t out_description_len, char *out_text, size_t out_text_len) {
  AqliEdgeTextFileRead content_read;
  const char *content;

  if (out_description != NULL && out_description_len > 0) {
    out_description[0] = '\0';
  }
  if (out_text != NULL && out_text_len > 0) {
    out_text[0] = '\0';
  }
  if (tokenizer_path == NULL || tokenizer_path[0] == '\0') {
    return;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &content_read)) {
    return;
  }
  content = content_read.content;
  describe_tokenizer_ids_from_content_options(content, token_ids,
                                              out_description,
                                              out_description_len, out_text,
                                              out_text_len, 0);
  release_text_file_read(&content_read);
}

static void describe_generated_tokenizer_ids_and_text(
    const char *tokenizer_path, const char *token_ids, char *out_description,
    size_t out_description_len, char *out_text, size_t out_text_len,
    const int32_t *stop_token_ids, size_t stop_token_count,
    int *out_stop_token_id, char *out_stop_token_text,
    size_t out_stop_token_text_len) {
  AqliEdgeTextFileRead content_read;
  const char *content;

  if (out_description != NULL && out_description_len > 0) {
    out_description[0] = '\0';
  }
  if (out_text != NULL && out_text_len > 0) {
    out_text[0] = '\0';
  }
  if (out_stop_token_id != NULL) {
    *out_stop_token_id = -1;
  }
  if (out_stop_token_text != NULL && out_stop_token_text_len > 0) {
    out_stop_token_text[0] = '\0';
  }
  if (tokenizer_path == NULL || tokenizer_path[0] == '\0') {
    return;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &content_read)) {
    return;
  }
  content = content_read.content;
  describe_tokenizer_ids_from_content_options_ext(
      content, token_ids, out_description, out_description_len, out_text,
      out_text_len, 0, 1, stop_token_ids, stop_token_count, out_stop_token_id,
      out_stop_token_text, out_stop_token_text_len);
  release_text_file_read(&content_read);
}

static void describe_prompt_tokenizer_ids_and_text(
    const char *tokenizer_path, const char *token_ids, char *out_text,
    size_t out_text_len) {
  AqliEdgeTextFileRead content_read;
  const char *content;

  if (out_text != NULL && out_text_len > 0) {
    out_text[0] = '\0';
  }
  if (tokenizer_path == NULL || tokenizer_path[0] == '\0') {
    return;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &content_read)) {
    return;
  }
  content = content_read.content;
  describe_tokenizer_ids_from_content_options(content, token_ids, NULL, 0,
                                              out_text, out_text_len, 1);
  release_text_file_read(&content_read);
}

static void describe_tokenizer_top_ids(const char *tokenizer_path,
                                       const char *top_token_ids, char *out,
                                       size_t out_len) {
  describe_tokenizer_ids_and_text(tokenizer_path, top_token_ids, out, out_len,
                                  NULL, 0);
}

static char *read_limited_text_file(const char *path, long max_bytes,
                                    size_t *out_len) {
  FILE *file;
  long file_size;
  char *content;
  size_t read_count;

  if (out_len != NULL) {
    *out_len = 0;
  }
  if (path == NULL || path[0] == '\0') {
    return NULL;
  }
  file = fopen(path, "rb");
  if (file == NULL) {
    return NULL;
  }
  if (fseek(file, 0, SEEK_END) != 0) {
    fclose(file);
    return NULL;
  }
  file_size = ftell(file);
  if (file_size <= 0 || file_size > max_bytes || fseek(file, 0, SEEK_SET) != 0) {
    fclose(file);
    return NULL;
  }
  content = (char *)malloc((size_t)file_size + 1);
  if (content == NULL) {
    fclose(file);
    return NULL;
  }
  read_count = fread(content, 1, (size_t)file_size, file);
  fclose(file);
  content[read_count] = '\0';
  if (out_len != NULL) {
    *out_len = read_count;
  }
  return content;
}

static void reset_text_file_read(AqliEdgeTextFileRead *read) {
  if (read == NULL) {
    return;
  }
  read->content = NULL;
  read->content_len = 0;
  read->owned_content = NULL;
  read->cache_slot = NULL;
}

static void release_text_file_read(AqliEdgeTextFileRead *read) {
  if (read == NULL) {
    return;
  }
#if !defined(_WIN32)
  if (read->cache_slot != NULL) {
    lock_text_file_cache();
    if (read->cache_slot->ref_count > 0) {
      read->cache_slot->ref_count--;
    }
    if (read->cache_slot->ref_count == 0 && read->cache_slot->stale) {
      clear_text_file_cache_slot(read->cache_slot);
    }
    unlock_text_file_cache();
  }
#endif
  if (read->owned_content != NULL) {
    clear_token_id_lookup_cache_for_content(read->owned_content);
    free(read->owned_content);
  }
  reset_text_file_read(read);
}

static void clear_text_file_cache_path(const char *path) {
  size_t i;

  if (path == NULL || path[0] == '\0') {
    return;
  }
  lock_text_file_cache();
  for (i = 0; i < AQLI_EDGE_TEXT_FILE_CACHE_SLOTS; i++) {
    if (text_file_cache[i].valid &&
        strcmp(text_file_cache[i].path, path) == 0) {
      clear_text_file_cache_slot(&text_file_cache[i]);
    }
  }
  unlock_text_file_cache();
}

static AqliEdgeTextFileCache *select_text_file_cache_slot(const char *path) {
  AqliEdgeTextFileCache *oldest_slot = NULL;
  size_t i;

  for (i = 0; i < AQLI_EDGE_TEXT_FILE_CACHE_SLOTS; i++) {
    if (text_file_cache[i].valid && text_file_cache[i].ref_count == 0 &&
        strcmp(text_file_cache[i].path, path) == 0) {
      return &text_file_cache[i];
    }
  }
  for (i = 0; i < AQLI_EDGE_TEXT_FILE_CACHE_SLOTS; i++) {
    if (!text_file_cache[i].valid && text_file_cache[i].ref_count == 0) {
      return &text_file_cache[i];
    }
    if (text_file_cache[i].ref_count == 0 &&
        (oldest_slot == NULL ||
         text_file_cache[i].last_used < oldest_slot->last_used)) {
      oldest_slot = &text_file_cache[i];
    }
  }
  return oldest_slot;
}

static int read_cached_text_file(const char *path, long max_bytes,
                                 AqliEdgeTextFileRead *out_read) {
  char *content;
  size_t content_len = 0;

  reset_text_file_read(out_read);
  if (path == NULL || path[0] == '\0' || out_read == NULL) {
    return 0;
  }
#if defined(_WIN32)
  content = read_limited_text_file(path, max_bytes, &content_len);
  if (content == NULL) {
    return 0;
  }
  text_file_cache_misses++;
  text_file_cache_owned_reads++;
  out_read->content = content;
  out_read->content_len = content_len;
  out_read->owned_content = content;
  return 1;
#else
  {
    struct stat stat_buffer;
    AqliEdgeTextFileCache *slot;
    size_t i;

    if (stat(path, &stat_buffer) != 0 || !S_ISREG(stat_buffer.st_mode) ||
        stat_buffer.st_size <= 0 || stat_buffer.st_size > max_bytes) {
      clear_text_file_cache_path(path);
      return 0;
    }
    lock_text_file_cache();
    for (i = 0; i < AQLI_EDGE_TEXT_FILE_CACHE_SLOTS; i++) {
      if (text_file_cache[i].valid && !text_file_cache[i].stale &&
          text_file_cache[i].content != NULL &&
          strcmp(text_file_cache[i].path, path) == 0) {
        if (text_file_cache[i].bytes ==
                (unsigned long long)stat_buffer.st_size &&
            text_file_cache[i].modified_at ==
                (long long)stat_buffer.st_mtime) {
          text_file_cache[i].last_used = ++text_file_cache_tick;
          text_file_cache[i].ref_count++;
          text_file_cache_hits++;
          out_read->content = text_file_cache[i].content;
          out_read->content_len = text_file_cache[i].content_len;
          out_read->cache_slot = &text_file_cache[i];
          unlock_text_file_cache();
          return 1;
        }
        text_file_cache_invalidations++;
        clear_text_file_cache_slot(&text_file_cache[i]);
        break;
      }
    }
    unlock_text_file_cache();
    content = read_limited_text_file(path, max_bytes, &content_len);
    if (content == NULL) {
      return 0;
    }
    lock_text_file_cache();
    text_file_cache_misses++;
    for (i = 0; i < AQLI_EDGE_TEXT_FILE_CACHE_SLOTS; i++) {
      if (text_file_cache[i].valid && !text_file_cache[i].stale &&
          text_file_cache[i].content != NULL &&
          strcmp(text_file_cache[i].path, path) == 0 &&
          text_file_cache[i].bytes == (unsigned long long)stat_buffer.st_size &&
          text_file_cache[i].modified_at == (long long)stat_buffer.st_mtime) {
        text_file_cache[i].last_used = ++text_file_cache_tick;
        text_file_cache[i].ref_count++;
        text_file_cache_hits++;
        out_read->content = text_file_cache[i].content;
        out_read->content_len = text_file_cache[i].content_len;
        out_read->cache_slot = &text_file_cache[i];
        unlock_text_file_cache();
        free(content);
        return 1;
      }
    }
    slot = select_text_file_cache_slot(path);
    if (slot == NULL) {
      text_file_cache_owned_reads++;
      unlock_text_file_cache();
      out_read->content = content;
      out_read->content_len = content_len;
      out_read->owned_content = content;
      return 1;
    }
    if (slot->valid && slot->content != NULL && slot->ref_count == 0) {
      text_file_cache_evictions++;
    }
    clear_text_file_cache_slot(slot);
    slot->valid = 1;
    slot->stale = 0;
    snprintf(slot->path, sizeof(slot->path), "%s", path);
    slot->bytes = (unsigned long long)stat_buffer.st_size;
    slot->modified_at = (long long)stat_buffer.st_mtime;
    slot->content = content;
    slot->content_len = content_len;
    slot->last_used = ++text_file_cache_tick;
    slot->ref_count = 1;
    out_read->content = slot->content;
    out_read->content_len = slot->content_len;
    out_read->cache_slot = slot;
    unlock_text_file_cache();
    return 1;
  }
#endif
}

static int read_cached_tokenizer_text_file(const char *path, long max_bytes,
                                           AqliEdgeTextFileRead *out_read) {
  return read_cached_text_file(path, max_bytes, out_read);
}

static int lookup_token_id_in_tokenizer_content(const char *content,
                                                const char *token,
                                                int *out_id) {
  const char *vocab_start = NULL;
  const char *vocab_end = NULL;
  int cached_found = 0;
  int index_complete = 0;
  int resolved_id = -1;
  int found = 0;

  if (out_id != NULL) {
    *out_id = -1;
  }
  if (content == NULL || token == NULL || token[0] == '\0') {
    return 0;
  }
  if (read_token_id_lookup_cache(content, token, &cached_found, out_id)) {
    return cached_found;
  }
  if (lookup_token_id_in_tokenizer_index(content, token, &resolved_id,
                                         &index_complete)) {
    found = 1;
  } else if (!index_complete) {
    if (lookup_token_id_in_added_tokens_content(content, token, &resolved_id)) {
      found = 1;
    } else if (find_json_object_for_key(content, "vocab", &vocab_start,
                                        &vocab_end) ||
               find_json_array_for_key(content, "vocab", &vocab_start,
                                       &vocab_end)) {
      found = lookup_token_id_in_vocab_range(vocab_start, vocab_end, token,
                                             &resolved_id);
    }
  }
  if (out_id != NULL) {
    *out_id = found ? resolved_id : -1;
  }
  write_token_id_lookup_cache(content, token, found, resolved_id);
  return found;
}

static void append_unique_generation_stop_id(int token_id, int32_t *out_ids,
                                             size_t out_ids_len,
                                             size_t *inout_count,
                                             char *out_csv,
                                             size_t out_csv_len) {
  size_t i;

  if (token_id < 0 || out_ids == NULL || inout_count == NULL ||
      *inout_count >= out_ids_len) {
    return;
  }
  for (i = 0; i < *inout_count; i++) {
    if (out_ids[i] == token_id) {
      return;
    }
  }
  out_ids[*inout_count] = token_id;
  (*inout_count)++;
  if (out_csv != NULL && out_csv_len > 0) {
    char part[48];
    snprintf(part, sizeof(part), "%s%d", out_csv[0] == '\0' ? "" : ",",
             token_id);
    append_text(out_csv, out_csv_len, part);
  }
}

static const char *find_json_key_value(const char *content, const char *key) {
  const char *cursor;

  if (content == NULL || key == NULL || key[0] == '\0') {
    return NULL;
  }
  cursor = content;
  while (*cursor != '\0') {
    char parsed[96];
    const char *after_string;
    const char *value_cursor;

    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_string = parse_json_string(cursor, parsed, sizeof(parsed));
    if (after_string == NULL) {
      return NULL;
    }
    value_cursor = after_string;
    while (isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (*value_cursor != ':') {
      cursor = after_string;
      continue;
    }
    value_cursor++;
    while (isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (string_equals(parsed, key)) {
      return value_cursor;
    }
    cursor = after_string;
  }
  return NULL;
}

static int append_json_int_values_for_key(const char *content, const char *key,
                                          int32_t *out_ids,
                                          size_t out_ids_len,
                                          size_t *inout_count,
                                          char *out_csv,
                                          size_t out_csv_len) {
  const char *cursor = find_json_key_value(content, key);
  int added = 0;

  if (cursor == NULL) {
    return 0;
  }
  if (*cursor == '[') {
    cursor++;
    while (*cursor != '\0' && *cursor != ']') {
      char *end = NULL;
      long value;

      while (*cursor != '\0' &&
             (isspace((unsigned char)*cursor) || *cursor == ',')) {
        cursor++;
      }
      if (*cursor == ']') {
        break;
      }
      value = strtol(cursor, &end, 10);
      if (end == cursor) {
        break;
      }
      append_unique_generation_stop_id((int)value, out_ids, out_ids_len,
                                       inout_count, out_csv, out_csv_len);
      added++;
      cursor = end;
    }
    return added;
  }
  {
    char *end = NULL;
    long value = strtol(cursor, &end, 10);
    if (end == cursor) {
      return 0;
    }
    append_unique_generation_stop_id((int)value, out_ids, out_ids_len,
                                     inout_count, out_csv, out_csv_len);
    return 1;
  }
}

static void sibling_path(const char *path, const char *filename, char *out,
                         size_t out_len) {
  char dir[1024];

  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (path == NULL || path[0] == '\0' || filename == NULL ||
      filename[0] == '\0') {
    return;
  }
  dirname_copy(path, dir, sizeof(dir));
  snprintf(out, out_len, "%s/%s", dir, filename);
}

static int append_generation_config_stop_token_ids(
    const char *sidecar_base_path, int32_t *out_ids, size_t out_ids_len,
    size_t *inout_count, char *out_csv, size_t out_csv_len,
    char *out_config_path, size_t out_config_path_len) {
  static const char *keys[] = {"eos_token_id", "eos_token_ids",
                              "stop_token_ids", "end_token_ids"};
  char generation_config_path[2048];
  AqliEdgeTextFileRead content_read;
  const char *content;
  size_t before;
  size_t i;

  if (out_config_path != NULL && out_config_path_len > 0) {
    out_config_path[0] = '\0';
  }
  if (sidecar_base_path == NULL || sidecar_base_path[0] == '\0') {
    return 0;
  }
  sibling_path(sidecar_base_path, "generation_config.json",
               generation_config_path, sizeof(generation_config_path));
  if (!file_is_readable(generation_config_path)) {
    return 0;
  }
  if (!read_cached_text_file(generation_config_path, 4L * 1024L * 1024L,
                             &content_read)) {
    return 0;
  }
  content = content_read.content;
  before = inout_count == NULL ? 0 : *inout_count;
  for (i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
    append_json_int_values_for_key(content, keys[i], out_ids, out_ids_len,
                                   inout_count, out_csv, out_csv_len);
  }
  release_text_file_read(&content_read);
  if (inout_count != NULL && *inout_count > before) {
    if (out_config_path != NULL && out_config_path_len > 0) {
      snprintf(out_config_path, out_config_path_len, "%s",
               generation_config_path);
    }
    return 1;
  }
  return 0;
}

static int parse_special_token_value_range(const char *start, const char *end,
                                           char *out, size_t out_len) {
  const char *cursor;

  if (out != NULL && out_len > 0) {
    out[0] = '\0';
  }
  if (start == NULL || end == NULL || start >= end) {
    return 0;
  }
  cursor = start;
  while (cursor < end && isspace((unsigned char)*cursor)) {
    cursor++;
  }
  if (cursor >= end) {
    return 0;
  }
  if (*cursor == '"') {
    return parse_json_string(cursor, out, out_len) != NULL;
  }
  if (*cursor != '{') {
    return 0;
  }
  cursor++;
  while (cursor < end && *cursor != '\0') {
    char key[96];
    const char *after_key;
    const char *value_cursor;
    const char *value_end;

    while (cursor < end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= end || *cursor == '}') {
      break;
    }
    if (*cursor != '"') {
      cursor++;
      continue;
    }
    after_key = parse_json_string(cursor, key, sizeof(key));
    if (after_key == NULL || after_key > end) {
      break;
    }
    value_cursor = after_key;
    while (value_cursor < end && isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    if (value_cursor >= end || *value_cursor != ':') {
      cursor = after_key;
      continue;
    }
    value_cursor++;
    while (value_cursor < end && isspace((unsigned char)*value_cursor)) {
      value_cursor++;
    }
    value_end = skip_json_object_value(value_cursor, end);
    if (string_equals(key, "content") && value_cursor < end &&
        *value_cursor == '"') {
      return parse_json_string(value_cursor, out, out_len) != NULL;
    }
    cursor = value_end;
    if (cursor < end && *cursor == ',') {
      cursor++;
    }
  }
  return 0;
}

static int append_special_token_stop_id(
    const char *tokenizer_content, const char *token, int32_t *out_ids,
    size_t out_ids_len, size_t *inout_count, char *out_csv,
    size_t out_csv_len) {
  int token_id = -1;
  size_t before;

  if (tokenizer_content == NULL || token == NULL || token[0] == '\0' ||
      inout_count == NULL) {
    return 0;
  }
  before = *inout_count;
  if (!lookup_token_id_in_tokenizer_content(tokenizer_content, token,
                                            &token_id) ||
      token_id < 0) {
    return 0;
  }
  append_unique_generation_stop_id(token_id, out_ids, out_ids_len, inout_count,
                                   out_csv, out_csv_len);
  return *inout_count > before;
}

static int append_special_token_value_stop_id(
    const char *tokenizer_content, const char *value_start,
    const char *value_end, int32_t *out_ids, size_t out_ids_len,
    size_t *inout_count, char *out_csv, size_t out_csv_len) {
  char token[192];

  if (!parse_special_token_value_range(value_start, value_end, token,
                                       sizeof(token))) {
    return 0;
  }
  return append_special_token_stop_id(tokenizer_content, token, out_ids,
                                      out_ids_len, inout_count, out_csv,
                                      out_csv_len);
}

static int append_special_token_key_stop_id(
    const char *tokenizer_content, const char *sidecar_content,
    const char *key, int32_t *out_ids, size_t out_ids_len,
    size_t *inout_count, char *out_csv, size_t out_csv_len) {
  const char *value_start;
  const char *value_end;
  const char *content_end;

  value_start = find_json_key_value(sidecar_content, key);
  if (value_start == NULL) {
    return 0;
  }
  content_end = sidecar_content + strlen(sidecar_content);
  value_end = skip_json_object_value(value_start, content_end);
  return append_special_token_value_stop_id(
      tokenizer_content, value_start, value_end, out_ids, out_ids_len,
      inout_count, out_csv, out_csv_len);
}

static int append_special_token_array_stop_ids(
    const char *tokenizer_content, const char *sidecar_content,
    const char *key, int32_t *out_ids, size_t out_ids_len,
    size_t *inout_count, char *out_csv, size_t out_csv_len) {
  const char *array_start = NULL;
  const char *array_end = NULL;
  const char *cursor;
  int added = 0;

  if (!find_json_array_for_key(sidecar_content, key, &array_start,
                               &array_end)) {
    return 0;
  }
  cursor = array_start;
  while (cursor < array_end && *cursor != '\0') {
    const char *value_start;
    const char *value_end;

    while (cursor < array_end &&
           (isspace((unsigned char)*cursor) || *cursor == ',')) {
      cursor++;
    }
    if (cursor >= array_end) {
      break;
    }
    value_start = cursor;
    value_end = skip_json_array_value(value_start, array_end);
    added += append_special_token_value_stop_id(
        tokenizer_content, value_start, value_end, out_ids, out_ids_len,
        inout_count, out_csv, out_csv_len);
    cursor = value_end;
    if (cursor < array_end && *cursor == ',') {
      cursor++;
    }
  }
  return added;
}

static int append_tokenizer_special_sidecar_file_stop_token_ids(
    const char *sidecar_base_path, const char *filename,
    const char *tokenizer_content, int32_t *out_ids, size_t out_ids_len,
    size_t *inout_count, char *out_csv, size_t out_csv_len) {
  static const char *scalar_keys[] = {"eos_token", "sep_token", "end_token",
                                     "eot_token"};
  static const char *array_keys[] = {"additional_special_tokens"};
  char sidecar_path[2048];
  AqliEdgeTextFileRead sidecar_read;
  const char *sidecar_content;
  int added = 0;
  size_t i;

  if (sidecar_base_path == NULL || sidecar_base_path[0] == '\0' ||
      filename == NULL || filename[0] == '\0' || tokenizer_content == NULL) {
    return 0;
  }
  sibling_path(sidecar_base_path, filename, sidecar_path, sizeof(sidecar_path));
  if (!file_is_readable(sidecar_path)) {
    return 0;
  }
  if (!read_cached_text_file(sidecar_path, 4L * 1024L * 1024L,
                             &sidecar_read)) {
    return 0;
  }
  sidecar_content = sidecar_read.content;
  for (i = 0; i < sizeof(scalar_keys) / sizeof(scalar_keys[0]); i++) {
    added += append_special_token_key_stop_id(
        tokenizer_content, sidecar_content, scalar_keys[i], out_ids,
        out_ids_len, inout_count, out_csv, out_csv_len);
  }
  for (i = 0; i < sizeof(array_keys) / sizeof(array_keys[0]); i++) {
    added += append_special_token_array_stop_ids(
        tokenizer_content, sidecar_content, array_keys[i], out_ids,
        out_ids_len, inout_count, out_csv, out_csv_len);
  }
  release_text_file_read(&sidecar_read);
  return added;
}

static int append_tokenizer_special_sidecar_stop_token_ids(
    const char *sidecar_base_path, const char *tokenizer_content,
    int32_t *out_ids, size_t out_ids_len, size_t *inout_count, char *out_csv,
    size_t out_csv_len) {
  return append_tokenizer_special_sidecar_file_stop_token_ids(
             sidecar_base_path, "tokenizer_config.json", tokenizer_content,
             out_ids, out_ids_len, inout_count, out_csv, out_csv_len) +
         append_tokenizer_special_sidecar_file_stop_token_ids(
             sidecar_base_path, "special_tokens_map.json", tokenizer_content,
             out_ids, out_ids_len, inout_count, out_csv, out_csv_len);
}

static void append_generation_stop_source(char *out_source,
                                          size_t out_source_len,
                                          const char *source) {
  if (out_source == NULL || out_source_len == 0 || source == NULL ||
      source[0] == '\0') {
    return;
  }
  if (out_source[0] != '\0') {
    append_text(out_source, out_source_len, "+");
  }
  append_text(out_source, out_source_len, source);
}

static size_t resolve_generation_stop_token_ids_ext(
    const char *tokenizer_path, const char *sidecar_base_path, int32_t *out_ids,
    size_t out_ids_len, char *out_csv, size_t out_csv_len, char *out_source,
    size_t out_source_len, char *out_generation_config_path,
    size_t out_generation_config_path_len) {
  static const char *stop_tokens[] = {
      "<turn|>",       "<end>",       "<eos>",       "<end_of_turn>",
      "<|eot_id|>",    "<|im_end|>",   "<|endoftext|>", "</s>",
  };
  AqliEdgeTextFileRead content_read;
  const char *content;
  size_t count = 0;
  size_t i;
  int generation_config_added = 0;
  int tokenizer_vocab_added = 0;
  int tokenizer_special_added = 0;

  if (out_csv != NULL && out_csv_len > 0) {
    out_csv[0] = '\0';
  }
  if (out_source != NULL && out_source_len > 0) {
    out_source[0] = '\0';
  }
  if (out_generation_config_path != NULL &&
      out_generation_config_path_len > 0) {
    out_generation_config_path[0] = '\0';
  }
  if (out_ids == NULL || out_ids_len == 0) {
    return 0;
  }
  generation_config_added = append_generation_config_stop_token_ids(
      sidecar_base_path != NULL && sidecar_base_path[0] != '\0'
          ? sidecar_base_path
          : tokenizer_path,
      out_ids, out_ids_len, &count, out_csv, out_csv_len,
      out_generation_config_path, out_generation_config_path_len);
  if (!generation_config_added && tokenizer_path != NULL &&
      tokenizer_path[0] != '\0' &&
      (sidecar_base_path == NULL || sidecar_base_path[0] == '\0' ||
       !string_equals(sidecar_base_path, tokenizer_path))) {
    generation_config_added = append_generation_config_stop_token_ids(
        tokenizer_path, out_ids, out_ids_len, &count, out_csv, out_csv_len,
        out_generation_config_path, out_generation_config_path_len);
  }
  if (tokenizer_path == NULL || tokenizer_path[0] == '\0') {
    if (out_source != NULL && out_source_len > 0 && generation_config_added) {
      snprintf(out_source, out_source_len, "generation-config");
    }
    return count;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &content_read)) {
    if (out_source != NULL && out_source_len > 0 && generation_config_added) {
      snprintf(out_source, out_source_len, "generation-config");
    }
    return count;
  }
  content = content_read.content;
  for (i = 0; i < sizeof(stop_tokens) / sizeof(stop_tokens[0]); i++) {
    int token_id = -1;
    size_t before = count;

    if (!lookup_token_id_in_tokenizer_content(content, stop_tokens[i],
                                              &token_id) ||
        token_id < 0) {
      continue;
    }
    append_unique_generation_stop_id(token_id, out_ids, out_ids_len, &count,
                                     out_csv, out_csv_len);
    if (count > before) {
      tokenizer_vocab_added = 1;
    }
  }
  if (sidecar_base_path != NULL && sidecar_base_path[0] != '\0') {
    size_t before = count;

    append_tokenizer_special_sidecar_stop_token_ids(
        sidecar_base_path, content, out_ids, out_ids_len, &count, out_csv,
        out_csv_len);
    tokenizer_special_added = count > before;
  }
  if (tokenizer_path != NULL && tokenizer_path[0] != '\0' &&
      (sidecar_base_path == NULL || sidecar_base_path[0] == '\0' ||
       !string_equals(sidecar_base_path, tokenizer_path))) {
    size_t before = count;

    append_tokenizer_special_sidecar_stop_token_ids(
        tokenizer_path, content, out_ids, out_ids_len, &count, out_csv,
        out_csv_len);
    tokenizer_special_added = tokenizer_special_added || count > before;
  }
  release_text_file_read(&content_read);
  if (out_source != NULL && out_source_len > 0) {
    append_generation_stop_source(out_source, out_source_len,
                                  generation_config_added
                                      ? "generation-config"
                                      : "");
    append_generation_stop_source(out_source, out_source_len,
                                  tokenizer_vocab_added ? "tokenizer-vocab"
                                                        : "");
    append_generation_stop_source(out_source, out_source_len,
                                  tokenizer_special_added
                                      ? "tokenizer-specials"
                                      : "");
  }
  return count;
}

static size_t resolve_generation_stop_token_ids(const char *tokenizer_path,
                                                int32_t *out_ids,
                                                size_t out_ids_len,
                                                char *out_csv,
                                                size_t out_csv_len) {
  return resolve_generation_stop_token_ids_ext(tokenizer_path, tokenizer_path,
                                               out_ids, out_ids_len,
                                               out_csv, out_csv_len, NULL, 0,
                                               NULL, 0);
}

static void populate_model_generation_stop_info(
    const char *model_path, AqliEdgeModelInspection *inspection) {
  int32_t ids[8] = {0};

  if (inspection == NULL) {
    return;
  }
  inspection->generation_config_path[0] = '\0';
  inspection->generation_stop_token_ids[0] = '\0';
  inspection->generation_stop_source[0] = '\0';
  if (model_path == NULL || model_path[0] == '\0' ||
      starts_with(model_path, "memory://")) {
    return;
  }
  resolve_generation_stop_token_ids_ext(
      inspection->tokenizer_path, model_path, ids, sizeof(ids) / sizeof(ids[0]),
      inspection->generation_stop_token_ids,
      sizeof(inspection->generation_stop_token_ids),
      inspection->generation_stop_source,
      sizeof(inspection->generation_stop_source),
      inspection->generation_config_path,
      sizeof(inspection->generation_config_path));
}

static size_t copy_generation_stop_info_from_inspection(
    const AqliEdgeModelInspection *inspection, int32_t *out_ids,
    size_t out_ids_len, char *out_csv, size_t out_csv_len, char *out_source,
    size_t out_source_len, char *out_generation_config_path,
    size_t out_generation_config_path_len) {
  int parsed_ids[16] = {0};
  size_t max_ids;
  int count;
  int i;

  if (out_csv != NULL && out_csv_len > 0) {
    out_csv[0] = '\0';
  }
  if (out_source != NULL && out_source_len > 0) {
    out_source[0] = '\0';
  }
  if (out_generation_config_path != NULL &&
      out_generation_config_path_len > 0) {
    out_generation_config_path[0] = '\0';
  }
  if (inspection == NULL || out_ids == NULL || out_ids_len == 0 ||
      inspection->generation_stop_token_ids[0] == '\0') {
    return 0;
  }

  max_ids = out_ids_len < sizeof(parsed_ids) / sizeof(parsed_ids[0])
                ? out_ids_len
                : sizeof(parsed_ids) / sizeof(parsed_ids[0]);
  count = parse_token_ids_csv(inspection->generation_stop_token_ids,
                              parsed_ids, max_ids);
  if (count <= 0) {
    return 0;
  }
  for (i = 0; i < count; i++) {
    out_ids[i] = (int32_t)parsed_ids[i];
  }
  if (out_csv != NULL && out_csv_len > 0) {
    snprintf(out_csv, out_csv_len, "%s",
             inspection->generation_stop_token_ids);
  }
  if (out_source != NULL && out_source_len > 0) {
    snprintf(out_source, out_source_len, "%s",
             inspection->generation_stop_source);
  }
  if (out_generation_config_path != NULL &&
      out_generation_config_path_len > 0) {
    snprintf(out_generation_config_path, out_generation_config_path_len, "%s",
             inspection->generation_config_path);
  }
  return (size_t)count;
}

static void lowercase_ascii_copy(const char *input, char *out, size_t out_len) {
  size_t i;
  size_t len;

  if (out == NULL || out_len == 0) {
    return;
  }
  out[0] = '\0';
  if (input == NULL) {
    return;
  }
  len = strlen(input);
  if (len >= out_len) {
    len = out_len - 1;
  }
  for (i = 0; i < len; i++) {
    out[i] = (char)tolower((unsigned char)input[i]);
  }
  out[len] = '\0';
}

static void capitalize_ascii_copy(const char *input, char *out,
                                  size_t out_len) {
  lowercase_ascii_copy(input, out, out_len);
  if (out != NULL && out[0] != '\0') {
    out[0] = (char)toupper((unsigned char)out[0]);
  }
}

static int try_prompt_token_candidate(const char *tokenizer_content,
                                      const char *vocab_start,
                                      const char *vocab_end,
                                      const char *candidate, int *out_id,
                                      char *out_token, size_t out_token_len) {
  int token_id = -1;

  if (tokenizer_content != NULL) {
    if (!lookup_token_id_in_tokenizer_content(tokenizer_content, candidate,
                                              &token_id)) {
      return 0;
    }
  } else if (!lookup_token_id_in_vocab_range(vocab_start, vocab_end, candidate,
                                             &token_id)) {
    return 0;
  }
  if (out_id != NULL) {
    *out_id = token_id;
  }
  if (out_token != NULL && out_token_len > 0) {
    snprintf(out_token, out_token_len, "%s", candidate);
  }
  return 1;
}

static int try_prompt_token_candidate_bounded(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *candidate, int *out_id,
    char *out_token, size_t out_token_len, size_t max_token_bytes) {
  if (max_token_bytes > 0 && candidate != NULL &&
      strlen(candidate) > max_token_bytes) {
    return 0;
  }
  return try_prompt_token_candidate(tokenizer_content, vocab_start, vocab_end,
                                    candidate, out_id, out_token,
                                    out_token_len);
}

static int try_prompt_token_candidate_bounded_unique(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *candidate, int *out_id,
    char *out_token, size_t out_token_len, size_t max_token_bytes,
    char tried[][AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES],
    size_t *tried_count, size_t tried_capacity) {
  size_t candidate_len;
  size_t i;

  if (candidate == NULL || candidate[0] == '\0') {
    return 0;
  }
  candidate_len = strlen(candidate);
  if (max_token_bytes > 0 && candidate_len > max_token_bytes) {
    return 0;
  }
  if (tried != NULL && tried_count != NULL) {
    for (i = 0; i < *tried_count; i++) {
      if (string_equals(tried[i], candidate)) {
        return 0;
      }
    }
    if (*tried_count < tried_capacity &&
        candidate_len < AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES) {
      snprintf(tried[*tried_count], AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES,
               "%s", candidate);
      (*tried_count)++;
    }
  }
  return try_prompt_token_candidate(tokenizer_content, vocab_start, vocab_end,
                                    candidate, out_id, out_token,
                                    out_token_len);
}

static int build_prompt_token_candidate(char *out, size_t out_len,
                                        const char *prefix,
                                        const char *token) {
  int written;

  if (out == NULL || out_len == 0 || token == NULL) {
    return 0;
  }
  written = snprintf(out, out_len, "%s%s", prefix == NULL ? "" : prefix,
                     token);
  return written >= 0 && (size_t)written < out_len;
}

static int resolve_prompt_exact_token(const char *tokenizer_content,
                                      const char *vocab_start,
                                      const char *vocab_end,
                                      const char *token, int *out_id,
                                      char *out_token, size_t out_token_len) {
  return try_prompt_token_candidate(tokenizer_content, vocab_start, vocab_end,
                                    token, out_id, out_token, out_token_len);
}

static int resolve_prompt_first_exact_token(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *const *tokens, size_t token_count,
    int *out_id, char *out_token, size_t out_token_len) {
  size_t i;

  if (tokens == NULL) {
    return 0;
  }
  for (i = 0; i < token_count; i++) {
    if (resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end,
                                   tokens[i], out_id, out_token,
                                   out_token_len)) {
      return 1;
    }
  }
  return 0;
}

static int resolve_prompt_role_token(const char *tokenizer_content,
                                     const char *vocab_start,
                                     const char *vocab_end, const char *role,
                                     int *out_id, char *out_token,
                                     size_t out_token_len) {
  char candidate[AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES];

  if (resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end, role,
                                 out_id, out_token, out_token_len)) {
    return 1;
  }
  return build_prompt_token_candidate(candidate, sizeof(candidate),
                                      "\xE2\x96\x81", role) &&
         resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end,
                                    candidate, out_id, out_token,
                                    out_token_len);
}

static int resolve_prompt_first_role_token(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *const *roles, size_t role_count,
    int *out_id, char *out_token, size_t out_token_len) {
  size_t i;

  if (roles == NULL) {
    return 0;
  }
  for (i = 0; i < role_count; i++) {
    if (resolve_prompt_role_token(tokenizer_content, vocab_start, vocab_end,
                                  roles[i], out_id, out_token,
                                  out_token_len)) {
      return 1;
    }
  }
  return 0;
}

static int append_prompt_preview_token(
    int token_id, const char *token_text, char *out_token_ids,
    size_t out_token_ids_len, char *out_token_texts,
    size_t out_token_texts_len, int32_t *out_ids, size_t out_ids_len,
    int *count, int max_count, int *out_seed_token_id) {
  char part[224];
  char escaped_token[176];

  if (count == NULL || token_id < 0 || *count >= max_count) {
    return 0;
  }
  snprintf(part, sizeof(part), "%s%d",
           *count == 0 || out_token_ids == NULL || out_token_ids[0] == '\0'
               ? ""
               : ",",
           token_id);
  append_text(out_token_ids, out_token_ids_len, part);

  json_escape(token_text == NULL ? "" : token_text, escaped_token,
              sizeof(escaped_token));
  snprintf(part, sizeof(part), "%s%d=%s",
           *count == 0 || out_token_texts == NULL || out_token_texts[0] == '\0'
               ? ""
               : ",",
           token_id, escaped_token);
  append_text(out_token_texts, out_token_texts_len, part);

  if (out_seed_token_id != NULL) {
    *out_seed_token_id = token_id;
  }
  if (out_ids != NULL && (size_t)*count < out_ids_len) {
    out_ids[*count] = token_id;
  }
  (*count)++;
  return 1;
}

static int resolve_prompt_word_token(const char *tokenizer_content,
                                     const char *vocab_start,
                                     const char *vocab_end,
                                     const char *word, int *out_id,
                                     char *out_token, size_t out_token_len,
                                     size_t max_token_bytes) {
  const char *sentencepiece_prefix = "\xE2\x96\x81";
  char lower[AQLI_EDGE_PROMPT_WORD_BYTES];
  char capitalized[AQLI_EDGE_PROMPT_WORD_BYTES];
  char candidate[AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES];
  char tried[AQLI_EDGE_PROMPT_WORD_CANDIDATES]
            [AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES];
  size_t word_len;
  size_t tried_count = 0;
  int word_fits_scratch;

  if (word == NULL || word[0] == '\0') {
    return 0;
  }
  word_len = strlen(word);
  word_fits_scratch = word_len < sizeof(lower);
  memset(tried, 0, sizeof(tried));
  if (word_fits_scratch) {
    lowercase_ascii_copy(word, lower, sizeof(lower));
    capitalize_ascii_copy(word, capitalized, sizeof(capitalized));
  }

  if (build_prompt_token_candidate(candidate, sizeof(candidate),
                                   sentencepiece_prefix, word) &&
      try_prompt_token_candidate_bounded_unique(
          tokenizer_content, vocab_start, vocab_end, candidate, out_id,
          out_token, out_token_len, max_token_bytes, tried, &tried_count,
          sizeof(tried) / sizeof(tried[0]))) {
    return 1;
  }
  if (try_prompt_token_candidate_bounded_unique(
          tokenizer_content, vocab_start, vocab_end, word, out_id, out_token,
          out_token_len, max_token_bytes, tried, &tried_count,
          sizeof(tried) / sizeof(tried[0]))) {
    return 1;
  }
  if (word_fits_scratch) {
    if (build_prompt_token_candidate(candidate, sizeof(candidate),
                                     sentencepiece_prefix, lower) &&
        try_prompt_token_candidate_bounded_unique(
            tokenizer_content, vocab_start, vocab_end, candidate, out_id,
            out_token, out_token_len, max_token_bytes, tried, &tried_count,
            sizeof(tried) / sizeof(tried[0]))) {
      return 1;
    }
    if (try_prompt_token_candidate_bounded_unique(
            tokenizer_content, vocab_start, vocab_end, lower, out_id,
            out_token, out_token_len, max_token_bytes, tried, &tried_count,
            sizeof(tried) / sizeof(tried[0]))) {
      return 1;
    }
    if (build_prompt_token_candidate(candidate, sizeof(candidate),
                                     sentencepiece_prefix, capitalized) &&
        try_prompt_token_candidate_bounded_unique(
            tokenizer_content, vocab_start, vocab_end, candidate, out_id,
            out_token, out_token_len, max_token_bytes, tried, &tried_count,
            sizeof(tried) / sizeof(tried[0]))) {
      return 1;
    }
    return try_prompt_token_candidate_bounded_unique(
        tokenizer_content, vocab_start, vocab_end, capitalized, out_id,
        out_token, out_token_len, max_token_bytes, tried, &tried_count,
        sizeof(tried) / sizeof(tried[0]));
  }
  return 0;
}

static int is_prompt_word_char(unsigned char ch) {
  return isalnum(ch) || ch == '_' || ch == '-' || ch >= 128;
}

static int is_prompt_punctuation_char(unsigned char ch) {
  return ch < 128 && !isalnum(ch) && !isspace(ch);
}

static int is_prompt_structural_whitespace_char(unsigned char ch) {
  return ch == '\n' || ch == '\r' || ch == '\t';
}

static int resolve_prompt_punctuation_token(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *punctuation, int *out_id,
    char *out_token, size_t out_token_len) {
  char candidate[8];

  if (punctuation == NULL || punctuation[0] == '\0') {
    return 0;
  }
  if (resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end,
                                 punctuation, out_id, out_token,
                                 out_token_len)) {
    return 1;
  }
  snprintf(candidate, sizeof(candidate), "\xE2\x96\x81%s", punctuation);
  return resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end,
                                    candidate, out_id, out_token,
                                    out_token_len);
}

static int resolve_prompt_structural_whitespace_token(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, unsigned char whitespace, int *out_id,
    char *out_token, size_t out_token_len) {
  char token[2];
  char byte_token[16];

  token[0] = (char)whitespace;
  token[1] = '\0';
  if (resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end,
                                 token, out_id, out_token, out_token_len)) {
    return 1;
  }
  snprintf(byte_token, sizeof(byte_token), "<0x%02X>", whitespace);
  return resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end,
                                    byte_token, out_id, out_token,
                                    out_token_len);
}

static int append_prompt_byte_token_preview(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, unsigned char byte, char *out_token_ids,
    size_t out_token_ids_len, char *out_token_texts,
    size_t out_token_texts_len, int32_t *out_ids, size_t out_ids_len,
    int *count, int max_count, int reserve_slots, int *out_seed_token_id) {
  char token_text[16];
  int token_id = -1;

  if (count == NULL || *count + reserve_slots >= max_count) {
    return 0;
  }
  snprintf(token_text, sizeof(token_text), "<0x%02X>", byte);
  if (!resolve_prompt_exact_token(tokenizer_content, vocab_start, vocab_end,
                                  token_text, &token_id, NULL, 0)) {
    return 0;
  }
  return append_prompt_preview_token(token_id, token_text, out_token_ids,
                                     out_token_ids_len, out_token_texts,
                                     out_token_texts_len, out_ids, out_ids_len,
                                     count, max_count, out_seed_token_id);
}

static int append_prompt_byte_fallback_tokens_preview(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *word, int include_sentencepiece_prefix,
    char *out_token_ids,
    size_t out_token_ids_len, char *out_token_texts,
    size_t out_token_texts_len, int32_t *out_ids, size_t out_ids_len,
    int *count, int max_count, int reserve_slots, int *out_seed_token_id,
    int *out_truncated) {
  const unsigned char sentencepiece_prefix[] = {0xE2, 0x96, 0x81};
  const unsigned char *cursor;
  int appended = 0;

  if (word == NULL || word[0] == '\0' || count == NULL) {
    return 0;
  }
  if (include_sentencepiece_prefix) {
    size_t i;

    for (i = 0; i < sizeof(sentencepiece_prefix); i++) {
      if (!append_prompt_byte_token_preview(
              tokenizer_content, vocab_start, vocab_end,
              sentencepiece_prefix[i], out_token_ids, out_token_ids_len,
              out_token_texts, out_token_texts_len, out_ids, out_ids_len, count,
              max_count, reserve_slots,
              out_seed_token_id)) {
        if (out_truncated != NULL) {
          *out_truncated = 1;
        }
        return appended;
      }
      appended++;
    }
  }
  cursor = (const unsigned char *)word;
  while (*cursor != '\0' && *count + reserve_slots < max_count) {
    if (!append_prompt_byte_token_preview(
            tokenizer_content, vocab_start, vocab_end, *cursor, out_token_ids,
            out_token_ids_len, out_token_texts, out_token_texts_len, out_ids,
            out_ids_len, count, max_count, reserve_slots, out_seed_token_id)) {
      if (out_truncated != NULL) {
        *out_truncated = 1;
      }
      break;
    }
    appended++;
    cursor++;
  }
  if (*cursor != '\0' && out_truncated != NULL) {
    *out_truncated = 1;
  }
  return appended;
}

static int try_prompt_token_slice_candidate(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *prefix, const char *slice,
    size_t slice_len, int *out_id, char *out_token, size_t out_token_len) {
  char candidate[AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES];
  size_t prefix_len = prefix == NULL ? 0 : strlen(prefix);

  if (slice == NULL || slice_len == 0 ||
      prefix_len + slice_len >= sizeof(candidate)) {
    return 0;
  }
  if (prefix_len > 0) {
    memcpy(candidate, prefix, prefix_len);
  }
  memcpy(candidate + prefix_len, slice, slice_len);
  candidate[prefix_len + slice_len] = '\0';
  return try_prompt_token_candidate(tokenizer_content, vocab_start, vocab_end,
                                    candidate, out_id, out_token,
                                    out_token_len);
}

static int resolve_prompt_subword_token(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *word, size_t offset,
    int include_sentencepiece_prefix, int *out_id, char *out_token,
    size_t out_token_len, size_t max_token_bytes, size_t *out_consumed) {
  const char *sentencepiece_prefix = "\xE2\x96\x81";
  size_t sentencepiece_prefix_len = strlen(sentencepiece_prefix);
  size_t word_len;
  size_t remaining;
  size_t prefixed_max;
  size_t unprefixed_max;
  size_t longest_candidate_len;
  size_t len;

  if (out_consumed != NULL) {
    *out_consumed = 0;
  }
  if (word == NULL) {
    return 0;
  }
  word_len = strlen(word);
  if (offset >= word_len) {
    return 0;
  }
  remaining = word_len - offset;
  prefixed_max = include_sentencepiece_prefix ? remaining : 0;
  unprefixed_max = remaining;
  if (max_token_bytes > 0) {
    prefixed_max = include_sentencepiece_prefix &&
                           max_token_bytes > sentencepiece_prefix_len
                       ? max_token_bytes - sentencepiece_prefix_len
                       : 0;
    if (prefixed_max > remaining) {
      prefixed_max = remaining;
    }
    if (unprefixed_max > max_token_bytes) {
      unprefixed_max = max_token_bytes;
    }
  }
  longest_candidate_len =
      prefixed_max > unprefixed_max ? prefixed_max : unprefixed_max;
  for (len = longest_candidate_len; len > 0; len--) {
    if (include_sentencepiece_prefix &&
        len <= prefixed_max &&
        try_prompt_token_slice_candidate(
            tokenizer_content, vocab_start, vocab_end, sentencepiece_prefix,
            word + offset, len, out_id, out_token, out_token_len)) {
      if (out_consumed != NULL) {
        *out_consumed = len;
      }
      return 1;
    }
    if (len <= unprefixed_max &&
        try_prompt_token_slice_candidate(tokenizer_content, vocab_start,
                                         vocab_end, "", word + offset, len,
                                         out_id, out_token, out_token_len)) {
      if (out_consumed != NULL) {
        *out_consumed = len;
      }
      return 1;
    }
  }
  return 0;
}

static int append_prompt_subword_tokens_preview(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *word, char *out_token_ids,
    size_t out_token_ids_len, char *out_token_texts,
    size_t out_token_texts_len, int32_t *out_ids, size_t out_ids_len,
    int *count, int max_count, int reserve_slots, int *out_seed_token_id,
    int *out_truncated, size_t max_token_bytes) {
  size_t word_len;
  size_t offset = 0;
  int include_sentencepiece_prefix = 1;
  int appended = 0;
  int used_byte_fallback = 0;

  if (word == NULL || word[0] == '\0' || count == NULL) {
    return 0;
  }
  word_len = strlen(word);
  while (offset < word_len && *count + reserve_slots < max_count) {
    char token_text[160];
    int token_id = -1;
    size_t consumed = 0;

    if (!resolve_prompt_subword_token(
            tokenizer_content, vocab_start, vocab_end, word, offset,
            include_sentencepiece_prefix, &token_id, token_text,
            sizeof(token_text), max_token_bytes, &consumed)) {
      used_byte_fallback = 1;
      appended += append_prompt_byte_fallback_tokens_preview(
          tokenizer_content, vocab_start, vocab_end, word + offset,
          include_sentencepiece_prefix, out_token_ids, out_token_ids_len,
          out_token_texts, out_token_texts_len, out_ids, out_ids_len, count,
          max_count, reserve_slots, out_seed_token_id, out_truncated);
      break;
    }
    if (append_prompt_preview_token(
            token_id, token_text, out_token_ids, out_token_ids_len,
            out_token_texts, out_token_texts_len, out_ids, out_ids_len, count,
            max_count, out_seed_token_id)) {
      appended++;
    }
    if (consumed == 0) {
      break;
    }
    offset += consumed;
    include_sentencepiece_prefix = 0;
  }
  if (!used_byte_fallback && offset < word_len && out_truncated != NULL) {
    *out_truncated = 1;
  }
  return appended;
}

static int remaining_prompt_has_word(const char *cursor) {
  while (cursor != NULL && *cursor != '\0') {
    unsigned char ch = (unsigned char)*cursor;

    if (is_prompt_word_char(ch) || is_prompt_punctuation_char(ch) ||
        is_prompt_structural_whitespace_char(ch)) {
      return 1;
    }
    cursor++;
  }
  return 0;
}

static void scan_prompt_word(const char **inout_cursor, char *out_word,
                             size_t out_word_len, int *out_overflow) {
  const char *cursor;
  size_t len = 0;
  int overflow = 0;

  if (out_overflow != NULL) {
    *out_overflow = 0;
  }
  if (out_word != NULL && out_word_len > 0) {
    out_word[0] = '\0';
  }
  if (inout_cursor == NULL || *inout_cursor == NULL || out_word == NULL ||
      out_word_len == 0) {
    return;
  }
  cursor = *inout_cursor;
  while (*cursor != '\0') {
    unsigned char ch = (unsigned char)*cursor;

    if (isspace(ch) || !is_prompt_word_char(ch)) {
      break;
    }
    if (len + 1 < out_word_len) {
      out_word[len++] = (char)ch;
    } else {
      overflow = 1;
    }
    cursor++;
  }
  out_word[len] = '\0';
  *inout_cursor = cursor;
  if (out_overflow != NULL) {
    *out_overflow = overflow;
  }
}

static int append_prompt_word_tokens_preview(
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, const char *prompt, char *out_token_ids,
    size_t out_token_ids_len, char *out_token_texts,
    size_t out_token_texts_len, int32_t *out_ids, size_t out_ids_len,
    int *count, int max_count, int reserve_slots, int *out_seed_token_id,
    int *out_truncated, size_t max_token_bytes) {
  const char *cursor;
  int appended = 0;

  if (prompt == NULL || count == NULL) {
    return 0;
  }
  cursor = prompt;
  while (*cursor != '\0') {
    const char *word_start;
    char word[AQLI_EDGE_PROMPT_WORD_BYTES];
    char token_text[AQLI_EDGE_PROMPT_TOKEN_CANDIDATE_BYTES];
    int token_id = -1;
    int word_overflow = 0;

    if (*count + reserve_slots >= max_count) {
      if (remaining_prompt_has_word(cursor) && out_truncated != NULL) {
        *out_truncated = 1;
      }
      break;
    }

    while (*cursor != '\0' && isspace((unsigned char)*cursor) &&
           !is_prompt_structural_whitespace_char((unsigned char)*cursor)) {
      cursor++;
    }
    if (*cursor != '\0' &&
        is_prompt_structural_whitespace_char((unsigned char)*cursor)) {
      unsigned char whitespace = (unsigned char)*cursor;

      cursor++;
      if (resolve_prompt_structural_whitespace_token(
              tokenizer_content, vocab_start, vocab_end, whitespace, &token_id,
              token_text, sizeof(token_text))) {
        if (append_prompt_preview_token(
                token_id, token_text, out_token_ids, out_token_ids_len,
                out_token_texts, out_token_texts_len, out_ids, out_ids_len,
                count, max_count, out_seed_token_id)) {
          appended++;
        } else if (out_truncated != NULL) {
          *out_truncated = 1;
        }
      } else {
        char whitespace_text[2];

        whitespace_text[0] = (char)whitespace;
        whitespace_text[1] = '\0';
        appended += append_prompt_byte_fallback_tokens_preview(
            tokenizer_content, vocab_start, vocab_end, whitespace_text, 0,
            out_token_ids, out_token_ids_len, out_token_texts,
            out_token_texts_len, out_ids, out_ids_len, count, max_count,
            reserve_slots, out_seed_token_id, out_truncated);
      }
      continue;
    }
    if (*cursor != '\0' && is_prompt_punctuation_char((unsigned char)*cursor)) {
      char punctuation[2];

      punctuation[0] = *cursor;
      punctuation[1] = '\0';
      cursor++;
      if (resolve_prompt_punctuation_token(
              tokenizer_content, vocab_start, vocab_end, punctuation, &token_id,
              token_text, sizeof(token_text))) {
        if (append_prompt_preview_token(
                token_id, token_text, out_token_ids, out_token_ids_len,
                out_token_texts, out_token_texts_len, out_ids, out_ids_len,
                count, max_count, out_seed_token_id)) {
          appended++;
        } else if (out_truncated != NULL) {
          *out_truncated = 1;
        }
      } else {
        appended += append_prompt_byte_fallback_tokens_preview(
            tokenizer_content, vocab_start, vocab_end, punctuation, 0,
            out_token_ids, out_token_ids_len, out_token_texts,
            out_token_texts_len, out_ids, out_ids_len, count, max_count,
            reserve_slots, out_seed_token_id, out_truncated);
      }
      continue;
    }
    word_start = cursor;
    scan_prompt_word(&cursor, word, sizeof(word), &word_overflow);
    if (word_overflow && out_truncated != NULL) {
      *out_truncated = 1;
    }
    if (word[0] == '\0') {
      if (cursor == word_start) {
        cursor++;
      }
      continue;
    }
    if (!resolve_prompt_word_token(tokenizer_content, vocab_start, vocab_end,
                                   word, &token_id, token_text,
                                   sizeof(token_text), max_token_bytes)) {
      appended += append_prompt_subword_tokens_preview(
          tokenizer_content, vocab_start, vocab_end, word, out_token_ids,
          out_token_ids_len, out_token_texts, out_token_texts_len, out_ids,
          out_ids_len, count, max_count, reserve_slots, out_seed_token_id,
          out_truncated, max_token_bytes);
      continue;
    }
    if (append_prompt_preview_token(
            token_id, token_text, out_token_ids, out_token_ids_len,
            out_token_texts, out_token_texts_len, out_ids, out_ids_len, count,
            max_count, out_seed_token_id)) {
      appended++;
    } else if (out_truncated != NULL) {
      *out_truncated = 1;
    }
  }
  return appended;
}

static int tokenizer_chat_template_prompt_options(
    const char *tokenizer_path, char *out_prompt_format,
    size_t out_prompt_format_len, int *out_use_template_newlines,
    int *out_requires_bos_token) {
  char tokenizer_config_path[2048];
  AqliEdgeTextFileRead content_read;
  const char *content;
  char chat_template[4096];
  const char *value_start;
  int has_gemma_turn_markers;
  int has_chatml_turn_markers;
  int has_llama3_header_markers;
  int has_mistral_inst_markers;

  if (out_prompt_format != NULL && out_prompt_format_len > 0) {
    out_prompt_format[0] = '\0';
  }
  if (out_use_template_newlines != NULL) {
    *out_use_template_newlines = 0;
  }
  if (out_requires_bos_token != NULL) {
    *out_requires_bos_token = 1;
  }
  if (tokenizer_path == NULL || tokenizer_path[0] == '\0') {
    return 0;
  }

  sibling_path(tokenizer_path, "tokenizer_config.json",
               tokenizer_config_path, sizeof(tokenizer_config_path));
  if (!file_is_readable(tokenizer_config_path)) {
    return 0;
  }
  if (!read_cached_text_file(tokenizer_config_path, 4L * 1024L * 1024L,
                             &content_read)) {
    return 0;
  }
  content = content_read.content;
  value_start = find_json_key_value(content, "chat_template");
  if (value_start == NULL || *value_start != '"' ||
      parse_json_string(value_start, chat_template, sizeof(chat_template)) ==
          NULL) {
    release_text_file_read(&content_read);
    return 0;
  }

  has_gemma_turn_markers =
      (contains_value(chat_template, "<start_of_turn>") &&
       contains_value(chat_template, "<end_of_turn>")) ||
      (contains_value(chat_template, "<|turn>") &&
       contains_value(chat_template, "<turn|>"));
  has_chatml_turn_markers = contains_value(chat_template, "<|im_start|>") &&
                            contains_value(chat_template, "<|im_end|>");
  has_llama3_header_markers =
      contains_value(chat_template, "<|start_header_id|>") &&
      contains_value(chat_template, "<|end_header_id|>") &&
      contains_value(chat_template, "<|eot_id|>");
  has_mistral_inst_markers =
      contains_value(chat_template, "[INST]") &&
      contains_value(chat_template, "[/INST]");
  if (out_use_template_newlines != NULL &&
      (has_gemma_turn_markers || has_chatml_turn_markers ||
       has_llama3_header_markers) &&
      strchr(chat_template, '\n') != NULL) {
    *out_use_template_newlines = 1;
  }
  if (out_requires_bos_token != NULL) {
    *out_requires_bos_token = contains_value(chat_template, "bos_token");
  }
  if (out_prompt_format != NULL && out_prompt_format_len > 0) {
    snprintf(out_prompt_format, out_prompt_format_len, "%s",
             has_llama3_header_markers
                 ? "llama3-chat-template"
                 : (has_mistral_inst_markers
                        ? "mistral-inst-template"
                        : (has_gemma_turn_markers
                               ? "gemma-chat-template"
                               : (has_chatml_turn_markers
                                      ? "chatml-chat-template"
                                      : "chat-template"))));
  }
  release_text_file_read(&content_read);
  return 1;
}

static int resolve_prompt_special_token_from_sidecar_file(
    const char *tokenizer_path, const char *filename, const char *key,
    const char *tokenizer_content, const char *vocab_start,
    const char *vocab_end, int *out_id, char *out_token,
    size_t out_token_len) {
  char sidecar_path[2048];
  AqliEdgeTextFileRead sidecar_read;
  const char *sidecar_content;
  const char *value_start;
  const char *value_end;
  const char *content_end;
  char token[192];
  int resolved;

  if (tokenizer_path == NULL || tokenizer_path[0] == '\0' ||
      filename == NULL || filename[0] == '\0' || key == NULL ||
      key[0] == '\0') {
    return 0;
  }
  sibling_path(tokenizer_path, filename, sidecar_path, sizeof(sidecar_path));
  if (!file_is_readable(sidecar_path)) {
    return 0;
  }
  if (!read_cached_text_file(sidecar_path, 4L * 1024L * 1024L,
                             &sidecar_read)) {
    return 0;
  }
  sidecar_content = sidecar_read.content;
  value_start = find_json_key_value(sidecar_content, key);
  if (value_start == NULL) {
    release_text_file_read(&sidecar_read);
    return 0;
  }
  content_end = sidecar_content + strlen(sidecar_content);
  value_end = skip_json_object_value(value_start, content_end);
  if (!parse_special_token_value_range(value_start, value_end, token,
                                       sizeof(token))) {
    release_text_file_read(&sidecar_read);
    return 0;
  }
  resolved = resolve_prompt_exact_token(tokenizer_content, vocab_start,
                                        vocab_end, token, out_id, out_token,
                                        out_token_len);
  release_text_file_read(&sidecar_read);
  return resolved;
}

static int resolve_prompt_sidecar_special_token(
    const char *tokenizer_path, const char *key, const char *tokenizer_content,
    const char *vocab_start, const char *vocab_end, int *out_id,
    char *out_token, size_t out_token_len) {
  return resolve_prompt_special_token_from_sidecar_file(
             tokenizer_path, "tokenizer_config.json", key, tokenizer_content,
             vocab_start, vocab_end, out_id, out_token, out_token_len) ||
         resolve_prompt_special_token_from_sidecar_file(
             tokenizer_path, "special_tokens_map.json", key,
             tokenizer_content, vocab_start, vocab_end, out_id, out_token,
             out_token_len);
}

static int resolve_prompt_bos_token(const char *tokenizer_path,
                                    const char *tokenizer_content,
                                    const char *vocab_start,
                                    const char *vocab_end, int *out_id,
                                    char *out_token, size_t out_token_len) {
  static const char *const fallback_tokens[] = {"<bos>", "<s>",
                                                "<|begin_of_text|>"};

  if (resolve_prompt_sidecar_special_token(
          tokenizer_path, "bos_token", tokenizer_content, vocab_start,
          vocab_end, out_id, out_token, out_token_len)) {
    return 1;
  }
  return resolve_prompt_first_exact_token(
      tokenizer_content, vocab_start, vocab_end, fallback_tokens,
      sizeof(fallback_tokens) / sizeof(fallback_tokens[0]), out_id, out_token,
      out_token_len);
}

static int preview_prompt_tokens_from_tokenizer(const char *tokenizer_path,
                                                const char *prompt,
                                                char *out_token_ids,
                                                size_t out_token_ids_len,
                                                char *out_token_texts,
                                                size_t out_token_texts_len,
                                                int32_t *out_ids,
                                                size_t out_ids_len,
                                                int *out_seed_token_id,
                                                char *out_prompt_format,
                                                size_t out_prompt_format_len,
                                                int *out_truncated) {
  AqliEdgeTextFileRead content_read;
  const char *content;
  const char *vocab_start = NULL;
  const char *vocab_end = NULL;
  size_t max_token_bytes = 0;
  int count = 0;
  int max_count = AQLI_EDGE_PROMPT_TOKEN_PREVIEW_MAX;

  if (out_token_ids != NULL && out_token_ids_len > 0) {
    out_token_ids[0] = '\0';
  }
  if (out_token_texts != NULL && out_token_texts_len > 0) {
    out_token_texts[0] = '\0';
  }
  if (out_prompt_format != NULL && out_prompt_format_len > 0) {
    out_prompt_format[0] = '\0';
  }
  if (out_seed_token_id != NULL) {
    *out_seed_token_id = 2;
  }
  if (out_truncated != NULL) {
    *out_truncated = 0;
  }
  if (tokenizer_path == NULL || tokenizer_path[0] == '\0' || prompt == NULL) {
    return 0;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &content_read)) {
    return 0;
  }
  content = content_read.content;
  if (!find_json_object_for_key(content, "vocab", &vocab_start, &vocab_end) &&
      !find_json_array_for_key(content, "vocab", &vocab_start, &vocab_end)) {
    release_text_file_read(&content_read);
    return 0;
  }

  if (out_ids_len > 0 && out_ids_len < (size_t)max_count) {
    max_count = (int)out_ids_len;
  }
  max_token_bytes = tokenizer_index_max_token_bytes(content);

  {
    static const char *const legacy_turn_tokens[] = {"<|turn>",
                                                     "<start_of_turn>",
                                                     "<|im_start|>"};
    static const char *const legacy_end_turn_tokens[] = {"<turn|>",
                                                         "<end_of_turn>",
                                                         "<|im_end|>"};
    static const char *const gemma_turn_tokens[] = {"<start_of_turn>",
                                                    "<|turn>",
                                                    "<|im_start|>"};
    static const char *const gemma_end_turn_tokens[] = {"<end_of_turn>",
                                                        "<turn|>",
                                                        "<|im_end|>"};
    static const char *const chatml_turn_tokens[] = {"<|im_start|>",
                                                     "<start_of_turn>",
                                                     "<|turn>"};
    static const char *const chatml_end_turn_tokens[] = {"<|im_end|>",
                                                         "<end_of_turn>",
                                                         "<turn|>"};
    static const char *const legacy_assistant_roles[] = {"model",
                                                         "assistant"};
    static const char *const chatml_assistant_roles[] = {"assistant",
                                                         "model"};
    static const char *const llama3_assistant_roles[] = {"assistant",
                                                         "model"};
    const char *const *turn_token_candidates = legacy_turn_tokens;
    const char *const *end_turn_token_candidates = legacy_end_turn_tokens;
    const char *const *assistant_role_candidates = legacy_assistant_roles;
    size_t turn_token_count =
        sizeof(legacy_turn_tokens) / sizeof(legacy_turn_tokens[0]);
    size_t end_turn_token_count =
        sizeof(legacy_end_turn_tokens) / sizeof(legacy_end_turn_tokens[0]);
    size_t assistant_role_count =
        sizeof(legacy_assistant_roles) / sizeof(legacy_assistant_roles[0]);
    int bos_id = -1;
    int turn_id = -1;
    int end_turn_id = -1;
    int user_id = -1;
    int assistant_id = -1;
    int newline_id = -1;
    int use_template_newlines = 0;
    int requires_bos_token = 1;
    int has_bos_token = 0;
    int has_chat_template = 0;
    int should_append_bos_token = 0;
    char bos_text[160] = "";
    char turn_text[160] = "";
    char end_turn_text[160] = "";
    char user_text[160] = "";
    char assistant_text[160] = "";
    char newline_text[160] = "";
    char chat_prompt_format[64] = "";

    has_chat_template = tokenizer_chat_template_prompt_options(
        tokenizer_path, chat_prompt_format, sizeof(chat_prompt_format),
        &use_template_newlines, &requires_bos_token);
    if (string_equals(chat_prompt_format, "chatml-chat-template")) {
      turn_token_candidates = chatml_turn_tokens;
      end_turn_token_candidates = chatml_end_turn_tokens;
      turn_token_count =
          sizeof(chatml_turn_tokens) / sizeof(chatml_turn_tokens[0]);
      end_turn_token_count =
          sizeof(chatml_end_turn_tokens) / sizeof(chatml_end_turn_tokens[0]);
      assistant_role_candidates = chatml_assistant_roles;
      assistant_role_count = sizeof(chatml_assistant_roles) /
                             sizeof(chatml_assistant_roles[0]);
    } else if (string_equals(chat_prompt_format, "llama3-chat-template")) {
      assistant_role_candidates = llama3_assistant_roles;
      assistant_role_count = sizeof(llama3_assistant_roles) /
                             sizeof(llama3_assistant_roles[0]);
    } else if (string_equals(chat_prompt_format, "gemma-chat-template")) {
      turn_token_candidates = gemma_turn_tokens;
      end_turn_token_candidates = gemma_end_turn_tokens;
      turn_token_count =
          sizeof(gemma_turn_tokens) / sizeof(gemma_turn_tokens[0]);
      end_turn_token_count =
          sizeof(gemma_end_turn_tokens) / sizeof(gemma_end_turn_tokens[0]);
    }
    has_bos_token =
        resolve_prompt_bos_token(tokenizer_path, content, vocab_start,
                                 vocab_end, &bos_id, bos_text,
                                 sizeof(bos_text));
    should_append_bos_token =
        has_bos_token && (!has_chat_template || requires_bos_token);

    if (string_equals(chat_prompt_format, "mistral-inst-template") &&
        (should_append_bos_token ||
         (has_chat_template && !requires_bos_token))) {
      int inst_id = -1;
      int end_inst_id = -1;
      int reserve_slots = 1;
      char inst_text[160] = "";
      char end_inst_text[160] = "";

      if (resolve_prompt_exact_token(content, vocab_start, vocab_end, "[INST]",
                                     &inst_id, inst_text,
                                     sizeof(inst_text)) &&
          resolve_prompt_exact_token(content, vocab_start, vocab_end,
                                     "[/INST]", &end_inst_id, end_inst_text,
                                     sizeof(end_inst_text))) {
        if (should_append_bos_token) {
          append_prompt_preview_token(bos_id, bos_text, out_token_ids,
                                      out_token_ids_len, out_token_texts,
                                      out_token_texts_len, out_ids, out_ids_len,
                                      &count, max_count, out_seed_token_id);
        }
        append_prompt_preview_token(inst_id, inst_text, out_token_ids,
                                    out_token_ids_len, out_token_texts,
                                    out_token_texts_len, out_ids, out_ids_len,
                                    &count, max_count, out_seed_token_id);
        append_prompt_word_tokens_preview(
            content, vocab_start, vocab_end, prompt, out_token_ids,
            out_token_ids_len, out_token_texts, out_token_texts_len, out_ids,
            out_ids_len, &count, max_count, reserve_slots, out_seed_token_id,
            out_truncated, max_token_bytes);
        append_prompt_preview_token(end_inst_id, end_inst_text, out_token_ids,
                                    out_token_ids_len, out_token_texts,
                                    out_token_texts_len, out_ids, out_ids_len,
                                    &count, max_count, out_seed_token_id);
        if (out_prompt_format != NULL && out_prompt_format_len > 0) {
          snprintf(out_prompt_format, out_prompt_format_len, "%s",
                   chat_prompt_format);
        }
        release_text_file_read(&content_read);
        return count;
      }
    }

    if (string_equals(chat_prompt_format, "llama3-chat-template") &&
        (should_append_bos_token ||
         (has_chat_template && !requires_bos_token))) {
      int header_start_id = -1;
      int header_end_id = -1;
      int eot_id = -1;
      int append_template_newlines = 0;
      int reserve_slots = 4;
      char header_start_text[160] = "";
      char header_end_text[160] = "";
      char eot_text[160] = "";

      append_template_newlines =
          use_template_newlines &&
          resolve_prompt_structural_whitespace_token(
              content, vocab_start, vocab_end, '\n', &newline_id,
              newline_text, sizeof(newline_text));
      if (append_template_newlines) {
        reserve_slots += 2;
      }
      if (resolve_prompt_exact_token(content, vocab_start, vocab_end,
                                     "<|start_header_id|>",
                                     &header_start_id, header_start_text,
                                     sizeof(header_start_text)) &&
          resolve_prompt_exact_token(content, vocab_start, vocab_end,
                                     "<|end_header_id|>", &header_end_id,
                                     header_end_text,
                                     sizeof(header_end_text)) &&
          resolve_prompt_exact_token(content, vocab_start, vocab_end,
                                     "<|eot_id|>", &eot_id, eot_text,
                                     sizeof(eot_text)) &&
          resolve_prompt_role_token(content, vocab_start, vocab_end, "user",
                                    &user_id, user_text, sizeof(user_text)) &&
          resolve_prompt_first_role_token(
              content, vocab_start, vocab_end, assistant_role_candidates,
              assistant_role_count, &assistant_id, assistant_text,
              sizeof(assistant_text))) {
        if (should_append_bos_token) {
          append_prompt_preview_token(bos_id, bos_text, out_token_ids,
                                      out_token_ids_len, out_token_texts,
                                      out_token_texts_len, out_ids, out_ids_len,
                                      &count, max_count, out_seed_token_id);
        }
        append_prompt_preview_token(
            header_start_id, header_start_text, out_token_ids,
            out_token_ids_len, out_token_texts, out_token_texts_len, out_ids,
            out_ids_len, &count, max_count, out_seed_token_id);
        append_prompt_preview_token(user_id, user_text, out_token_ids,
                                    out_token_ids_len, out_token_texts,
                                    out_token_texts_len, out_ids, out_ids_len,
                                    &count, max_count, out_seed_token_id);
        append_prompt_preview_token(
            header_end_id, header_end_text, out_token_ids, out_token_ids_len,
            out_token_texts, out_token_texts_len, out_ids, out_ids_len, &count,
            max_count, out_seed_token_id);
        if (append_template_newlines) {
          append_prompt_preview_token(
              newline_id, newline_text, out_token_ids, out_token_ids_len,
              out_token_texts, out_token_texts_len, out_ids, out_ids_len,
              &count, max_count, out_seed_token_id);
          append_prompt_preview_token(
              newline_id, newline_text, out_token_ids, out_token_ids_len,
              out_token_texts, out_token_texts_len, out_ids, out_ids_len,
              &count, max_count, out_seed_token_id);
        }
        append_prompt_word_tokens_preview(
            content, vocab_start, vocab_end, prompt, out_token_ids,
            out_token_ids_len, out_token_texts, out_token_texts_len, out_ids,
            out_ids_len, &count, max_count, reserve_slots, out_seed_token_id,
            out_truncated, max_token_bytes);
        append_prompt_preview_token(eot_id, eot_text, out_token_ids,
                                    out_token_ids_len, out_token_texts,
                                    out_token_texts_len, out_ids, out_ids_len,
                                    &count, max_count, out_seed_token_id);
        append_prompt_preview_token(
            header_start_id, header_start_text, out_token_ids,
            out_token_ids_len, out_token_texts, out_token_texts_len, out_ids,
            out_ids_len, &count, max_count, out_seed_token_id);
        append_prompt_preview_token(assistant_id, assistant_text, out_token_ids,
                                    out_token_ids_len, out_token_texts,
                                    out_token_texts_len, out_ids, out_ids_len,
                                    &count, max_count, out_seed_token_id);
        append_prompt_preview_token(
            header_end_id, header_end_text, out_token_ids, out_token_ids_len,
            out_token_texts, out_token_texts_len, out_ids, out_ids_len, &count,
            max_count, out_seed_token_id);
        if (append_template_newlines) {
          append_prompt_preview_token(
              newline_id, newline_text, out_token_ids, out_token_ids_len,
              out_token_texts, out_token_texts_len, out_ids, out_ids_len,
              &count, max_count, out_seed_token_id);
          append_prompt_preview_token(
              newline_id, newline_text, out_token_ids, out_token_ids_len,
              out_token_texts, out_token_texts_len, out_ids, out_ids_len,
              &count, max_count, out_seed_token_id);
        }
        if (out_prompt_format != NULL && out_prompt_format_len > 0) {
          snprintf(out_prompt_format, out_prompt_format_len, "%s",
                   chat_prompt_format);
        }
        release_text_file_read(&content_read);
        return count;
      }
    }

    if ((should_append_bos_token ||
         (has_chat_template && !requires_bos_token)) &&
        resolve_prompt_first_exact_token(
            content, vocab_start, vocab_end, turn_token_candidates,
            turn_token_count, &turn_id, turn_text,
            sizeof(turn_text)) &&
        resolve_prompt_first_exact_token(
            content, vocab_start, vocab_end, end_turn_token_candidates,
            end_turn_token_count, &end_turn_id,
            end_turn_text, sizeof(end_turn_text)) &&
        resolve_prompt_role_token(content, vocab_start, vocab_end, "user",
                                  &user_id, user_text, sizeof(user_text)) &&
        resolve_prompt_first_role_token(
            content, vocab_start, vocab_end, assistant_role_candidates,
            assistant_role_count, &assistant_id,
            assistant_text, sizeof(assistant_text))) {
      int reserve_slots = 3;
      int append_template_newlines = 0;

      append_template_newlines =
          use_template_newlines &&
          resolve_prompt_structural_whitespace_token(
              content, vocab_start, vocab_end, '\n', &newline_id,
              newline_text, sizeof(newline_text));
      if (append_template_newlines) {
        reserve_slots += 2;
      }

      if (should_append_bos_token) {
        append_prompt_preview_token(bos_id, bos_text, out_token_ids,
                                    out_token_ids_len, out_token_texts,
                                    out_token_texts_len, out_ids, out_ids_len,
                                    &count, max_count, out_seed_token_id);
      }
      append_prompt_preview_token(turn_id, turn_text, out_token_ids,
                                  out_token_ids_len, out_token_texts,
                                  out_token_texts_len, out_ids, out_ids_len,
                                  &count, max_count, out_seed_token_id);
      append_prompt_preview_token(user_id, user_text, out_token_ids,
                                  out_token_ids_len, out_token_texts,
                                  out_token_texts_len, out_ids, out_ids_len,
                                  &count, max_count, out_seed_token_id);
      if (append_template_newlines) {
        append_prompt_preview_token(
            newline_id, newline_text, out_token_ids, out_token_ids_len,
            out_token_texts, out_token_texts_len, out_ids, out_ids_len, &count,
            max_count, out_seed_token_id);
      }
      append_prompt_word_tokens_preview(
          content, vocab_start, vocab_end, prompt, out_token_ids,
          out_token_ids_len, out_token_texts, out_token_texts_len, out_ids,
          out_ids_len, &count, max_count, reserve_slots, out_seed_token_id,
          out_truncated, max_token_bytes);
      append_prompt_preview_token(end_turn_id, end_turn_text, out_token_ids,
                                  out_token_ids_len, out_token_texts,
                                  out_token_texts_len, out_ids, out_ids_len,
                                  &count, max_count, out_seed_token_id);
      if (append_template_newlines) {
        append_prompt_preview_token(
            newline_id, newline_text, out_token_ids, out_token_ids_len,
            out_token_texts, out_token_texts_len, out_ids, out_ids_len, &count,
            max_count, out_seed_token_id);
      }
      append_prompt_preview_token(turn_id, turn_text, out_token_ids,
                                  out_token_ids_len, out_token_texts,
                                  out_token_texts_len, out_ids, out_ids_len,
                                  &count, max_count, out_seed_token_id);
      append_prompt_preview_token(assistant_id, assistant_text, out_token_ids,
                                  out_token_ids_len, out_token_texts,
                                  out_token_texts_len, out_ids, out_ids_len,
                                  &count, max_count, out_seed_token_id);
      if (append_template_newlines) {
        append_prompt_preview_token(
            newline_id, newline_text, out_token_ids, out_token_ids_len,
            out_token_texts, out_token_texts_len, out_ids, out_ids_len, &count,
            max_count, out_seed_token_id);
      }
      if (out_prompt_format != NULL && out_prompt_format_len > 0) {
        snprintf(out_prompt_format, out_prompt_format_len, "%s",
                 chat_prompt_format[0] == '\0' ? "gemma4-chat-preview"
                                                : chat_prompt_format);
      }
      release_text_file_read(&content_read);
      return count;
    }
  }

  append_prompt_word_tokens_preview(
      content, vocab_start, vocab_end, prompt, out_token_ids, out_token_ids_len,
      out_token_texts, out_token_texts_len, out_ids, out_ids_len, &count,
      max_count, 0, out_seed_token_id, out_truncated, max_token_bytes);
  if (count > 0 && out_prompt_format != NULL && out_prompt_format_len > 0) {
    snprintf(out_prompt_format, out_prompt_format_len, "word-preview");
  }

  release_text_file_read(&content_read);
  return count;
}

static void summarize_litert_float32_logits(
    const unsigned char *bytes, size_t byte_count, int *out_greedy_token_id,
    char *out_top_token_ids, size_t out_top_token_ids_len,
    char *out_top_logits, size_t out_top_logits_len) {
  int top_ids[5] = {-1, -1, -1, -1, -1};
  float top_values[5] = {0, 0, 0, 0, 0};
  size_t token_count;
  int top_count = 0;
  size_t i;

  if (out_greedy_token_id != NULL) {
    *out_greedy_token_id = -1;
  }
  if (out_top_token_ids != NULL && out_top_token_ids_len > 0) {
    out_top_token_ids[0] = '\0';
  }
  if (out_top_logits != NULL && out_top_logits_len > 0) {
    out_top_logits[0] = '\0';
  }
  if (bytes == NULL || byte_count < sizeof(float) ||
      byte_count % sizeof(float) != 0) {
    return;
  }

  token_count = byte_count / sizeof(float);
  for (i = 0; i < token_count; i++) {
    float value;
    int insert_at;
    int compare_count;
    int j;

    memcpy(&value, bytes + (i * sizeof(float)), sizeof(value));
    if (value != value) {
      continue;
    }
    compare_count = top_count < 5 ? top_count : 5;
    insert_at = 0;
    while (insert_at < compare_count && value <= top_values[insert_at]) {
      insert_at++;
    }
    if (compare_count == 5 && insert_at == 5) {
      continue;
    }
    if (top_count < 5) {
      top_count++;
    }
    for (j = top_count - 1; j > insert_at; j--) {
      top_values[j] = top_values[j - 1];
      top_ids[j] = top_ids[j - 1];
    }
    top_values[insert_at] = value;
    top_ids[insert_at] = (int)i;
  }

  if (top_count <= 0) {
    return;
  }
  if (out_greedy_token_id != NULL) {
    *out_greedy_token_id = top_ids[0];
  }
  for (i = 0; i < (size_t)top_count; i++) {
    char part[96];

    snprintf(part, sizeof(part), "%s%d", i == 0 ? "" : ",", top_ids[i]);
    append_text(out_top_token_ids, out_top_token_ids_len, part);
    snprintf(part, sizeof(part), "%s%d=%.6g", i == 0 ? "" : ",", top_ids[i],
             top_values[i]);
    append_text(out_top_logits, out_top_logits_len, part);
  }
}

static int summarize_litert_output_float32_logits_at(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtSignatureBuffers *buffers, int index, const char *name,
    size_t *out_byte_count, int *out_greedy_token_id, char *out_top_token_ids,
    size_t out_top_token_ids_len, char *out_top_logits,
    size_t out_top_logits_len, char *message, size_t message_len) {
  void *locked = NULL;
  size_t buffer_size = 0;
  int status;

  if (out_byte_count != NULL) {
    *out_byte_count = 0;
  }
  if (api == NULL || buffers == NULL || index < 0 ||
      (size_t)index >= buffers->output_count) {
    snprintf(message, message_len,
             "internal LiteRT logits summary arguments missing");
    return 0;
  }
  buffer_size = buffers->output_buffer_sizes[index];
  status = api->lock_buffer(buffers->output_buffers[index], &locked,
                            AQLI_EDGE_LITERT_LOCK_READ);
  if (status != 0 || locked == NULL) {
    snprintf(message, message_len, "LiteRT output '%s' lock failed%s%s", name,
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  summarize_litert_float32_logits((const unsigned char *)locked, buffer_size,
                                  out_greedy_token_id, out_top_token_ids,
                                  out_top_token_ids_len, out_top_logits,
                                  out_top_logits_len);
  status = api->unlock_buffer(buffers->output_buffers[index]);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT output '%s' unlock failed%s%s", name,
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  if (out_byte_count != NULL) {
    *out_byte_count = buffer_size;
  }
  return 1;
}

static int zero_litert_decode_inputs(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtSignatureBuffers *buffers, char *message,
    size_t message_len) {
  size_t i;

  for (i = 0; i < buffers->input_count; i++) {
    if (!zero_litert_input_buffer(api, buffers->input_buffers[i],
                                  buffers->input_buffer_sizes[i], message,
                                  message_len)) {
      return 0;
    }
  }
  return 1;
}

static int seed_litert_decode_mask_at(
    const AqliEdgeLiteRtInvocationApi *api,
    AqliEdgeLiteRtSignatureBuffers *buffers, int index, char *message,
    size_t message_len) {
  void *locked = NULL;
  size_t buffer_size = 0;
  int status;

  if (index < 0) {
    return 1;
  }
  if (api == NULL || buffers == NULL || (size_t)index >= buffers->input_count) {
    snprintf(message, message_len, "internal LiteRT mask input missing");
    return 0;
  }
  buffer_size = buffers->input_buffer_sizes[index];
  status = api->lock_buffer(buffers->input_buffers[index], &locked,
                            AQLI_EDGE_LITERT_LOCK_WRITE);
  if (status != 0 || locked == NULL) {
    snprintf(message, message_len, "LiteRT mask input lock failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  memset(locked, 0, buffer_size);
  if (buffer_size > 0) {
    ((unsigned char *)locked)[buffer_size - 1] = 1;
  }
  status = api->unlock_buffer(buffers->input_buffers[index]);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT mask input unlock failed%s%s",
             api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  return 1;
}

static int run_litert_signature_buffers(
    const AqliEdgeLiteRtInvocationApi *api, void *compiled_model,
    AqliEdgeLiteRtSignatureBuffers *buffers, const char *signature_key,
    char *message, size_t message_len) {
  int status;

  status = api->run_compiled_model(
      compiled_model, buffers->signature_index, buffers->input_count,
      buffers->input_buffers, buffers->output_count, buffers->output_buffers);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT signature '%s' invocation failed%s%s",
             signature_key, api->status_string == NULL ? "" : ": ",
             litert_status_message(api->status_string, status));
    return 0;
  }
  return 1;
}

static void close_litert_decode_context(AqliEdgeLiteRtDecodeContext *context) {
  if (context == NULL) {
    return;
  }
  if (!context->initialized) {
    memset(context, 0, sizeof(*context));
    return;
  }
  close_litert_signature_buffers(&context->api, &context->decode_buffers);
  close_litert_signature_buffers(&context->api, &context->per_layer_buffers);
  close_litert_signature_buffers(&context->api, &context->embedder_buffers);
  close_litert_compiled_slice(&context->api, &context->decode_slice);
  close_litert_compiled_slice(&context->api, &context->per_layer_slice);
  close_litert_compiled_slice(&context->api, &context->embedder_slice);
  if (context->options != NULL && context->api.destroy_options != NULL) {
    context->api.destroy_options(context->options);
  }
  if (context->environment != NULL &&
      context->api.destroy_environment != NULL) {
    context->api.destroy_environment(context->environment);
  }
  close_litert_invocation_api(&context->api);
  memset(context, 0, sizeof(*context));
}

static void release_slot_litert_decode_context(AqliEdgeModelSlot *slot) {
  if (slot == NULL || slot->litert_decode_context == NULL) {
    return;
  }
  close_litert_decode_context(slot->litert_decode_context);
  free(slot->litert_decode_context);
  slot->litert_decode_context = NULL;
}

static void record_slot_litert_decode_prepare(AqliEdgeModelSlot *slot,
                                              int cache_hit) {
  if (slot == NULL) {
    return;
  }
  slot->litert_decode_prepare_count++;
  if (cache_hit) {
    slot->litert_decode_cache_hit_count++;
  }
}

static int litert_decode_context_matches(
    const AqliEdgeLiteRtDecodeContext *context, const char *path,
    int embedder_index, unsigned long long embedder_offset,
    unsigned long long embedder_bytes, int per_layer_index,
    unsigned long long per_layer_offset, unsigned long long per_layer_bytes,
    int decode_index, unsigned long long decode_offset,
    unsigned long long decode_bytes) {
  return context != NULL && context->ready && string_equals(context->model_path, path) &&
         context->embedder_index == embedder_index &&
         context->embedder_offset == embedder_offset &&
         context->embedder_bytes == embedder_bytes &&
         context->per_layer_index == per_layer_index &&
         context->per_layer_offset == per_layer_offset &&
         context->per_layer_bytes == per_layer_bytes &&
         context->decode_index == decode_index &&
         context->decode_offset == decode_offset &&
         context->decode_bytes == decode_bytes;
}

static int prepare_litert_decode_context(
    AqliEdgeLiteRtDecodeContext *context, const char *path, int embedder_index,
    unsigned long long embedder_offset, unsigned long long embedder_bytes,
    int per_layer_index, unsigned long long per_layer_offset,
    unsigned long long per_layer_bytes, int decode_index,
    unsigned long long decode_offset, unsigned long long decode_bytes,
    int *out_cache_hit, unsigned long long *out_setup_millis, char *message,
    size_t message_len) {
  unsigned long long start_millis;
  unsigned long long end_millis;
  int status;

  if (out_cache_hit != NULL) {
    *out_cache_hit = 0;
  }
  if (out_setup_millis != NULL) {
    *out_setup_millis = 0;
  }
  if (context == NULL) {
    snprintf(message, message_len, "internal LiteRT decode context missing");
    return 0;
  }
  if (embedder_index < 0 || per_layer_index < 0 || decode_index < 0) {
    snprintf(message, message_len,
             "LiteRT raw embedder/per-layer/decode segments were not detected");
    return 0;
  }
  if (litert_decode_context_matches(context, path, embedder_index,
                                    embedder_offset, embedder_bytes,
                                    per_layer_index, per_layer_offset,
                                    per_layer_bytes, decode_index,
                                    decode_offset, decode_bytes)) {
    if (out_cache_hit != NULL) {
      *out_cache_hit = 1;
    }
    return 1;
  }

  close_litert_decode_context(context);
  init_litert_decode_context_storage(context);
  start_millis = monotonic_millis();

  if (!load_litert_invocation_api(&context->api, message, message_len)) {
    close_litert_decode_context(context);
    return 0;
  }

  status = context->api.create_environment(0, NULL, &context->environment);
  if (status != 0 || context->environment == NULL) {
    snprintf(message, message_len, "LiteRT environment creation failed%s%s",
             context->api.status_string == NULL ? "" : ": ",
             litert_status_message(context->api.status_string, status));
    close_litert_decode_context(context);
    return 0;
  }
  status = context->api.create_options(&context->options);
  if (status == 0) {
    status = context->api.set_hardware_accelerators(context->options, 1);
  }
  if (status != 0 || context->options == NULL) {
    snprintf(message, message_len, "LiteRT options creation failed%s%s",
             context->api.status_string == NULL ? "" : ": ",
             litert_status_message(context->api.status_string, status));
    close_litert_decode_context(context);
    return 0;
  }

  if (!open_litert_compiled_slice(
          &context->api, path, embedder_offset, embedder_bytes,
          context->environment, context->options, &context->embedder_slice,
          message, message_len) ||
      !open_litert_compiled_slice(
          &context->api, path, per_layer_offset, per_layer_bytes,
          context->environment, context->options, &context->per_layer_slice,
          message, message_len) ||
      !open_litert_compiled_slice(
          &context->api, path, decode_offset, decode_bytes,
          context->environment, context->options, &context->decode_slice, message,
          message_len)) {
    close_litert_decode_context(context);
    return 0;
  }
  context->compiled_count = 3;

  if (!create_litert_signature_buffers(
          &context->api, context->environment,
          context->embedder_slice.compiled_model, context->embedder_slice.model,
          "embedder", &context->embedder_buffers, message, message_len) ||
      !create_litert_signature_buffers(
          &context->api, context->environment,
          context->per_layer_slice.compiled_model, context->per_layer_slice.model,
          "per_layer_embedder", &context->per_layer_buffers, message,
          message_len) ||
      !create_litert_signature_buffers(
          &context->api, context->environment,
          context->decode_slice.compiled_model, context->decode_slice.model,
          "decode", &context->decode_buffers, message, message_len)) {
    close_litert_decode_context(context);
    return 0;
  }
  if (context->embedder_buffers.input_count <= 0 ||
      context->per_layer_buffers.input_count <= 0) {
    snprintf(message, message_len,
             "LiteRT embedder token inputs were not available");
    close_litert_decode_context(context);
    return 0;
  }

  context->embedder_token_input_index = 0;
  context->per_layer_token_input_index = 0;
  context->embedder_embeddings_output_index = find_litert_buffer_name_index(
      context->embedder_buffers.output_names,
      context->embedder_buffers.output_count, "embeddings");
  context->per_layer_embeddings_output_index = find_litert_buffer_name_index(
      context->per_layer_buffers.output_names,
      context->per_layer_buffers.output_count, "embeddings");
  context->decode_embeddings_input_index = find_litert_buffer_name_index(
      context->decode_buffers.input_names, context->decode_buffers.input_count,
      "embeddings");
  context->decode_per_layer_embeddings_input_index =
      find_litert_buffer_name_index(context->decode_buffers.input_names,
                                    context->decode_buffers.input_count,
                                    "per_layer_embeddings");
  context->decode_input_pos_index = find_litert_buffer_name_index(
      context->decode_buffers.input_names, context->decode_buffers.input_count,
      "input_pos");
  context->decode_mask_input_index = find_litert_buffer_name_index(
      context->decode_buffers.input_names, context->decode_buffers.input_count,
      "mask");
  context->decode_logits_output_index = find_litert_buffer_name_index(
      context->decode_buffers.output_names, context->decode_buffers.output_count,
      "logits");
  if (context->embedder_embeddings_output_index < 0 ||
      context->per_layer_embeddings_output_index < 0 ||
      context->decode_embeddings_input_index < 0 ||
      context->decode_per_layer_embeddings_input_index < 0 ||
      context->decode_input_pos_index < 0 ||
      context->decode_logits_output_index < 0) {
    snprintf(message, message_len,
             "LiteRT decode hot-path buffers were not all available");
    close_litert_decode_context(context);
    return 0;
  }
  collect_litert_kv_cache_bindings(&context->decode_buffers,
                                   &context->decode_kv_bindings);
  snprintf(context->model_path, sizeof(context->model_path), "%s",
           path == NULL ? "" : path);
  context->embedder_index = embedder_index;
  context->embedder_offset = embedder_offset;
  context->embedder_bytes = embedder_bytes;
  context->per_layer_index = per_layer_index;
  context->per_layer_offset = per_layer_offset;
  context->per_layer_bytes = per_layer_bytes;
  context->decode_index = decode_index;
  context->decode_offset = decode_offset;
  context->decode_bytes = decode_bytes;
  context->ready = 1;

  end_millis = monotonic_millis();
  if (out_setup_millis != NULL && start_millis > 0 && end_millis >= start_millis) {
    *out_setup_millis = end_millis - start_millis;
  }
  return 1;
}

static AqliEdgeLiteRtDecodeContext *ensure_slot_litert_decode_context(
    AqliEdgeModelSlot *slot, char *message, size_t message_len) {
  if (slot == NULL) {
    snprintf(message, message_len, "model handle is not open");
    return NULL;
  }
  if (slot->litert_decode_context == NULL) {
    slot->litert_decode_context =
        (AqliEdgeLiteRtDecodeContext *)calloc(1, sizeof(*slot->litert_decode_context));
    if (slot->litert_decode_context == NULL) {
      snprintf(message, message_len, "LiteRT decode context allocation failed");
      return NULL;
    }
  }
  return slot->litert_decode_context;
}

static int run_litert_decode_context(
    AqliEdgeLiteRtDecodeContext *context, unsigned long long initial_setup_millis,
    int cache_hit, int *compiled_count, int *invoked_count,
    unsigned long long *out_output_bytes, unsigned long long *out_logits_bytes,
    int32_t seed_token_id, const int32_t *seed_token_ids,
    size_t seed_token_count, int generation_token_count,
    const int32_t *stop_token_ids, size_t stop_token_count,
    int *out_generation_stopped, int *out_generation_stop_token_id,
    unsigned long long *out_elapsed_millis,
    unsigned long long *out_setup_millis,
    unsigned long long *out_loop_millis, int *out_generated_token_count,
    char *out_generated_token_ids, size_t out_generated_token_ids_len,
    int *out_greedy_token_id, char *out_top_token_ids,
    size_t out_top_token_ids_len, char *out_top_logits,
    size_t out_top_logits_len, aqli_edge_token_callback callback, void *user_data, const char *tokenizer_path, char *message, size_t message_len) {
  const AqliEdgeLiteRtInvocationApi *api;
  size_t logits_byte_count = 0;
  unsigned long long total_output_bytes = 0;
  unsigned long long start_millis = 0;
  unsigned long long loop_start_millis = 0;
  unsigned long long elapsed_millis = 0;
  unsigned long long setup_millis = initial_setup_millis;
  unsigned long long loop_millis = 0;
  int invoked = 0;
  int kv_copy_count = 0;
  int last_token_id = seed_token_id;
  int next_generated_token_id = -1;
  int generated_token_count = 0;
  int generation_stopped = 0;
  int generation_stop_token_id = -1;
  int status;
  size_t i;
  size_t seed_step_count;
  size_t total_step_count;
  size_t step;

  if (compiled_count != NULL) {
    *compiled_count = context == NULL ? 0 : context->compiled_count;
  }
  if (invoked_count != NULL) {
    *invoked_count = 0;
  }
  if (out_output_bytes != NULL) {
    *out_output_bytes = 0;
  }
  if (out_logits_bytes != NULL) {
    *out_logits_bytes = 0;
  }
  if (out_elapsed_millis != NULL) {
    *out_elapsed_millis = 0;
  }
  if (out_setup_millis != NULL) {
    *out_setup_millis = initial_setup_millis;
  }
  if (out_loop_millis != NULL) {
    *out_loop_millis = 0;
  }
  if (out_generation_stopped != NULL) {
    *out_generation_stopped = 0;
  }
  if (out_generation_stop_token_id != NULL) {
    *out_generation_stop_token_id = -1;
  }
  if (out_generated_token_count != NULL) {
    *out_generated_token_count = 0;
  }
  if (out_generated_token_ids != NULL && out_generated_token_ids_len > 0) {
    out_generated_token_ids[0] = '\0';
  }
  if (out_greedy_token_id != NULL) {
    *out_greedy_token_id = -1;
  }
  if (out_top_token_ids != NULL && out_top_token_ids_len > 0) {
    out_top_token_ids[0] = '\0';
  }
  if (out_top_logits != NULL && out_top_logits_len > 0) {
    out_top_logits[0] = '\0';
  }
  if (context == NULL || !context->ready) {
    snprintf(message, message_len, "LiteRT decode context is not ready");
    return 0;
  }

  api = &context->api;
  start_millis = monotonic_millis();
  loop_start_millis = monotonic_millis();
  if (start_millis > 0 && loop_start_millis >= start_millis) {
    setup_millis += loop_start_millis - start_millis;
  }

  seed_step_count =
      seed_token_ids != NULL && seed_token_count > 0 ? seed_token_count : 1;
  if (generation_token_count < 0) {
    generation_token_count = 0;
  }
  total_step_count = seed_step_count + (size_t)generation_token_count;
  for (step = 0; step < total_step_count; step++) {
    int32_t token_id;
    int step_greedy_token_id = -1;
    char step_top_token_ids[256] = "";
    char step_top_logits[512] = "";
    int step_kv_copied = 0;

    if (step < seed_step_count) {
      token_id = seed_token_ids != NULL && seed_token_count > 0
                     ? seed_token_ids[step]
                     : seed_token_id;
    } else {
      char part[48];

      if (next_generated_token_id < 0) {
        break;
      }
      token_id = next_generated_token_id;
      if (out_generated_token_ids != NULL &&
          out_generated_token_ids_len > 0) {
        snprintf(part, sizeof(part), "%s%d",
                 out_generated_token_ids[0] == '\0' ? "" : ",", token_id);
        append_text(out_generated_token_ids, out_generated_token_ids_len, part);
      }

      if (callback != NULL) {
        if (tokenizer_path != NULL && tokenizer_path[0] != '\0') {
          AqliEdgeTextFileRead tr;
          if (read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L, &tr)) {
            char text_buf[256] = "";
            char id_str[32];
            snprintf(id_str, sizeof(id_str), "%d", token_id);
            describe_tokenizer_ids_from_content_options_ext(
                tr.content, id_str, NULL, 0, text_buf, sizeof(text_buf),
                0, 1, stop_token_ids, stop_token_count, NULL, NULL, 0);
            
            callback(text_buf, token_id, 0, user_data);
            release_text_file_read(&tr);
          }
        } else {
          char fallback_text[64];
          snprintf(fallback_text, sizeof(fallback_text), "[token %d]", token_id);
          callback(fallback_text, token_id, 0, user_data);
        }
      }

      generated_token_count++;
      if (generated_token_id_is_stop(token_id, stop_token_ids, stop_token_count)) {
        generation_stopped = 1;
        generation_stop_token_id = token_id;
        last_token_id = token_id;

        if (callback != NULL) {
          if (tokenizer_path != NULL && tokenizer_path[0] != '\0') {
            AqliEdgeTextFileRead tr;
            if (read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L, &tr)) {
              char text_buf[256] = "";
              char id_str[32];
              snprintf(id_str, sizeof(id_str), "%d", token_id);
              describe_tokenizer_ids_from_content_options_ext(
                  tr.content, id_str, NULL, 0, text_buf, sizeof(text_buf),
                  0, 1, stop_token_ids, stop_token_count, NULL, NULL, 0);
              
              callback(text_buf, token_id, 1, user_data);
              release_text_file_read(&tr);
            }
          } else {
            char fallback_text[64];
            snprintf(fallback_text, sizeof(fallback_text), "[token %d]", token_id);
            callback(fallback_text, token_id, 1, user_data);
          }
        }
        break;
      }
    }

    logits_byte_count = 0;
    if (!write_litert_input_i32_at(
            api, &context->embedder_buffers,
            context->embedder_token_input_index,
            context->embedder_buffers
                .input_names[context->embedder_token_input_index],
            token_id, message, message_len) ||
        !run_litert_signature_buffers(api, context->embedder_slice.compiled_model,
                                      &context->embedder_buffers, "embedder",
                                      message, message_len)) {
      return 0;
    }
    invoked++;

    if (!write_litert_input_i32_at(
            api, &context->per_layer_buffers,
            context->per_layer_token_input_index,
            context->per_layer_buffers
                .input_names[context->per_layer_token_input_index],
            token_id, message, message_len) ||
        !run_litert_signature_buffers(
            api, context->per_layer_slice.compiled_model,
            &context->per_layer_buffers, "per_layer_embedder", message,
            message_len)) {
      return 0;
    }
    invoked++;

    if ((step == 0 &&
         !zero_litert_decode_inputs(api, &context->decode_buffers, message,
                                    message_len)) ||
        !copy_litert_output_to_input_by_index(
            api, &context->embedder_buffers,
            context->embedder_embeddings_output_index, "embeddings",
            &context->decode_buffers, context->decode_embeddings_input_index,
            "embeddings", message, message_len) ||
        !copy_litert_output_to_input_by_index(
            api, &context->per_layer_buffers,
            context->per_layer_embeddings_output_index, "embeddings",
            &context->decode_buffers,
            context->decode_per_layer_embeddings_input_index,
            "per_layer_embeddings", message, message_len) ||
        !write_litert_input_i32_at(api, &context->decode_buffers,
                                   context->decode_input_pos_index,
                                   "input_pos", (int32_t)step, message,
                                   message_len) ||
        (step == 0 &&
         !seed_litert_decode_mask_at(api, &context->decode_buffers,
                                     context->decode_mask_input_index, message,
                                     message_len)) ||
        !run_litert_signature_buffers(api, context->decode_slice.compiled_model,
                                      &context->decode_buffers, "decode",
                                      message, message_len) ||
        !summarize_litert_output_float32_logits_at(
            api, &context->decode_buffers, context->decode_logits_output_index,
            "logits", &logits_byte_count, &step_greedy_token_id,
            step_top_token_ids, sizeof(step_top_token_ids), step_top_logits,
            sizeof(step_top_logits), message, message_len)) {
      return 0;
    }
    invoked++;
    if (!carry_litert_kv_cache_outputs_by_bindings(
            api, &context->decode_buffers, &context->decode_kv_bindings,
            &step_kv_copied, message, message_len)) {
      return 0;
    }
    kv_copy_count = step_kv_copied;
    last_token_id = token_id;
    next_generated_token_id = step_greedy_token_id;
    if (out_greedy_token_id != NULL) {
      *out_greedy_token_id = step_greedy_token_id;
    }
    if (out_top_token_ids != NULL && out_top_token_ids_len > 0) {
      snprintf(out_top_token_ids, out_top_token_ids_len, "%s",
               step_top_token_ids);
    }
    if (out_top_logits != NULL && out_top_logits_len > 0) {
      snprintf(out_top_logits, out_top_logits_len, "%s", step_top_logits);
    }
  }
  
  if (!generation_stopped && callback != NULL) {
    callback("", last_token_id, 1, user_data);
  }

  if (logits_byte_count == 0) {
    snprintf(message, message_len, "LiteRT decode did not produce logits");
    return 0;
  }

  if (start_millis > 0) {
    const unsigned long long end_millis = monotonic_millis();
    if (end_millis >= start_millis) {
      elapsed_millis = end_millis - start_millis + initial_setup_millis;
    }
    if (loop_start_millis > 0 && end_millis >= loop_start_millis) {
      loop_millis = end_millis - loop_start_millis;
    }
  }

  for (i = 0; i < context->decode_buffers.output_count; i++) {
    size_t output_size = context->decode_buffers.output_buffer_sizes[i];
    if (output_size == 0 && context->decode_buffers.output_buffers[i] != NULL) {
      status =
          api->get_buffer_size(context->decode_buffers.output_buffers[i],
                               &output_size);
    } else {
      status = 0;
    }
    if (status == 0 && output_size > 0) {
      total_output_bytes += (unsigned long long)output_size;
    }
  }

  if (compiled_count != NULL) {
    *compiled_count = context->compiled_count;
  }
  if (invoked_count != NULL) {
    *invoked_count = invoked;
  }
  if (out_output_bytes != NULL) {
    *out_output_bytes = total_output_bytes;
  }
  if (out_logits_bytes != NULL) {
    *out_logits_bytes = (unsigned long long)logits_byte_count;
  }
  if (out_elapsed_millis != NULL) {
    *out_elapsed_millis = elapsed_millis;
  }
  if (out_setup_millis != NULL) {
    *out_setup_millis = setup_millis;
  }
  if (out_loop_millis != NULL) {
    *out_loop_millis = loop_millis;
  }
  if (out_generation_stopped != NULL) {
    *out_generation_stopped = generation_stopped;
  }
  if (out_generation_stop_token_id != NULL) {
    *out_generation_stop_token_id = generation_stop_token_id;
  }
  if (out_generated_token_count != NULL) {
    *out_generated_token_count = generated_token_count;
  }

  snprintf(message, message_len,
           "LiteRT raw decode smoke passed (compiled=%d, invoked=%d, "
           "cache=%s, seedSteps=%zu, generated=%d, lastToken=%d, "
           "stopped=%s, stopToken=%d, kvCopied=%d, elapsedMs=%llu, "
           "setupMs=%llu, loopMs=%llu, logitsBytes=%zu, outputBytes=%llu, "
           "greedyToken=%d, topTokens=%s)",
           context->compiled_count, invoked, cache_hit ? "hit" : "miss",
           seed_step_count, generated_token_count, last_token_id,
           generation_stopped ? "true" : "false", generation_stop_token_id,
           kv_copy_count, elapsed_millis, setup_millis, loop_millis,
           logits_byte_count, total_output_bytes,
           out_greedy_token_id == NULL ? -1 : *out_greedy_token_id,
           out_top_token_ids == NULL ? "" : out_top_token_ids);
  return 1;
}

static int litert_slot_decode_invocation(
    AqliEdgeModelSlot *slot, int embedder_index,
    unsigned long long embedder_offset, unsigned long long embedder_bytes,
    int per_layer_index, unsigned long long per_layer_offset,
    unsigned long long per_layer_bytes, int decode_index,
    unsigned long long decode_offset, unsigned long long decode_bytes,
    int *out_cache_hit, int *compiled_count, int *invoked_count,
    unsigned long long *out_output_bytes, unsigned long long *out_logits_bytes,
    int32_t seed_token_id, const int32_t *seed_token_ids,
    size_t seed_token_count, int generation_token_count,
    const int32_t *stop_token_ids, size_t stop_token_count,
    int *out_generation_stopped, int *out_generation_stop_token_id,
    unsigned long long *out_elapsed_millis,
    unsigned long long *out_setup_millis,
    unsigned long long *out_loop_millis, int *out_generated_token_count,
    char *out_generated_token_ids, size_t out_generated_token_ids_len,
    int *out_greedy_token_id, char *out_top_token_ids,
    size_t out_top_token_ids_len, char *out_top_logits,
    size_t out_top_logits_len, aqli_edge_token_callback callback, void *user_data, const char *tokenizer_path, char *message, size_t message_len) {
  AqliEdgeLiteRtDecodeContext *context;
  unsigned long long setup_millis = 0;
  int cache_hit = 0;
  int ok;

  if (out_cache_hit != NULL) {
    *out_cache_hit = 0;
  }
  context = ensure_slot_litert_decode_context(slot, message, message_len);
  if (context == NULL) {
    return 0;
  }
  if (!prepare_litert_decode_context(
          context, slot->model_path, embedder_index, embedder_offset,
          embedder_bytes, per_layer_index, per_layer_offset, per_layer_bytes,
          decode_index, decode_offset, decode_bytes, &cache_hit, &setup_millis,
          message, message_len)) {
    return 0;
  }
  record_slot_litert_decode_prepare(slot, cache_hit);
  if (out_cache_hit != NULL) {
    *out_cache_hit = cache_hit;
  }
  ok = run_litert_decode_context(
      context, setup_millis, cache_hit, compiled_count, invoked_count,
      out_output_bytes, out_logits_bytes, seed_token_id, seed_token_ids,
      seed_token_count, generation_token_count, stop_token_ids, stop_token_count,
      out_generation_stopped, out_generation_stop_token_id, out_elapsed_millis,
      out_setup_millis, out_loop_millis, out_generated_token_count,
      out_generated_token_ids, out_generated_token_ids_len, out_greedy_token_id,
      out_top_token_ids, out_top_token_ids_len, out_top_logits,
      out_top_logits_len, callback, user_data, tokenizer_path, message, message_len);
  if (!ok) {
    close_litert_decode_context(context);
  }
  return ok;
}

static int litert_run_zero_input_signature_smoke(
    void *environment, void *model, void *compiled_model,
    const char *signature_key,
    LiteRtGetStatusStringFn status_string,
    LiteRtGetNumModelSignaturesFn get_num_signatures,
    LiteRtGetModelSignatureFn get_signature,
    LiteRtGetSignatureKeyFn get_signature_key,
    LiteRtGetNumSignatureInputsFn get_num_inputs,
    LiteRtGetNumSignatureOutputsFn get_num_outputs,
    LiteRtGetSignatureInputTensorByIndexFn get_input_tensor,
    LiteRtGetSignatureOutputTensorByIndexFn get_output_tensor,
    LiteRtGetRankedTensorTypeFn get_ranked_tensor_type,
    LiteRtGetCompiledModelInputBufferRequirementsFn get_input_requirements,
    LiteRtGetCompiledModelOutputBufferRequirementsFn get_output_requirements,
    LiteRtCreateManagedTensorBufferFromRequirementsFn create_buffer,
    LiteRtDestroyTensorBufferFn destroy_buffer,
    LiteRtLockTensorBufferFn lock_buffer,
    LiteRtUnlockTensorBufferFn unlock_buffer,
    LiteRtGetTensorBufferSizeFn get_buffer_size,
    LiteRtRunCompiledModelFn run_compiled_model,
    unsigned long long *out_output_bytes, char *message, size_t message_len) {
  size_t signature_count = 0;
  size_t signature_index;
  size_t input_count = 0;
  size_t output_count = 0;
  void *signature = NULL;
  void *input_buffers[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS] = {0};
  void *output_buffers[AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS] = {0};
  size_t created_inputs = 0;
  size_t created_outputs = 0;
  unsigned long long output_bytes = 0;
  int status;
  int ok = 0;

  if (out_output_bytes != NULL) {
    *out_output_bytes = 0;
  }
  if (environment == NULL || model == NULL || compiled_model == NULL ||
      signature_key == NULL || get_num_signatures == NULL ||
      get_signature == NULL || get_signature_key == NULL ||
      get_num_inputs == NULL || get_num_outputs == NULL ||
      get_input_tensor == NULL || get_output_tensor == NULL ||
      get_ranked_tensor_type == NULL || get_input_requirements == NULL ||
      get_output_requirements == NULL || create_buffer == NULL ||
      destroy_buffer == NULL || lock_buffer == NULL || unlock_buffer == NULL ||
      get_buffer_size == NULL || run_compiled_model == NULL) {
    snprintf(message, message_len,
             "LiteRT invocation smoke symbols are incomplete");
    return 0;
  }

  status = get_num_signatures(model, &signature_count);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT signature count failed%s%s",
             status_string == NULL ? "" : ": ",
             litert_status_message(status_string, status));
    return 0;
  }

  for (signature_index = 0; signature_index < signature_count;
       signature_index++) {
    const char *key = NULL;
    void *candidate = NULL;
    status = get_signature(model, signature_index, &candidate);
    if (status != 0 || candidate == NULL ||
        get_signature_key(candidate, &key) != 0 || key == NULL) {
      continue;
    }
    if (string_equals(key, signature_key)) {
      signature = candidate;
      break;
    }
  }
  if (signature == NULL) {
    snprintf(message, message_len, "LiteRT signature '%s' was not found",
             signature_key);
    return 0;
  }

  if (get_num_inputs(signature, &input_count) != 0 ||
      get_num_outputs(signature, &output_count) != 0) {
    snprintf(message, message_len,
             "LiteRT signature '%s' I/O count is unavailable", signature_key);
    return 0;
  }
  if (input_count > AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS ||
      output_count > AQLI_EDGE_LITERT_MAX_SIGNATURE_BUFFERS ||
      input_count == 0 || output_count == 0) {
    snprintf(message, message_len,
             "LiteRT signature '%s' has unsupported I/O count %zu/%zu",
             signature_key, input_count, output_count);
    return 0;
  }

  for (created_inputs = 0; created_inputs < input_count; created_inputs++) {
    void *tensor = NULL;
    void *requirements = NULL;
    void *buffer = NULL;
    void *locked = NULL;
    size_t bytes = 0;
    unsigned long long tensor_type_words[AQLI_EDGE_LITERT_TENSOR_TYPE_BYTES /
                                         sizeof(unsigned long long)];

    memset(tensor_type_words, 0, sizeof(tensor_type_words));
    status = get_input_tensor(signature, created_inputs, &tensor);
    if (status == 0) {
      status = get_ranked_tensor_type(tensor, tensor_type_words);
    }
    if (status == 0) {
      status = get_input_requirements(compiled_model, signature_index,
                                      created_inputs, &requirements);
    }
    if (status == 0) {
      status = create_buffer(environment, tensor_type_words, requirements,
                             &buffer);
    }
    if (status != 0 || buffer == NULL) {
      snprintf(message, message_len,
               "LiteRT input buffer creation failed for '%s'%s%s",
               signature_key, status_string == NULL ? "" : ": ",
               litert_status_message(status_string, status));
      goto cleanup;
    }
    input_buffers[created_inputs] = buffer;
    status = get_buffer_size(buffer, &bytes);
    if (status == 0) {
      status = lock_buffer(buffer, &locked, AQLI_EDGE_LITERT_LOCK_WRITE);
    }
    if (status != 0 || locked == NULL) {
      snprintf(message, message_len,
               "LiteRT input buffer lock failed for '%s'%s%s", signature_key,
               status_string == NULL ? "" : ": ",
               litert_status_message(status_string, status));
      goto cleanup;
    }
    memset(locked, 0, bytes);
    if (bytes >= sizeof(int32_t)) {
      int32_t token_id = 2;
      memcpy(locked, &token_id, sizeof(token_id));
    }
    status = unlock_buffer(buffer);
    if (status != 0) {
      snprintf(message, message_len,
               "LiteRT input buffer unlock failed for '%s'%s%s", signature_key,
               status_string == NULL ? "" : ": ",
               litert_status_message(status_string, status));
      goto cleanup;
    }
  }

  for (created_outputs = 0; created_outputs < output_count; created_outputs++) {
    void *tensor = NULL;
    void *requirements = NULL;
    void *buffer = NULL;
    unsigned long long tensor_type_words[AQLI_EDGE_LITERT_TENSOR_TYPE_BYTES /
                                         sizeof(unsigned long long)];

    memset(tensor_type_words, 0, sizeof(tensor_type_words));
    status = get_output_tensor(signature, created_outputs, &tensor);
    if (status == 0) {
      status = get_ranked_tensor_type(tensor, tensor_type_words);
    }
    if (status == 0) {
      status = get_output_requirements(compiled_model, signature_index,
                                       created_outputs, &requirements);
    }
    if (status == 0) {
      status = create_buffer(environment, tensor_type_words, requirements,
                             &buffer);
    }
    if (status != 0 || buffer == NULL) {
      snprintf(message, message_len,
               "LiteRT output buffer creation failed for '%s'%s%s",
               signature_key, status_string == NULL ? "" : ": ",
               litert_status_message(status_string, status));
      goto cleanup;
    }
    output_buffers[created_outputs] = buffer;
  }

  status = run_compiled_model(compiled_model, signature_index, input_count,
                              input_buffers, output_count, output_buffers);
  if (status != 0) {
    snprintf(message, message_len, "LiteRT signature '%s' invocation failed%s%s",
             signature_key, status_string == NULL ? "" : ": ",
             litert_status_message(status_string, status));
    goto cleanup;
  }

  {
    size_t i;
    for (i = 0; i < output_count; i++) {
      void *locked = NULL;
      size_t bytes = 0;
      status = get_buffer_size(output_buffers[i], &bytes);
      if (status == 0) {
        status = lock_buffer(output_buffers[i], &locked,
                             AQLI_EDGE_LITERT_LOCK_READ);
      }
      if (status != 0 || locked == NULL) {
        snprintf(message, message_len,
                 "LiteRT output buffer read failed for '%s'%s%s",
                 signature_key, status_string == NULL ? "" : ": ",
                 litert_status_message(status_string, status));
        goto cleanup;
      }
      output_bytes += (unsigned long long)bytes;
      status = unlock_buffer(output_buffers[i]);
      if (status != 0) {
        snprintf(message, message_len,
                 "LiteRT output buffer unlock failed for '%s'%s%s",
                 signature_key, status_string == NULL ? "" : ": ",
                 litert_status_message(status_string, status));
        goto cleanup;
      }
    }
  }

  if (out_output_bytes != NULL) {
    *out_output_bytes = output_bytes;
  }
  snprintf(message, message_len,
           "LiteRT signature '%s' invocation smoke passed (%zu output%s, "
           "%llu bytes)",
           signature_key, output_count, output_count == 1 ? "" : "s",
           output_bytes);
  ok = 1;

cleanup:
  destroy_litert_tensor_buffers(input_buffers, input_count, destroy_buffer);
  destroy_litert_tensor_buffers(output_buffers, output_count, destroy_buffer);
  return ok;
}

static int litert_compile_and_run_signature_smoke(
    const char *path, unsigned long long offset, unsigned long long bytes,
    const char *signature_key, void *environment, void *options,
    LiteRtCreateModelFromBufferFn create_model,
    LiteRtDestroyModelFn destroy_model,
    LiteRtGetStatusStringFn status_string,
    LiteRtCreateCompiledModelFn create_compiled_model,
    LiteRtDestroyCompiledModelFn destroy_compiled_model,
    LiteRtGetNumModelSignaturesFn get_num_signatures,
    LiteRtGetModelSignatureFn get_signature,
    LiteRtGetSignatureKeyFn get_signature_key,
    LiteRtGetNumSignatureInputsFn get_num_inputs,
    LiteRtGetNumSignatureOutputsFn get_num_outputs,
    LiteRtGetSignatureInputTensorByIndexFn get_input_tensor,
    LiteRtGetSignatureOutputTensorByIndexFn get_output_tensor,
    LiteRtGetRankedTensorTypeFn get_ranked_tensor_type,
    LiteRtGetCompiledModelInputBufferRequirementsFn get_input_requirements,
    LiteRtGetCompiledModelOutputBufferRequirementsFn get_output_requirements,
    LiteRtCreateManagedTensorBufferFromRequirementsFn create_buffer,
    LiteRtDestroyTensorBufferFn destroy_buffer,
    LiteRtLockTensorBufferFn lock_buffer,
    LiteRtUnlockTensorBufferFn unlock_buffer,
    LiteRtGetTensorBufferSizeFn get_buffer_size,
    LiteRtRunCompiledModelFn run_compiled_model,
    int *did_compile, unsigned long long *out_output_bytes, char *message,
    size_t message_len) {
  int fd = -1;
  size_t delta = 0;
  size_t map_len = 0;
  void *mapped = NULL;
  void *model = NULL;
  void *compiled_model = NULL;
  int status;
  int ok = 0;

  if (did_compile != NULL) {
    *did_compile = 0;
  }
  if (out_output_bytes != NULL) {
    *out_output_bytes = 0;
  }
  if (!map_model_slice(path, offset, bytes, &fd, &mapped, &map_len, &delta,
                       message, message_len)) {
    return 0;
  }

  status = create_model((const unsigned char *)mapped + delta, (size_t)bytes,
                        &model);
  if (status != 0 || model == NULL) {
    snprintf(message, message_len, "LiteRT auxiliary model load failed%s%s",
             status_string == NULL ? "" : ": ",
             litert_status_message(status_string, status));
    goto cleanup;
  }
  status = create_compiled_model(environment, model, options, &compiled_model);
  if (status != 0 || compiled_model == NULL) {
    snprintf(message, message_len,
             "LiteRT auxiliary graph compilation failed%s%s",
             status_string == NULL ? "" : ": ",
             litert_status_message(status_string, status));
    goto cleanup;
  }
  if (did_compile != NULL) {
    *did_compile = 1;
  }

  ok = litert_run_zero_input_signature_smoke(
      environment, model, compiled_model, signature_key, status_string,
      get_num_signatures, get_signature, get_signature_key, get_num_inputs,
      get_num_outputs, get_input_tensor, get_output_tensor,
      get_ranked_tensor_type, get_input_requirements, get_output_requirements,
      create_buffer, destroy_buffer, lock_buffer, unlock_buffer, get_buffer_size,
      run_compiled_model, out_output_bytes, message, message_len);

cleanup:
  if (compiled_model != NULL) {
    destroy_compiled_model(compiled_model);
  }
  if (model != NULL) {
    destroy_model(model);
  }
  unmap_model_slice(fd, mapped, map_len);
  return ok;
}

static int litert_probe_auxiliary_invocation(
    const char *path, int embedder_index, unsigned long long embedder_offset,
    unsigned long long embedder_bytes, int per_layer_index,
    unsigned long long per_layer_offset, unsigned long long per_layer_bytes,
    int *compiled_count, int *invoked_count,
    unsigned long long *out_output_bytes, char *message, size_t message_len) {
  void *library;
  LiteRtCreateModelFromBufferFn create_model;
  LiteRtDestroyModelFn destroy_model;
  LiteRtGetStatusStringFn status_string;
  LiteRtCreateEnvironmentFn create_environment;
  LiteRtDestroyEnvironmentFn destroy_environment;
  LiteRtCreateOptionsFn create_options;
  LiteRtDestroyOptionsFn destroy_options;
  LiteRtSetOptionsHardwareAcceleratorsFn set_hardware_accelerators;
  LiteRtCreateCompiledModelFn create_compiled_model;
  LiteRtDestroyCompiledModelFn destroy_compiled_model;
  LiteRtGetNumModelSignaturesFn get_num_signatures;
  LiteRtGetModelSignatureFn get_signature;
  LiteRtGetSignatureKeyFn get_signature_key;
  LiteRtGetNumSignatureInputsFn get_num_inputs;
  LiteRtGetNumSignatureOutputsFn get_num_outputs;
  LiteRtGetSignatureInputTensorByIndexFn get_input_tensor;
  LiteRtGetSignatureOutputTensorByIndexFn get_output_tensor;
  LiteRtGetRankedTensorTypeFn get_ranked_tensor_type;
  LiteRtGetCompiledModelInputBufferRequirementsFn get_input_requirements;
  LiteRtGetCompiledModelOutputBufferRequirementsFn get_output_requirements;
  LiteRtCreateManagedTensorBufferFromRequirementsFn create_buffer;
  LiteRtDestroyTensorBufferFn destroy_buffer;
  LiteRtLockTensorBufferFn lock_buffer;
  LiteRtUnlockTensorBufferFn unlock_buffer;
  LiteRtGetTensorBufferSizeFn get_buffer_size;
  LiteRtRunCompiledModelFn run_compiled_model;
  void *environment = NULL;
  void *options = NULL;
  int status;
  int compiled = 0;
  int invoked = 0;
  int segment_compiled = 0;
  unsigned long long output_bytes = 0;
  unsigned long long segment_output_bytes = 0;
  char segment_message[160] = "";

  (void)embedder_index;
  (void)per_layer_index;
  if (compiled_count != NULL) {
    *compiled_count = 0;
  }
  if (invoked_count != NULL) {
    *invoked_count = 0;
  }
  if (out_output_bytes != NULL) {
    *out_output_bytes = 0;
  }
  if (embedder_index < 0 || per_layer_index < 0) {
    snprintf(message, message_len,
             "LiteRT raw embedder/per-layer segments were not both detected");
    return 0;
  }

  library = open_litert_library();
  if (library == NULL) {
    write_litert_loader_message(message, message_len);
    return 0;
  }

  create_model = (LiteRtCreateModelFromBufferFn)dlsym(
      library, "LiteRtCreateModelFromBuffer");
  destroy_model = (LiteRtDestroyModelFn)dlsym(library, "LiteRtDestroyModel");
  status_string =
      (LiteRtGetStatusStringFn)dlsym(library, "LiteRtGetStatusString");
  create_environment =
      (LiteRtCreateEnvironmentFn)dlsym(library, "LiteRtCreateEnvironment");
  destroy_environment =
      (LiteRtDestroyEnvironmentFn)dlsym(library, "LiteRtDestroyEnvironment");
  create_options = (LiteRtCreateOptionsFn)dlsym(library, "LiteRtCreateOptions");
  destroy_options =
      (LiteRtDestroyOptionsFn)dlsym(library, "LiteRtDestroyOptions");
  set_hardware_accelerators = (LiteRtSetOptionsHardwareAcceleratorsFn)dlsym(
      library, "LiteRtSetOptionsHardwareAccelerators");
  create_compiled_model = (LiteRtCreateCompiledModelFn)dlsym(
      library, "LiteRtCreateCompiledModel");
  destroy_compiled_model = (LiteRtDestroyCompiledModelFn)dlsym(
      library, "LiteRtDestroyCompiledModel");
  get_num_signatures = (LiteRtGetNumModelSignaturesFn)dlsym(
      library, "LiteRtGetNumModelSignatures");
  get_signature =
      (LiteRtGetModelSignatureFn)dlsym(library, "LiteRtGetModelSignature");
  get_signature_key =
      (LiteRtGetSignatureKeyFn)dlsym(library, "LiteRtGetSignatureKey");
  get_num_inputs = (LiteRtGetNumSignatureInputsFn)dlsym(
      library, "LiteRtGetNumSignatureInputs");
  get_num_outputs = (LiteRtGetNumSignatureOutputsFn)dlsym(
      library, "LiteRtGetNumSignatureOutputs");
  get_input_tensor = (LiteRtGetSignatureInputTensorByIndexFn)dlsym(
      library, "LiteRtGetSignatureInputTensorByIndex");
  get_output_tensor = (LiteRtGetSignatureOutputTensorByIndexFn)dlsym(
      library, "LiteRtGetSignatureOutputTensorByIndex");
  get_ranked_tensor_type =
      (LiteRtGetRankedTensorTypeFn)dlsym(library, "LiteRtGetRankedTensorType");
  get_input_requirements = (LiteRtGetCompiledModelInputBufferRequirementsFn)
      dlsym(library, "LiteRtGetCompiledModelInputBufferRequirements");
  get_output_requirements = (LiteRtGetCompiledModelOutputBufferRequirementsFn)
      dlsym(library, "LiteRtGetCompiledModelOutputBufferRequirements");
  create_buffer = (LiteRtCreateManagedTensorBufferFromRequirementsFn)dlsym(
      library, "LiteRtCreateManagedTensorBufferFromRequirements");
  destroy_buffer =
      (LiteRtDestroyTensorBufferFn)dlsym(library, "LiteRtDestroyTensorBuffer");
  lock_buffer =
      (LiteRtLockTensorBufferFn)dlsym(library, "LiteRtLockTensorBuffer");
  unlock_buffer =
      (LiteRtUnlockTensorBufferFn)dlsym(library, "LiteRtUnlockTensorBuffer");
  get_buffer_size =
      (LiteRtGetTensorBufferSizeFn)dlsym(library, "LiteRtGetTensorBufferSize");
  run_compiled_model =
      (LiteRtRunCompiledModelFn)dlsym(library, "LiteRtRunCompiledModel");

  if (create_model == NULL || destroy_model == NULL ||
      create_environment == NULL || destroy_environment == NULL ||
      create_options == NULL || destroy_options == NULL ||
      set_hardware_accelerators == NULL || create_compiled_model == NULL ||
      destroy_compiled_model == NULL || get_num_signatures == NULL ||
      get_signature == NULL || get_signature_key == NULL ||
      get_num_inputs == NULL || get_num_outputs == NULL ||
      get_input_tensor == NULL || get_output_tensor == NULL ||
      get_ranked_tensor_type == NULL || get_input_requirements == NULL ||
      get_output_requirements == NULL || create_buffer == NULL ||
      destroy_buffer == NULL || lock_buffer == NULL || unlock_buffer == NULL ||
      get_buffer_size == NULL || run_compiled_model == NULL) {
    snprintf(message, message_len,
             "LiteRT C API symbols required for auxiliary invocation are "
             "missing");
    dlclose(library);
    return 0;
  }

  status = create_environment(0, NULL, &environment);
  if (status != 0 || environment == NULL) {
    snprintf(message, message_len, "LiteRT environment creation failed%s%s",
             status_string == NULL ? "" : ": ",
             litert_status_message(status_string, status));
    dlclose(library);
    return 0;
  }
  status = create_options(&options);
  if (status == 0) {
    status = set_hardware_accelerators(options, 1);
  }
  if (status != 0 || options == NULL) {
    snprintf(message, message_len, "LiteRT options creation failed%s%s",
             status_string == NULL ? "" : ": ",
             litert_status_message(status_string, status));
    destroy_environment(environment);
    dlclose(library);
    return 0;
  }

  segment_compiled = 0;
  if (litert_compile_and_run_signature_smoke(
          path, embedder_offset, embedder_bytes, "embedder", environment,
          options, create_model, destroy_model, status_string,
          create_compiled_model, destroy_compiled_model, get_num_signatures,
          get_signature, get_signature_key, get_num_inputs, get_num_outputs,
          get_input_tensor, get_output_tensor, get_ranked_tensor_type,
          get_input_requirements, get_output_requirements, create_buffer,
          destroy_buffer, lock_buffer, unlock_buffer, get_buffer_size,
          run_compiled_model, &segment_compiled, &segment_output_bytes,
          segment_message, sizeof(segment_message))) {
    invoked++;
    output_bytes += segment_output_bytes;
  }
  compiled += segment_compiled;
  if (invoked < 1) {
    snprintf(message, message_len, "embedder: %s", segment_message);
    destroy_options(options);
    destroy_environment(environment);
    dlclose(library);
    if (compiled_count != NULL) {
      *compiled_count = compiled;
    }
    return 0;
  }

  segment_compiled = 0;
  segment_output_bytes = 0;
  if (litert_compile_and_run_signature_smoke(
          path, per_layer_offset, per_layer_bytes, "per_layer_embedder",
          environment, options, create_model, destroy_model, status_string,
          create_compiled_model, destroy_compiled_model, get_num_signatures,
          get_signature, get_signature_key, get_num_inputs, get_num_outputs,
          get_input_tensor, get_output_tensor, get_ranked_tensor_type,
          get_input_requirements, get_output_requirements, create_buffer,
          destroy_buffer, lock_buffer, unlock_buffer, get_buffer_size,
          run_compiled_model, &segment_compiled, &segment_output_bytes,
          segment_message, sizeof(segment_message))) {
    invoked++;
    output_bytes += segment_output_bytes;
  }
  compiled += segment_compiled;

  if (compiled_count != NULL) {
    *compiled_count = compiled;
  }
  if (invoked_count != NULL) {
    *invoked_count = invoked;
  }
  if (out_output_bytes != NULL) {
    *out_output_bytes = output_bytes;
  }

  if (invoked == 2) {
    snprintf(message, message_len,
             "LiteRT raw embedder/per-layer invocation smoke passed "
             "(compiled=%d, invoked=%d, outputBytes=%llu)",
             compiled, invoked, output_bytes);
  } else {
    snprintf(message, message_len, "per-layer: %s", segment_message);
  }

  destroy_options(options);
  destroy_environment(environment);
  dlclose(library);
  return invoked == 2;
}

static int litert_probe_decode_invocation(
    const char *path, int embedder_index, unsigned long long embedder_offset,
    unsigned long long embedder_bytes, int per_layer_index,
    unsigned long long per_layer_offset, unsigned long long per_layer_bytes,
    int decode_index, unsigned long long decode_offset,
    unsigned long long decode_bytes, int *compiled_count, int *invoked_count,
    unsigned long long *out_output_bytes, unsigned long long *out_logits_bytes,
    int32_t seed_token_id, const int32_t *seed_token_ids,
    size_t seed_token_count, int generation_token_count,
    const int32_t *stop_token_ids, size_t stop_token_count,
    int *out_generation_stopped, int *out_generation_stop_token_id,
    unsigned long long *out_elapsed_millis,
    unsigned long long *out_setup_millis,
    unsigned long long *out_loop_millis,
    int *out_generated_token_count, char *out_generated_token_ids,
    size_t out_generated_token_ids_len, int *out_greedy_token_id,
    char *out_top_token_ids, size_t out_top_token_ids_len,
    char *out_top_logits, size_t out_top_logits_len, char *message,
    size_t message_len) {
  AqliEdgeLiteRtInvocationApi api;
  AqliEdgeLiteRtCompiledSlice embedder_slice;
  AqliEdgeLiteRtCompiledSlice per_layer_slice;
  AqliEdgeLiteRtCompiledSlice decode_slice;
  AqliEdgeLiteRtSignatureBuffers embedder_buffers;
  AqliEdgeLiteRtSignatureBuffers per_layer_buffers;
  AqliEdgeLiteRtSignatureBuffers decode_buffers;
  AqliEdgeLiteRtKvCacheBindings decode_kv_bindings;
  void *environment = NULL;
  void *options = NULL;
  size_t logits_byte_count = 0;
  unsigned long long total_output_bytes = 0;
  unsigned long long start_millis = 0;
  unsigned long long loop_start_millis = 0;
  unsigned long long elapsed_millis = 0;
  unsigned long long setup_millis = 0;
  unsigned long long loop_millis = 0;
  int compiled = 0;
  int invoked = 0;
  int kv_copy_count = 0;
  int last_token_id = seed_token_id;
  int next_generated_token_id = -1;
  int generated_token_count = 0;
  int generation_stopped = 0;
  int generation_stop_token_id = -1;
  int status;
  int ok = 0;
  int embedder_token_input_index = -1;
  int embedder_embeddings_output_index = -1;
  int per_layer_token_input_index = -1;
  int per_layer_embeddings_output_index = -1;
  int decode_embeddings_input_index = -1;
  int decode_per_layer_embeddings_input_index = -1;
  int decode_input_pos_index = -1;
  int decode_mask_input_index = -1;
  int decode_logits_output_index = -1;
  size_t i;
  size_t seed_step_count;
  size_t total_step_count;
  size_t step;

  memset(&api, 0, sizeof(api));
  memset(&embedder_slice, 0, sizeof(embedder_slice));
  memset(&per_layer_slice, 0, sizeof(per_layer_slice));
  memset(&decode_slice, 0, sizeof(decode_slice));
  memset(&embedder_buffers, 0, sizeof(embedder_buffers));
  memset(&per_layer_buffers, 0, sizeof(per_layer_buffers));
  memset(&decode_buffers, 0, sizeof(decode_buffers));
  memset(&decode_kv_bindings, 0, sizeof(decode_kv_bindings));
  embedder_slice.fd = -1;
  per_layer_slice.fd = -1;
  decode_slice.fd = -1;

  if (compiled_count != NULL) {
    *compiled_count = 0;
  }
  if (invoked_count != NULL) {
    *invoked_count = 0;
  }
  if (out_output_bytes != NULL) {
    *out_output_bytes = 0;
  }
  if (out_logits_bytes != NULL) {
    *out_logits_bytes = 0;
  }
  if (out_elapsed_millis != NULL) {
    *out_elapsed_millis = 0;
  }
  if (out_setup_millis != NULL) {
    *out_setup_millis = 0;
  }
  if (out_loop_millis != NULL) {
    *out_loop_millis = 0;
  }
  if (out_generation_stopped != NULL) {
    *out_generation_stopped = 0;
  }
  if (out_generation_stop_token_id != NULL) {
    *out_generation_stop_token_id = -1;
  }
  if (out_generated_token_count != NULL) {
    *out_generated_token_count = 0;
  }
  if (out_generated_token_ids != NULL && out_generated_token_ids_len > 0) {
    out_generated_token_ids[0] = '\0';
  }
  if (out_greedy_token_id != NULL) {
    *out_greedy_token_id = -1;
  }
  if (out_top_token_ids != NULL && out_top_token_ids_len > 0) {
    out_top_token_ids[0] = '\0';
  }
  if (out_top_logits != NULL && out_top_logits_len > 0) {
    out_top_logits[0] = '\0';
  }
  if (embedder_index < 0 || per_layer_index < 0 || decode_index < 0) {
    snprintf(message, message_len,
             "LiteRT raw embedder/per-layer/decode segments were not detected");
    return 0;
  }
  if (!load_litert_invocation_api(&api, message, message_len)) {
    return 0;
  }
  start_millis = monotonic_millis();

  status = api.create_environment(0, NULL, &environment);
  if (status != 0 || environment == NULL) {
    snprintf(message, message_len, "LiteRT environment creation failed%s%s",
             api.status_string == NULL ? "" : ": ",
             litert_status_message(api.status_string, status));
    goto cleanup;
  }
  status = api.create_options(&options);
  if (status == 0) {
    status = api.set_hardware_accelerators(options, 1);
  }
  if (status != 0 || options == NULL) {
    snprintf(message, message_len, "LiteRT options creation failed%s%s",
             api.status_string == NULL ? "" : ": ",
             litert_status_message(api.status_string, status));
    goto cleanup;
  }

  if (!open_litert_compiled_slice(&api, path, embedder_offset, embedder_bytes,
                                  environment, options, &embedder_slice,
                                  message, message_len)) {
    goto cleanup;
  }
  compiled++;
  if (!open_litert_compiled_slice(&api, path, per_layer_offset,
                                  per_layer_bytes, environment, options,
                                  &per_layer_slice, message, message_len)) {
    goto cleanup;
  }
  compiled++;
  if (!open_litert_compiled_slice(&api, path, decode_offset, decode_bytes,
                                  environment, options, &decode_slice, message,
                                  message_len)) {
    goto cleanup;
  }
  compiled++;

  if (!create_litert_signature_buffers(
          &api, environment, embedder_slice.compiled_model,
          embedder_slice.model, "embedder", &embedder_buffers, message,
          message_len)) {
    goto cleanup;
  }
  if (!create_litert_signature_buffers(
          &api, environment, per_layer_slice.compiled_model,
          per_layer_slice.model, "per_layer_embedder", &per_layer_buffers,
          message, message_len)) {
    goto cleanup;
  }
  if (!create_litert_signature_buffers(
          &api, environment, decode_slice.compiled_model, decode_slice.model,
          "decode", &decode_buffers, message, message_len)) {
    goto cleanup;
  }
  if (embedder_buffers.input_count <= 0 || per_layer_buffers.input_count <= 0) {
    snprintf(message, message_len,
             "LiteRT embedder token inputs were not available");
    goto cleanup;
  }
  embedder_token_input_index = 0;
  per_layer_token_input_index = 0;
  embedder_embeddings_output_index = find_litert_buffer_name_index(
      embedder_buffers.output_names, embedder_buffers.output_count, "embeddings");
  per_layer_embeddings_output_index =
      find_litert_buffer_name_index(per_layer_buffers.output_names,
                                    per_layer_buffers.output_count,
                                    "embeddings");
  decode_embeddings_input_index = find_litert_buffer_name_index(
      decode_buffers.input_names, decode_buffers.input_count, "embeddings");
  decode_per_layer_embeddings_input_index =
      find_litert_buffer_name_index(decode_buffers.input_names,
                                    decode_buffers.input_count,
                                    "per_layer_embeddings");
  decode_input_pos_index = find_litert_buffer_name_index(
      decode_buffers.input_names, decode_buffers.input_count, "input_pos");
  decode_mask_input_index = find_litert_buffer_name_index(
      decode_buffers.input_names, decode_buffers.input_count, "mask");
  decode_logits_output_index = find_litert_buffer_name_index(
      decode_buffers.output_names, decode_buffers.output_count, "logits");
  if (embedder_embeddings_output_index < 0 ||
      per_layer_embeddings_output_index < 0 ||
      decode_embeddings_input_index < 0 ||
      decode_per_layer_embeddings_input_index < 0 ||
      decode_input_pos_index < 0 || decode_logits_output_index < 0) {
    snprintf(message, message_len,
             "LiteRT decode hot-path buffers were not all available");
    goto cleanup;
  }
  collect_litert_kv_cache_bindings(&decode_buffers, &decode_kv_bindings);
  loop_start_millis = monotonic_millis();
  if (start_millis > 0 && loop_start_millis >= start_millis) {
    setup_millis = loop_start_millis - start_millis;
  }

  seed_step_count =
      seed_token_ids != NULL && seed_token_count > 0 ? seed_token_count : 1;
  if (generation_token_count < 0) {
    generation_token_count = 0;
  }
  total_step_count = seed_step_count + (size_t)generation_token_count;
  for (step = 0; step < total_step_count; step++) {
    int32_t token_id;
    int step_greedy_token_id = -1;
    char step_top_token_ids[256] = "";
    char step_top_logits[512] = "";
    int step_kv_copied = 0;

    if (step < seed_step_count) {
      token_id = seed_token_ids != NULL && seed_token_count > 0
                     ? seed_token_ids[step]
                     : seed_token_id;
    } else {
      char part[48];

      if (next_generated_token_id < 0) {
        break;
      }
      token_id = next_generated_token_id;
      if (out_generated_token_ids != NULL &&
          out_generated_token_ids_len > 0) {
        snprintf(part, sizeof(part), "%s%d",
                 out_generated_token_ids[0] == '\0' ? "" : ",", token_id);
        append_text(out_generated_token_ids, out_generated_token_ids_len, part);
      }

      generated_token_count++;
      if (generated_token_id_is_stop(token_id, stop_token_ids, stop_token_count)) {
        generation_stopped = 1;
        generation_stop_token_id = token_id;
        last_token_id = token_id;

        break;
      }
    }

    logits_byte_count = 0;

    if (!write_litert_input_i32_at(
            &api, &embedder_buffers, embedder_token_input_index,
            embedder_buffers.input_names[embedder_token_input_index], token_id,
            message, message_len) ||
        !run_litert_signature_buffers(&api, embedder_slice.compiled_model,
                                       &embedder_buffers, "embedder", message,
                                      message_len)) {
      goto cleanup;
    }
    invoked++;

    if (!write_litert_input_i32_at(
            &api, &per_layer_buffers, per_layer_token_input_index,
            per_layer_buffers.input_names[per_layer_token_input_index],
            token_id, message, message_len) ||
        !run_litert_signature_buffers(&api, per_layer_slice.compiled_model,
                                      &per_layer_buffers, "per_layer_embedder",
                                      message, message_len)) {
      goto cleanup;
    }
    invoked++;

    if ((step == 0 &&
         !zero_litert_decode_inputs(&api, &decode_buffers, message,
                                    message_len)) ||
        !copy_litert_output_to_input_by_index(
            &api, &embedder_buffers, embedder_embeddings_output_index,
            "embeddings", &decode_buffers, decode_embeddings_input_index,
            "embeddings", message, message_len) ||
        !copy_litert_output_to_input_by_index(
            &api, &per_layer_buffers, per_layer_embeddings_output_index,
            "embeddings", &decode_buffers,
            decode_per_layer_embeddings_input_index, "per_layer_embeddings",
            message, message_len) ||
        !write_litert_input_i32_at(&api, &decode_buffers,
                                   decode_input_pos_index, "input_pos",
                                   (int32_t)step, message, message_len) ||
        (step == 0 &&
         !seed_litert_decode_mask_at(&api, &decode_buffers,
                                     decode_mask_input_index, message,
                                     message_len)) ||
        !run_litert_signature_buffers(&api, decode_slice.compiled_model,
                                      &decode_buffers, "decode", message,
                                      message_len) ||
        !summarize_litert_output_float32_logits_at(
            &api, &decode_buffers, decode_logits_output_index, "logits",
            &logits_byte_count,
            &step_greedy_token_id, step_top_token_ids, sizeof(step_top_token_ids),
            step_top_logits, sizeof(step_top_logits), message, message_len)) {
      goto cleanup;
    }
    invoked++;
    if (!carry_litert_kv_cache_outputs_by_bindings(
            &api, &decode_buffers, &decode_kv_bindings, &step_kv_copied,
            message, message_len)) {
      goto cleanup;
    }
    kv_copy_count = step_kv_copied;
    last_token_id = token_id;
    next_generated_token_id = step_greedy_token_id;
    if (out_greedy_token_id != NULL) {
      *out_greedy_token_id = step_greedy_token_id;
    }
    if (out_top_token_ids != NULL && out_top_token_ids_len > 0) {
      snprintf(out_top_token_ids, out_top_token_ids_len, "%s",
               step_top_token_ids);
    }
    if (out_top_logits != NULL && out_top_logits_len > 0) {
      snprintf(out_top_logits, out_top_logits_len, "%s", step_top_logits);
    }
  }

  if (logits_byte_count == 0) {
    snprintf(message, message_len, "LiteRT decode did not produce logits");
    goto cleanup;
  }

  if (start_millis > 0) {
    const unsigned long long end_millis = monotonic_millis();
    if (end_millis >= start_millis) {
      elapsed_millis = end_millis - start_millis;
    }
    if (loop_start_millis > 0 && end_millis >= loop_start_millis) {
      loop_millis = end_millis - loop_start_millis;
    }
  }

  for (i = 0; i < decode_buffers.output_count; i++) {
    size_t output_size = decode_buffers.output_buffer_sizes[i];
    if (output_size == 0 && decode_buffers.output_buffers[i] != NULL) {
      status = api.get_buffer_size(decode_buffers.output_buffers[i], &output_size);
    } else {
      status = 0;
    }
    if (status == 0 && output_size > 0) {
      total_output_bytes += (unsigned long long)output_size;
    }
  }

  if (compiled_count != NULL) {
    *compiled_count = compiled;
  }
  if (invoked_count != NULL) {
    *invoked_count = invoked;
  }
  if (out_output_bytes != NULL) {
    *out_output_bytes = total_output_bytes;
  }
  if (out_logits_bytes != NULL) {
    *out_logits_bytes = (unsigned long long)logits_byte_count;
  }
  if (out_elapsed_millis != NULL) {
    *out_elapsed_millis = elapsed_millis;
  }
  if (out_setup_millis != NULL) {
    *out_setup_millis = setup_millis;
  }
  if (out_loop_millis != NULL) {
    *out_loop_millis = loop_millis;
  }
  if (out_generation_stopped != NULL) {
    *out_generation_stopped = generation_stopped;
  }
  if (out_generation_stop_token_id != NULL) {
    *out_generation_stop_token_id = generation_stop_token_id;
  }
  if (out_generated_token_count != NULL) {
    *out_generated_token_count = generated_token_count;
  }
  if (out_greedy_token_id != NULL && *out_greedy_token_id >= 0) {
    snprintf(message, message_len,
             "LiteRT raw decode smoke passed (compiled=%d, "
             "invoked=%d, seedSteps=%zu, generated=%d, lastToken=%d, "
             "stopped=%s, stopToken=%d, kvCopied=%d, "
             "elapsedMs=%llu, setupMs=%llu, loopMs=%llu, "
             "logitsBytes=%zu, outputBytes=%llu, "
             "greedyToken=%d, "
             "topTokens=%s)",
             compiled, invoked, seed_step_count, generated_token_count,
             last_token_id, generation_stopped ? "true" : "false",
             generation_stop_token_id, kv_copy_count, elapsed_millis,
             setup_millis, loop_millis, logits_byte_count, total_output_bytes,
             *out_greedy_token_id, out_top_token_ids == NULL ? ""
                                                              : out_top_token_ids);
  } else {
    snprintf(message, message_len,
             "LiteRT raw decode smoke passed (compiled=%d, "
             "invoked=%d, seedSteps=%zu, generated=%d, lastToken=%d, "
             "stopped=%s, stopToken=%d, kvCopied=%d, "
             "elapsedMs=%llu, setupMs=%llu, loopMs=%llu, "
             "logitsBytes=%zu, outputBytes=%llu)",
             compiled, invoked, seed_step_count, generated_token_count,
             last_token_id, generation_stopped ? "true" : "false",
             generation_stop_token_id, kv_copy_count, elapsed_millis,
             setup_millis, loop_millis, logits_byte_count, total_output_bytes);
  }
  ok = 1;

cleanup:
  if (compiled_count != NULL) {
    *compiled_count = compiled;
  }
  if (invoked_count != NULL) {
    *invoked_count = invoked;
  }
  close_litert_signature_buffers(&api, &decode_buffers);
  close_litert_signature_buffers(&api, &per_layer_buffers);
  close_litert_signature_buffers(&api, &embedder_buffers);
  close_litert_compiled_slice(&api, &decode_slice);
  close_litert_compiled_slice(&api, &per_layer_slice);
  close_litert_compiled_slice(&api, &embedder_slice);
  if (options != NULL) {
    api.destroy_options(options);
  }
  if (environment != NULL) {
    api.destroy_environment(environment);
  }
  close_litert_invocation_api(&api);
  return ok;
}

static int litert_can_open_buffer_model(
    const char *path, unsigned long long offset, unsigned long long bytes,
    char *message, size_t message_len, int *signature_count,
    char *signature_keys, size_t signature_keys_len) {
  void *library;
  LiteRtCreateModelFromBufferFn create_model;
  LiteRtDestroyModelFn destroy_model;
  LiteRtGetStatusStringFn status_string;
  LiteRtGetNumModelSignaturesFn get_num_signatures;
  LiteRtGetModelSignatureFn get_signature;
  LiteRtGetSignatureKeyFn get_signature_key;
  int fd;
  size_t delta;
  size_t map_len;
  void *mapped;
  void *model = NULL;
  int status;

  if (signature_count != NULL) {
    *signature_count = 0;
  }
  if (signature_keys != NULL && signature_keys_len > 0) {
    signature_keys[0] = '\0';
  }
  library = open_litert_library();
  if (library == NULL) {
    write_litert_loader_message(message, message_len);
    return 0;
  }

  create_model = (LiteRtCreateModelFromBufferFn)dlsym(
      library, "LiteRtCreateModelFromBuffer");
  destroy_model = (LiteRtDestroyModelFn)dlsym(library, "LiteRtDestroyModel");
  status_string =
      (LiteRtGetStatusStringFn)dlsym(library, "LiteRtGetStatusString");
  get_num_signatures = (LiteRtGetNumModelSignaturesFn)dlsym(
      library, "LiteRtGetNumModelSignatures");
  get_signature =
      (LiteRtGetModelSignatureFn)dlsym(library, "LiteRtGetModelSignature");
  get_signature_key =
      (LiteRtGetSignatureKeyFn)dlsym(library, "LiteRtGetSignatureKey");
  if (create_model == NULL || destroy_model == NULL) {
    snprintf(message, message_len,
             "LiteRT C API symbols required for buffer loading are missing");
    dlclose(library);
    return 0;
  }

  if (!map_model_slice(path, offset, bytes, &fd, &mapped, &map_len, &delta,
                       message, message_len)) {
    dlclose(library);
    return 0;
  }

  status = create_model((const char *)mapped + delta, (size_t)bytes, &model);
  if (status == 0 && model != NULL) {
    collect_litert_signature_summary(
        model, get_num_signatures, get_signature, get_signature_key,
        signature_count, signature_keys, signature_keys_len);
    destroy_model(model);
    snprintf(message, message_len, "LiteRT C API opened embedded segment");
    unmap_model_slice(fd, mapped, map_len);
    dlclose(library);
    return 1;
  }

  snprintf(message, message_len, "LiteRT C API rejected embedded segment%s%s",
           status_string == NULL ? "" : ": ",
           status_string == NULL || status_string(status) == NULL
               ? ""
               : status_string(status));
  unmap_model_slice(fd, mapped, map_len);
  dlclose(library);
  return 0;
}

static int litert_can_compile_buffer_model(const char *path,
                                           unsigned long long offset,
                                           unsigned long long bytes,
                                           char *message, size_t message_len,
                                           int *fully_accelerated,
                                           AqliEdgeModelInspection
                                               *inspection) {
  void *library;
  LiteRtCreateModelFromBufferFn create_model;
  LiteRtDestroyModelFn destroy_model;
  LiteRtGetStatusStringFn status_string;
  LiteRtCreateEnvironmentFn create_environment;
  LiteRtDestroyEnvironmentFn destroy_environment;
  LiteRtCreateOptionsFn create_options;
  LiteRtDestroyOptionsFn destroy_options;
  LiteRtSetOptionsHardwareAcceleratorsFn set_accelerators;
  LiteRtCreateCompiledModelFn create_compiled_model;
  LiteRtDestroyCompiledModelFn destroy_compiled_model;
  LiteRtCompiledModelIsFullyAcceleratedFn is_fully_accelerated;
  LiteRtGetNumModelSignaturesFn get_num_signatures;
  LiteRtGetModelSignatureFn get_signature;
  LiteRtGetSignatureKeyFn get_signature_key;
  LiteRtGetNumSignatureInputsFn get_num_inputs;
  LiteRtGetNumSignatureOutputsFn get_num_outputs;
  LiteRtGetSignatureInputNameFn get_input_name;
  LiteRtGetSignatureOutputNameFn get_output_name;
  LiteRtGetCompiledModelInputBufferRequirementsFn get_input_requirements;
  LiteRtGetCompiledModelOutputBufferRequirementsFn get_output_requirements;
  LiteRtGetTensorBufferRequirementsBufferSizeFn get_requirement_size;
  LiteRtDestroyTensorBufferRequirementsFn destroy_requirements;
  int fd;
  size_t delta;
  size_t map_len;
  void *mapped;
  void *environment = NULL;
  void *options = NULL;
  void *model = NULL;
  void *compiled_model = NULL;
  int status;
  int accelerated = 0;

  if (fully_accelerated != NULL) {
    *fully_accelerated = 0;
  }

  library = open_litert_library();
  if (library == NULL) {
    write_litert_loader_message(message, message_len);
    return 0;
  }

  create_model = (LiteRtCreateModelFromBufferFn)dlsym(
      library, "LiteRtCreateModelFromBuffer");
  destroy_model = (LiteRtDestroyModelFn)dlsym(library, "LiteRtDestroyModel");
  status_string =
      (LiteRtGetStatusStringFn)dlsym(library, "LiteRtGetStatusString");
  create_environment =
      (LiteRtCreateEnvironmentFn)dlsym(library, "LiteRtCreateEnvironment");
  destroy_environment =
      (LiteRtDestroyEnvironmentFn)dlsym(library, "LiteRtDestroyEnvironment");
  create_options = (LiteRtCreateOptionsFn)dlsym(library, "LiteRtCreateOptions");
  destroy_options =
      (LiteRtDestroyOptionsFn)dlsym(library, "LiteRtDestroyOptions");
  set_accelerators = (LiteRtSetOptionsHardwareAcceleratorsFn)dlsym(
      library, "LiteRtSetOptionsHardwareAccelerators");
  create_compiled_model = (LiteRtCreateCompiledModelFn)dlsym(
      library, "LiteRtCreateCompiledModel");
  destroy_compiled_model = (LiteRtDestroyCompiledModelFn)dlsym(
      library, "LiteRtDestroyCompiledModel");
  is_fully_accelerated = (LiteRtCompiledModelIsFullyAcceleratedFn)dlsym(
      library, "LiteRtCompiledModelIsFullyAccelerated");
  get_num_signatures = (LiteRtGetNumModelSignaturesFn)dlsym(
      library, "LiteRtGetNumModelSignatures");
  get_signature =
      (LiteRtGetModelSignatureFn)dlsym(library, "LiteRtGetModelSignature");
  get_signature_key =
      (LiteRtGetSignatureKeyFn)dlsym(library, "LiteRtGetSignatureKey");
  get_num_inputs = (LiteRtGetNumSignatureInputsFn)dlsym(
      library, "LiteRtGetNumSignatureInputs");
  get_num_outputs = (LiteRtGetNumSignatureOutputsFn)dlsym(
      library, "LiteRtGetNumSignatureOutputs");
  get_input_name = (LiteRtGetSignatureInputNameFn)dlsym(
      library, "LiteRtGetSignatureInputName");
  get_output_name = (LiteRtGetSignatureOutputNameFn)dlsym(
      library, "LiteRtGetSignatureOutputName");
  get_input_requirements = (LiteRtGetCompiledModelInputBufferRequirementsFn)
      dlsym(library, "LiteRtGetCompiledModelInputBufferRequirements");
  get_output_requirements = (LiteRtGetCompiledModelOutputBufferRequirementsFn)
      dlsym(library, "LiteRtGetCompiledModelOutputBufferRequirements");
  get_requirement_size = (LiteRtGetTensorBufferRequirementsBufferSizeFn)dlsym(
      library, "LiteRtGetTensorBufferRequirementsBufferSize");
  destroy_requirements = (LiteRtDestroyTensorBufferRequirementsFn)dlsym(
      library, "LiteRtDestroyTensorBufferRequirements");

  if (create_model == NULL || destroy_model == NULL ||
      create_environment == NULL || destroy_environment == NULL ||
      create_compiled_model == NULL || destroy_compiled_model == NULL) {
    snprintf(message, message_len,
             "LiteRT C API symbols required for graph compilation are missing");
    dlclose(library);
    return 0;
  }

  if (!map_model_slice(path, offset, bytes, &fd, &mapped, &map_len, &delta,
                       message, message_len)) {
    dlclose(library);
    return 0;
  }

  status = create_environment(0, NULL, &environment);
  if (status != 0 || environment == NULL) {
    snprintf(message, message_len, "LiteRT environment creation failed%s%s",
             status_string == NULL ? "" : ": ",
             status_string == NULL || status_string(status) == NULL
                 ? ""
                 : status_string(status));
    unmap_model_slice(fd, mapped, map_len);
    dlclose(library);
    return 0;
  }

  if (create_options != NULL && destroy_options != NULL &&
      create_options(&options) == 0 && options != NULL &&
      set_accelerators != NULL) {
    (void)set_accelerators(options, 1);
  }

  status = create_model((const char *)mapped + delta, (size_t)bytes, &model);
  if (status != 0 || model == NULL) {
    snprintf(message, message_len, "LiteRT model load before compile failed%s%s",
             status_string == NULL ? "" : ": ",
             status_string == NULL || status_string(status) == NULL
                 ? ""
                 : status_string(status));
    if (options != NULL && destroy_options != NULL) {
      destroy_options(options);
    }
    destroy_environment(environment);
    unmap_model_slice(fd, mapped, map_len);
    dlclose(library);
    return 0;
  }

  status = create_compiled_model(environment, model, options, &compiled_model);
  if (status == 0 && compiled_model != NULL) {
    if (is_fully_accelerated != NULL &&
        is_fully_accelerated(compiled_model, &accelerated) != 0) {
      accelerated = 0;
    }
    if (fully_accelerated != NULL) {
      *fully_accelerated = accelerated != 0;
    }
    collect_litert_compiled_io_summary(
        model, compiled_model, get_num_signatures, get_signature,
        get_signature_key, get_num_inputs, get_num_outputs, get_input_name,
        get_output_name, get_input_requirements, get_output_requirements,
        get_requirement_size, destroy_requirements, inspection);
    snprintf(message, message_len, "LiteRT C API compiled embedded graph%s",
             accelerated != 0 ? " (fully accelerated)" : "");
    destroy_compiled_model(compiled_model);
    destroy_model(model);
    if (options != NULL && destroy_options != NULL) {
      destroy_options(options);
    }
    destroy_environment(environment);
    unmap_model_slice(fd, mapped, map_len);
    dlclose(library);
    return 1;
  }

  snprintf(message, message_len, "LiteRT C API rejected graph compilation%s%s",
           status_string == NULL ? "" : ": ",
           status_string == NULL || status_string(status) == NULL
               ? ""
               : status_string(status));
  destroy_model(model);
  if (options != NULL && destroy_options != NULL) {
    destroy_options(options);
  }
  destroy_environment(environment);
  unmap_model_slice(fd, mapped, map_len);
  dlclose(library);
  return 0;
}

static int litert_can_open_standalone_model(const char *path, char *message,
                                            size_t message_len) {
  void *library;
  LiteRtCreateModelFromFileFn create_model;
  LiteRtDestroyModelFn destroy_model;
  LiteRtGetStatusStringFn status_string;
  void *model = NULL;
  int status;

  library = open_litert_library();
  if (library == NULL) {
    write_litert_loader_message(message, message_len);
    return 0;
  }

  create_model =
      (LiteRtCreateModelFromFileFn)dlsym(library, "LiteRtCreateModelFromFile");
  destroy_model = (LiteRtDestroyModelFn)dlsym(library, "LiteRtDestroyModel");
  status_string =
      (LiteRtGetStatusStringFn)dlsym(library, "LiteRtGetStatusString");
  if (create_model == NULL || destroy_model == NULL) {
    snprintf(message, message_len,
             "LiteRT C API symbols required for model loading are missing");
    dlclose(library);
    return 0;
  }

  status = create_model(path, &model);
  if (status == 0 && model != NULL) {
    destroy_model(model);
    snprintf(message, message_len, "LiteRT C API opened model successfully");
    dlclose(library);
    return 1;
  }

  snprintf(message, message_len, "LiteRT C API rejected model%s%s",
           status_string == NULL ? "" : ": ",
           status_string == NULL || status_string(status) == NULL
               ? ""
               : status_string(status));
  dlclose(library);
  return 0;
}
#endif

static void inspect_model_file(const char *format, const char *model_path,
                               AqliEdgeModelInspection *inspection) {
#if !defined(_WIN32)
  struct stat stat_buffer;
  long long modified_at;

  memset(inspection, 0, sizeof(*inspection));
  inspection->loadable_segment_index = -1;
  inspection->graph_decode_segment_index = -1;
  inspection->graph_embedder_segment_index = -1;
  inspection->graph_per_layer_segment_index = -1;
  inspection->graph_decode_greedy_token_id = -1;
  inspection->checked = 1;
  snprintf(inspection->container, sizeof(inspection->container), "file");

  if (model_path == NULL || model_path[0] == '\0' ||
      starts_with(model_path, "memory://")) {
    inspection->checked = 0;
    snprintf(inspection->message, sizeof(inspection->message),
             "model file inspection skipped");
    return;
  }

  if (stat(model_path, &stat_buffer) != 0) {
    snprintf(inspection->message, sizeof(inspection->message),
             "model file is not readable");
    return;
  }
  inspection->readable = 1;
  inspection->bytes = (unsigned long long)stat_buffer.st_size;
  modified_at = (long long)stat_buffer.st_mtime;

  if (cached_model_inspection(format, model_path, inspection->bytes,
                              modified_at, inspection)) {
    return;
  }

  if (!string_equals(format, "litert")) {
    inspection->recognized = 1;
    snprintf(inspection->message, sizeof(inspection->message),
             "model file exists; native loader inspection is not implemented "
             "for this format yet");
    store_model_inspection_cache(format, model_path, inspection->bytes,
                                 modified_at, inspection);
    return;
  }

  if (ends_with_ignore_case(model_path, ".litertlm")) {
    unsigned long long offsets[AQLI_EDGE_MAX_TFL3_SEGMENTS];
    size_t count = 0;
    size_t stored_count;
    size_t i;
	    int first_loadable_index = -1;
	    unsigned long long first_loadable_offset = 0;
	    unsigned long long first_loadable_bytes = 0;
	    int first_signature_count = 0;
	    char first_signature_keys[sizeof(inspection->signature_keys)] = "";
	    int decode_segment_index = -1;
	    unsigned long long decode_segment_offset = 0;
	    unsigned long long decode_segment_bytes = 0;
	    int decode_signature_count = 0;
	    char decode_signature_keys[sizeof(inspection->signature_keys)] = "";
	    int embedder_segment_index = -1;
	    unsigned long long embedder_segment_offset = 0;
	    unsigned long long embedder_segment_bytes = 0;
    int per_layer_segment_index = -1;
    unsigned long long per_layer_segment_offset = 0;
    unsigned long long per_layer_segment_bytes = 0;
    char load_message[160] = "";
    char scan_message[160] = "";
    snprintf(inspection->container, sizeof(inspection->container),
             "litertlm");
    inspection->recognized = 1;
    if (scan_for_tfl3_segments(model_path, offsets,
                               AQLI_EDGE_MAX_TFL3_SEGMENTS, &count,
                               scan_message, sizeof(scan_message))) {
      inspection->segment_count = (int)count;
      inspection->loadable_segment_index = -1;
      stored_count = count < AQLI_EDGE_MAX_TFL3_SEGMENTS
                         ? count
                         : AQLI_EDGE_MAX_TFL3_SEGMENTS;
      summarize_tfl3_offsets(inspection->graph_segments,
                              sizeof(inspection->graph_segments), offsets,
                              stored_count, count);
	      for (i = 0; i < stored_count; i++) {
	        unsigned long long next_offset =
	            i + 1 < stored_count ? offsets[i + 1]
	                                 : (unsigned long long)stat_buffer.st_size;
	        unsigned long long segment_bytes;
        if (next_offset <= offsets[i]) {
          continue;
        }
        segment_bytes = next_offset - offsets[i];
        {
          int signature_count = 0;
          char signature_keys[sizeof(inspection->signature_keys)] = "";
          if (!litert_can_open_buffer_model(
                  model_path, offsets[i], segment_bytes, load_message,
                  sizeof(load_message), &signature_count, signature_keys,
                  sizeof(signature_keys))) {
            continue;
          }

          inspection->native_loadable = 1;
	          if (first_loadable_index < 0) {
	            first_loadable_index = (int)i;
	            first_loadable_offset = offsets[i];
	            first_loadable_bytes = segment_bytes;
	            first_signature_count = signature_count;
	            snprintf(first_signature_keys, sizeof(first_signature_keys), "%s",
	                     signature_keys);
	          }
	          if (contains_signature_key(signature_keys, "embedder") &&
	              (embedder_segment_index < 0 ||
	               segment_bytes > embedder_segment_bytes)) {
	            embedder_segment_index = (int)i;
	            embedder_segment_offset = offsets[i];
	            embedder_segment_bytes = segment_bytes;
	          }
	          if (contains_signature_key(signature_keys, "per_layer_embedder") &&
	              (per_layer_segment_index < 0 ||
	               segment_bytes > per_layer_segment_bytes)) {
	            per_layer_segment_index = (int)i;
	            per_layer_segment_offset = offsets[i];
	            per_layer_segment_bytes = segment_bytes;
	          }
	          if (contains_signature_key(signature_keys, "decode") &&
	              has_litert_lm_signature(signature_keys) &&
	              (decode_segment_index < 0 ||
	               segment_bytes > decode_segment_bytes)) {
	            decode_segment_index = (int)i;
	            decode_segment_offset = offsets[i];
	            decode_segment_bytes = segment_bytes;
	            decode_signature_count = signature_count;
	            snprintf(decode_signature_keys, sizeof(decode_signature_keys), "%s",
	                     signature_keys);
	          }
	        }
	      }
	      if (decode_segment_index >= 0) {
	        inspection->loadable_segment_index = decode_segment_index;
	        inspection->loadable_segment_offset = decode_segment_offset;
	        inspection->loadable_segment_bytes = decode_segment_bytes;
	        inspection->signature_count = decode_signature_count;
	        inspection->graph_decode_segment_index = decode_segment_index;
	        inspection->graph_decode_segment_offset = decode_segment_offset;
	        inspection->graph_decode_segment_bytes = decode_segment_bytes;
	        inspection->graph_embedder_segment_index = embedder_segment_index;
	        inspection->graph_embedder_segment_offset = embedder_segment_offset;
	        inspection->graph_embedder_segment_bytes = embedder_segment_bytes;
	        inspection->graph_per_layer_segment_index = per_layer_segment_index;
	        inspection->graph_per_layer_segment_offset = per_layer_segment_offset;
	        inspection->graph_per_layer_segment_bytes = per_layer_segment_bytes;
	        snprintf(inspection->signature_keys, sizeof(inspection->signature_keys),
	                 "%s", decode_signature_keys);
	        snprintf(inspection->graph_layout, sizeof(inspection->graph_layout),
	                 "%s",
	                 embedder_segment_index >= 0 && per_layer_segment_index >= 0
	                     ? "raw-self-contained"
	                     : "decode-only");
	        snprintf(inspection->graph_segments, sizeof(inspection->graph_segments),
	                 "embedder=%d, perLayer=%d, decode=%d",
	                 embedder_segment_index, per_layer_segment_index,
	                 decode_segment_index);
	        inspection->graph_compiled = litert_can_compile_buffer_model(
	            model_path, decode_segment_offset, decode_segment_bytes,
	            inspection->graph_message, sizeof(inspection->graph_message),
	            &inspection->graph_fully_accelerated, inspection);
	        if (embedder_segment_index >= 0 && per_layer_segment_index >= 0) {
	          litert_probe_auxiliary_invocation(
	              model_path, embedder_segment_index, embedder_segment_offset,
	              embedder_segment_bytes, per_layer_segment_index,
	              per_layer_segment_offset, per_layer_segment_bytes,
	              &inspection->graph_auxiliary_compiled,
	              &inspection->graph_auxiliary_invoked,
	              &inspection->graph_auxiliary_output_bytes,
	              inspection->graph_auxiliary_message,
	              sizeof(inspection->graph_auxiliary_message));
	          litert_probe_decode_invocation(
	              model_path, embedder_segment_index, embedder_segment_offset,
	              embedder_segment_bytes, per_layer_segment_index,
	              per_layer_segment_offset, per_layer_segment_bytes,
		              decode_segment_index, decode_segment_offset,
		              decode_segment_bytes, &inspection->graph_decode_compiled,
		              &inspection->graph_decode_invoked,
		              &inspection->graph_decode_output_bytes,
		              &inspection->graph_decode_logits_bytes, 2, NULL, 0, 0,
		              NULL, 0, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 0,
		              &inspection->graph_decode_greedy_token_id,
		              inspection->graph_decode_top_token_ids,
	              sizeof(inspection->graph_decode_top_token_ids),
	              inspection->graph_decode_top_logits,
	              sizeof(inspection->graph_decode_top_logits),
	              inspection->graph_decode_message,
	              sizeof(inspection->graph_decode_message));
	          if (inspection->graph_decode_top_token_ids[0] != '\0' &&
	              find_companion_tokenizer_json(model_path,
	                                            inspection->tokenizer_path,
	                                            sizeof(inspection->tokenizer_path))) {
	            describe_tokenizer_top_ids(
	                inspection->tokenizer_path,
	                inspection->graph_decode_top_token_ids,
	                inspection->graph_decode_top_token_texts,
	                sizeof(inspection->graph_decode_top_token_texts));
	          }
	        }
	        snprintf(inspection->message, sizeof(inspection->message),
	                 "LiteRT-LM container recognized; %zu TFL3 segment%s; "
	                 "decode segment %d opens through LiteRT C API at byte %llu "
	                 "with text-generation signatures",
	                 count, count == 1 ? "" : "s", decode_segment_index,
	                 decode_segment_offset);
	        if (inspection->signature_keys[0] != '\0') {
	          size_t used = strlen(inspection->message);
	          snprintf(inspection->message + used,
	                   sizeof(inspection->message) - used, "; signatures: %s",
	                   inspection->signature_keys);
	        }
	        store_model_inspection_cache(format, model_path, inspection->bytes,
	                                     modified_at, inspection);
	        return;
	      }
	      if (first_loadable_index >= 0) {
        inspection->loadable_segment_index = first_loadable_index;
        inspection->loadable_segment_offset = first_loadable_offset;
        inspection->loadable_segment_bytes = first_loadable_bytes;
        inspection->signature_count = first_signature_count;
        snprintf(inspection->signature_keys, sizeof(inspection->signature_keys),
                 "%s", first_signature_keys);
        snprintf(inspection->message, sizeof(inspection->message),
                 "LiteRT-LM container recognized; %zu TFL3 segment%s; "
                 "embedded segment %d opens through LiteRT C API, but no "
                 "decode/prefill signature was detected",
                 count, count == 1 ? "" : "s", first_loadable_index);
        if (inspection->signature_keys[0] != '\0') {
          size_t used = strlen(inspection->message);
          snprintf(inspection->message + used,
                   sizeof(inspection->message) - used, "; signatures: %s",
                   inspection->signature_keys);
        }
        store_model_inspection_cache(format, model_path, inspection->bytes,
                                     modified_at, inspection);
        return;
      }
      snprintf(inspection->message, sizeof(inspection->message),
               "LiteRT-LM container recognized; %zu TFL3 segment%s; %s",
               count, count == 1 ? "" : "s",
               load_message[0] == '\0'
                   ? "no embedded segment opened through LiteRT C API"
                   : load_message);
    } else {
      if (scan_message[0] != '\0') {
        snprintf(inspection->message, sizeof(inspection->message),
                 "LiteRT-LM container scan failed: %s", scan_message);
      } else {
        snprintf(inspection->message, sizeof(inspection->message),
                 "LiteRT-LM container did not expose a TFL3 segment");
      }
    }
    store_model_inspection_cache(format, model_path, inspection->bytes,
                                 modified_at, inspection);
    return;
  }

  if (ends_with_ignore_case(model_path, ".tflite") ||
      ends_with_ignore_case(model_path, ".tfl") ||
      ends_with_ignore_case(model_path, ".task") ||
      ends_with_ignore_case(model_path, ".litert")) {
    char load_message[160];
    inspection->recognized = 1;
    snprintf(inspection->container, sizeof(inspection->container),
             "tflite");
    inspection->native_loadable = litert_can_open_standalone_model(
        model_path, load_message, sizeof(load_message));
    snprintf(inspection->message, sizeof(inspection->message), "%s",
             load_message);
    store_model_inspection_cache(format, model_path, inspection->bytes,
                                 modified_at, inspection);
    return;
  }

  snprintf(inspection->message, sizeof(inspection->message),
           "LiteRT model extension is not recognized");
  store_model_inspection_cache(format, model_path, inspection->bytes,
                               modified_at, inspection);
#else
  memset(inspection, 0, sizeof(*inspection));
  inspection->checked = 0;
  snprintf(inspection->container, sizeof(inspection->container), "unknown");
  snprintf(inspection->message, sizeof(inspection->message),
           "model file inspection is not implemented on this host");
#endif
}

static int probe_status(const char *format, const char *model_path,
                        const char *mode, const char **out_required_feature,
                        const AqliEdgeDelegate **out_delegate,
                        const char **out_message) {
  int supported_format;
  int supported_feature;
  const char *required_feature;
  const AqliEdgeDelegate *delegate;

  if (format == NULL || format[0] == '\0' || model_path == NULL ||
      model_path[0] == '\0') {
    if (out_required_feature != NULL) {
      *out_required_feature = "text";
    }
    if (out_delegate != NULL) {
      *out_delegate = NULL;
    }
    if (out_message != NULL) {
      *out_message = "format and model_path are required";
    }
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  required_feature = feature_for_mode(mode == NULL || mode[0] == '\0' ? "text"
                                                                      : mode);
  supported_format = aqli_edge_runtime_supports_format(format);
  supported_feature = aqli_edge_runtime_supports_feature(required_feature);
  delegate = delegate_for_request(format, model_path);

  if (out_required_feature != NULL) {
    *out_required_feature = required_feature;
  }
  if (out_delegate != NULL) {
    *out_delegate = delegate;
  }

  if (!supported_format) {
    if (out_message != NULL) {
      *out_message = "model format is not enabled in this mobile runtime profile";
    }
    return AQLI_EDGE_ERROR_UNSUPPORTED_FORMAT;
  }
  if (!supported_feature) {
    if (out_message != NULL) {
      *out_message = "requested mobile feature is not enabled in this runtime profile";
    }
    return AQLI_EDGE_ERROR_UNSUPPORTED_FEATURE;
  }
  if (delegate == NULL) {
    if (out_message != NULL) {
      *out_message = "no native delegate accepts this model format";
    }
    return AQLI_EDGE_ERROR_UNSUPPORTED_FORMAT;
  }
  if (!delegate->linked) {
    if (out_message != NULL) {
      *out_message = delegate->message;
    }
    return AQLI_EDGE_ERROR_BACKEND_NOT_LINKED;
  }
  if (!delegate->runnable) {
    if (out_message != NULL) {
      *out_message = delegate->message;
    }
    return AQLI_EDGE_ERROR_DELEGATE_NOT_READY;
  }

  if (out_message != NULL) {
    *out_message = delegate->message;
  }
  return AQLI_EDGE_OK;
}

static AqliEdgeModelSlot *find_slot(uint64_t handle) {
  size_t i;

  for (i = 0; i < AQLI_EDGE_MAX_OPEN_MODELS; i++) {
    if (open_models[i].active && open_models[i].handle == handle) {
      return &open_models[i];
    }
  }
  return NULL;
}

static AqliEdgeModelSlot *allocate_slot(uint64_t handle) {
  size_t i;

  /* Each successful open owns an independent slot, even when the same
   * model path is opened more than once. unique_handle() has already chosen
   * a handle that is not currently active; reusing an existing slot here
   * would overwrite the first caller's live session. */
  (void)handle;
  for (i = 0; i < AQLI_EDGE_MAX_OPEN_MODELS; i++) {
    if (!open_models[i].active) {
      return &open_models[i];
    }
  }
  return NULL;
}

static uint64_t stable_handle(const char *format, const char *model_path) {
  uint64_t hash = 1469598103934665603ULL;
  const unsigned char *cursor;

  for (cursor = (const unsigned char *)format; *cursor != '\0'; cursor++) {
    hash ^= (uint64_t)(*cursor);
    hash *= 1099511628211ULL;
  }
  hash ^= (uint64_t)':';
  hash *= 1099511628211ULL;
  for (cursor = (const unsigned char *)model_path; *cursor != '\0'; cursor++) {
    hash ^= (uint64_t)(*cursor);
    hash *= 1099511628211ULL;
  }

  if (hash == 0) {
    return 1;
  }
  return hash;
}

static uint64_t unique_handle(const char *format, const char *model_path) {
  uint64_t handle = stable_handle(format, model_path);

  while (find_slot(handle) != NULL) {
    handle++;
    if (handle == 0) {
      handle = 1;
    }
  }
  return handle;
}

const char *aqli_edge_runtime_version(void) {
  return AQLI_EDGE_RUNTIME_VERSION;
}

const char *aqli_edge_runtime_profile_json(void) {
  return AQLI_EDGE_PROFILE_JSON;
}

const char *aqli_edge_runtime_model_formats_csv(void) {
  return AQLI_EDGE_MODEL_FORMATS_CSV;
}

const char *aqli_edge_runtime_mobile_features_csv(void) {
  return AQLI_EDGE_MOBILE_FEATURES_CSV;
}

const char *aqli_edge_runtime_build_profile(void) {
  return AQLI_EDGE_BUILD_PROFILE;
}

const char *aqli_edge_runtime_delegates_json(void) {
  static char json[1536];

  snprintf(json, sizeof(json),
           "[{\"name\":\"%s\",\"kind\":\"%s\",\"format\":\"%s\","
           "\"linked\":%s,\"runnable\":%s,\"message\":\"%s\"},"
           "{\"name\":\"%s\",\"kind\":\"%s\",\"format\":\"%s\","
           "\"linked\":%s,\"runnable\":%s,\"message\":\"%s\"},"
           "{\"name\":\"%s\",\"kind\":\"%s\",\"format\":\"%s\","
           "\"linked\":%s,\"runnable\":%s,\"message\":\"%s\"}]",
           bridge_delegate.name, bridge_delegate.kind, bridge_delegate.format,
           bridge_delegate.linked ? "true" : "false",
           bridge_delegate.runnable ? "true" : "false",
           bridge_delegate.message, litert_delegate.name, litert_delegate.kind,
           litert_delegate.format, litert_delegate.linked ? "true" : "false",
           litert_delegate.runnable ? "true" : "false",
           litert_delegate.message, onnx_delegate.name, onnx_delegate.kind,
           onnx_delegate.format, onnx_delegate.linked ? "true" : "false",
           onnx_delegate.runnable ? "true" : "false",
           onnx_delegate.message);
  return json;
}

const char *aqli_edge_runtime_last_error(void) { return last_error; }

int aqli_edge_runtime_set_litert_library_path(const char *path) {
#if defined(_WIN32)
  (void)path;
  set_error("explicit LiteRT library paths are not supported on Windows");
  return AQLI_EDGE_ERROR_UNSUPPORTED_FEATURE;
#else
  char candidate[AQLI_EDGE_LITERT_LIBRARY_PATH_CAPACITY] = {0};
  struct stat info;
  size_t length;
  if (path == NULL || path[0] == '\0') {
    candidate[0] = '\0';
  } else {
    length = strlen(path);
    if (length >= sizeof(candidate)) {
      set_error("LiteRT library path exceeds the supported length");
      return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
    }
    if (path[0] != '/') {
      set_error("LiteRT library path must be absolute");
      return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
    }
    if (stat(path, &info) != 0 || !S_ISREG(info.st_mode) ||
        access(path, R_OK) != 0) {
      set_error("LiteRT library path must identify a readable regular file");
      return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
    }
    memcpy(candidate, path, length + 1);
  }
  while (atomic_flag_test_and_set_explicit(
      &configured_litert_library_path_lock, memory_order_acquire)) {
  }
  memset(configured_litert_library_path, 0,
         sizeof(configured_litert_library_path));
  memcpy(configured_litert_library_path, candidate, strlen(candidate) + 1);
  atomic_flag_clear_explicit(&configured_litert_library_path_lock,
                             memory_order_release);
  return AQLI_EDGE_OK;
#endif
}

int aqli_edge_runtime_supports_format(const char *format) {
  return csv_contains(AQLI_EDGE_MODEL_FORMATS_CSV, format);
}

int aqli_edge_runtime_supports_feature(const char *feature) {
  return csv_contains(AQLI_EDGE_MOBILE_FEATURES_CSV, feature);
}

int aqli_edge_runtime_open_model(const char *format, const char *model_path,
                                   uint64_t *out_handle) {
  uint64_t handle;
  AqliEdgeModelSlot *slot;

  if (format == NULL || format[0] == '\0' || model_path == NULL ||
      model_path[0] == '\0' || out_handle == NULL) {
    set_error("format, model_path, and out_handle are required");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  if (!aqli_edge_runtime_supports_format(format)) {
    set_error("model format is not enabled in this mobile runtime profile");
    return AQLI_EDGE_ERROR_UNSUPPORTED_FORMAT;
  }

  handle = unique_handle(format, model_path);
  slot = allocate_slot(handle);
  if (slot == NULL) {
    set_error("too many open mobile edge models");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  memset(slot, 0, sizeof(*slot));
  slot->active = 1;
  slot->handle = handle;
  snprintf(slot->format, sizeof(slot->format), "%s", format);
  snprintf(slot->model_path, sizeof(slot->model_path), "%s", model_path);
  *out_handle = handle;
  set_error(NULL);
  return AQLI_EDGE_OK;
}

int aqli_edge_runtime_close_model(uint64_t handle) {
  AqliEdgeModelSlot *slot;

  if (handle == 0) {
    set_error("handle must be non-zero");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  slot = find_slot(handle);
  if (slot == NULL) {
    set_error("model handle is not open");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  release_slot_litert_decode_context(slot);
  memset(slot, 0, sizeof(*slot));
  set_error(NULL);
  return AQLI_EDGE_OK;
}

int aqli_edge_runtime_warm_model(uint64_t handle, const char *mode) {
  AqliEdgeModelSlot *slot;
  AqliEdgeModelInspection inspection;
  AqliEdgeLiteRtDecodeContext *context;
  const char *resolved_mode;
  unsigned long long setup_millis = 0;
  char message[256] = "";
  int cache_hit = 0;

  if (handle == 0) {
    set_error("handle must be non-zero");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  slot = find_slot(handle);
  if (slot == NULL) {
    set_error("model handle is not open");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  resolved_mode = mode == NULL || mode[0] == '\0' ? "text" : mode;
  if (!string_equals(slot->format, "litert") ||
      !string_equals(resolved_mode, "text") ||
      starts_with(slot->model_path, "memory://")) {
    set_error(NULL);
    return AQLI_EDGE_OK;
  }

  inspect_model_file(slot->format, slot->model_path, &inspection);
  if (!litert_first_token_step_ready(&inspection)) {
    const char *detail = inspection.graph_decode_message[0] != '\0'
                             ? inspection.graph_decode_message
                             : (inspection.message[0] != '\0'
                                    ? inspection.message
                                    : "LiteRT model is not warmable yet");
    snprintf(last_error, sizeof(last_error), "%s", detail);
    return AQLI_EDGE_ERROR_DELEGATE_NOT_READY;
  }

  context = ensure_slot_litert_decode_context(slot, message, sizeof(message));
  if (context == NULL) {
    set_error(message);
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }
  if (!prepare_litert_decode_context(
          context, slot->model_path, inspection.graph_embedder_segment_index,
          inspection.graph_embedder_segment_offset,
          inspection.graph_embedder_segment_bytes,
          inspection.graph_per_layer_segment_index,
          inspection.graph_per_layer_segment_offset,
          inspection.graph_per_layer_segment_bytes,
          inspection.graph_decode_segment_index,
          inspection.graph_decode_segment_offset,
          inspection.graph_decode_segment_bytes,
          &cache_hit, &setup_millis, message, sizeof(message))) {
    set_error(message);
    return AQLI_EDGE_ERROR_DELEGATE_NOT_READY;
  }
  record_slot_litert_decode_prepare(slot, cache_hit);

  set_error(NULL);
  return AQLI_EDGE_OK;
}

int aqli_edge_runtime_probe_model(const char *format, const char *model_path,
                                    const char *mode, char *out_json,
                                    size_t *inout_json_len) {
  const char *resolved_mode;
  const char *required_feature;
  const char *message;
  const char *probe_message;
  const AqliEdgeDelegate *delegate;
  AqliEdgeModelInspection inspection;
  int status;
  int ready;
  char escaped_format[96];
  char escaped_model_path[1152];
  char escaped_mode[96];
  char escaped_feature[96];
  char escaped_message[512];
  char escaped_delegate_name[96];
  char escaped_delegate_kind[64];
  char escaped_delegate_message[512];
  char escaped_model_container[64];
  char escaped_model_inspection[512];
  char escaped_model_tokenizer_path[1152];
  char escaped_model_generation_config_path[1152];
  char escaped_model_generation_stop_token_ids[192];
  char escaped_model_generation_stop_source[128];
  char escaped_model_signatures[512];
  char escaped_model_graph_layout[128];
  char escaped_model_graph_segments[512];
  char escaped_model_graph_message[512];
  char escaped_model_graph_auxiliary_message[512];
  char escaped_model_graph_decode_message[512];
  char escaped_model_graph_decode_top_token_ids[512];
  char escaped_model_graph_decode_top_logits[1024];
  char escaped_model_graph_decode_top_token_texts[1024];
  char escaped_model_graph_io_summary[1024];
  char escaped_model_graph_decode_inputs[2048];
  char escaped_model_graph_decode_outputs[2048];
  char escaped_model_graph_invocation_plan[1024];
  char json[16384];
  size_t required;

  if (inout_json_len == NULL) {
    set_error("inout_json_len is required");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  resolved_mode = mode == NULL || mode[0] == '\0' ? "text" : mode;
  status = probe_status(format, model_path, resolved_mode, &required_feature,
                        &delegate, &message);
  ready = status == AQLI_EDGE_OK;
  inspect_model_file(format, model_path, &inspection);
  probe_message = message;
  if (status == AQLI_EDGE_ERROR_DELEGATE_NOT_READY &&
      inspection.checked && inspection.message[0] != '\0' &&
      !inspection.native_loadable) {
    probe_message = inspection.message;
  }

  json_escape(format == NULL ? "" : format, escaped_format,
              sizeof(escaped_format));
  json_escape(model_path == NULL ? "" : model_path, escaped_model_path,
              sizeof(escaped_model_path));
  json_escape(resolved_mode, escaped_mode, sizeof(escaped_mode));
  json_escape(required_feature, escaped_feature, sizeof(escaped_feature));
  json_escape(probe_message, escaped_message, sizeof(escaped_message));
  json_escape(delegate == NULL ? "none" : delegate->name,
              escaped_delegate_name, sizeof(escaped_delegate_name));
  json_escape(delegate == NULL ? "none" : delegate->kind,
              escaped_delegate_kind, sizeof(escaped_delegate_kind));
  json_escape(delegate == NULL ? "no delegate selected" : delegate->message,
              escaped_delegate_message, sizeof(escaped_delegate_message));
  json_escape(inspection.container, escaped_model_container,
              sizeof(escaped_model_container));
  json_escape(inspection.message, escaped_model_inspection,
              sizeof(escaped_model_inspection));
  json_escape(inspection.tokenizer_path, escaped_model_tokenizer_path,
              sizeof(escaped_model_tokenizer_path));
  json_escape(inspection.generation_config_path,
              escaped_model_generation_config_path,
              sizeof(escaped_model_generation_config_path));
  json_escape(inspection.generation_stop_token_ids,
              escaped_model_generation_stop_token_ids,
              sizeof(escaped_model_generation_stop_token_ids));
  json_escape(inspection.generation_stop_source,
              escaped_model_generation_stop_source,
              sizeof(escaped_model_generation_stop_source));
  json_escape(inspection.signature_keys, escaped_model_signatures,
              sizeof(escaped_model_signatures));
  json_escape(inspection.graph_layout, escaped_model_graph_layout,
              sizeof(escaped_model_graph_layout));
  json_escape(inspection.graph_segments, escaped_model_graph_segments,
              sizeof(escaped_model_graph_segments));
  json_escape(inspection.graph_message, escaped_model_graph_message,
              sizeof(escaped_model_graph_message));
  json_escape(inspection.graph_auxiliary_message,
              escaped_model_graph_auxiliary_message,
              sizeof(escaped_model_graph_auxiliary_message));
  json_escape(inspection.graph_decode_message, escaped_model_graph_decode_message,
              sizeof(escaped_model_graph_decode_message));
  json_escape(inspection.graph_decode_top_token_ids,
              escaped_model_graph_decode_top_token_ids,
              sizeof(escaped_model_graph_decode_top_token_ids));
  json_escape(inspection.graph_decode_top_logits,
              escaped_model_graph_decode_top_logits,
              sizeof(escaped_model_graph_decode_top_logits));
  json_escape(inspection.graph_decode_top_token_texts,
              escaped_model_graph_decode_top_token_texts,
              sizeof(escaped_model_graph_decode_top_token_texts));
  json_escape(inspection.graph_io_summary, escaped_model_graph_io_summary,
              sizeof(escaped_model_graph_io_summary));
  json_escape(inspection.graph_decode_input_names,
              escaped_model_graph_decode_inputs,
              sizeof(escaped_model_graph_decode_inputs));
  json_escape(inspection.graph_decode_output_names,
              escaped_model_graph_decode_outputs,
              sizeof(escaped_model_graph_decode_outputs));
  json_escape(inspection.graph_invocation_plan,
              escaped_model_graph_invocation_plan,
              sizeof(escaped_model_graph_invocation_plan));

  snprintf(json, sizeof(json),
           "{\"ready\":%s,\"status\":%d,\"code\":\"%s\","
           "\"message\":\"%s\",\"format\":\"%s\",\"modelPath\":\"%s\","
           "\"mode\":\"%s\",\"requiredFeature\":\"%s\","
           "\"backendLinked\":%s,\"bridgeOnly\":%s,"
           "\"delegateName\":\"%s\",\"delegateKind\":\"%s\","
           "\"delegateLinked\":%s,\"delegateRunnable\":%s,"
           "\"delegateMessage\":\"%s\","
           "\"modelFileChecked\":%s,\"modelFileReadable\":%s,"
           "\"modelFileBytes\":%llu,\"modelContainer\":\"%s\","
           "\"modelRecognized\":%s,\"modelNativeLoadable\":%s,"
           "\"modelInspection\":\"%s\","
           "\"modelTokenizerPath\":\"%s\","
           "\"modelGenerationConfigPath\":\"%s\","
           "\"modelGenerationStopTokens\":\"%s\","
           "\"modelGenerationStopSource\":\"%s\","
           "\"modelSegmentCount\":%d,"
           "\"modelLoadableSegmentIndex\":%d,"
           "\"modelLoadableSegmentOffset\":%llu,"
           "\"modelLoadableSegmentBytes\":%llu,"
           "\"modelSignatureCount\":%d,"
           "\"modelSignatures\":\"%s\","
           "\"modelGraphCompiled\":%s,"
           "\"modelGraphFullyAccelerated\":%s,"
           "\"modelGraphLayout\":\"%s\","
           "\"modelGraphSegments\":\"%s\","
           "\"modelGraphDecodeSegmentIndex\":%d,"
           "\"modelGraphEmbedderSegmentIndex\":%d,"
           "\"modelGraphPerLayerSegmentIndex\":%d,"
           "\"modelGraphAuxiliaryCompiled\":%d,"
           "\"modelGraphAuxiliaryInvoked\":%d,"
           "\"modelGraphAuxiliaryOutputBytes\":%llu,"
           "\"modelGraphAuxiliaryMessage\":\"%s\","
           "\"modelGraphDecodeCompiled\":%d,"
           "\"modelGraphDecodeInvoked\":%d,"
           "\"modelGraphDecodeOutputBytes\":%llu,"
           "\"modelGraphDecodeLogitsBytes\":%llu,"
           "\"modelGraphDecodeGreedyTokenId\":%d,"
           "\"modelGraphDecodeTopTokenIds\":\"%s\","
           "\"modelGraphDecodeTopLogits\":\"%s\","
           "\"modelGraphDecodeTopTokenTexts\":\"%s\","
           "\"modelGraphDecodeMessage\":\"%s\","
           "\"modelGraphMessage\":\"%s\","
           "\"modelGraphInputCount\":%d,"
           "\"modelGraphOutputCount\":%d,"
           "\"modelGraphKvCacheCount\":%d,"
           "\"modelGraphKvCacheInputCount\":%d,"
           "\"modelGraphKvCacheOutputCount\":%d,"
           "\"modelGraphLogitsOutput\":%s,"
           "\"modelGraphTokenInputCount\":%d,"
           "\"modelGraphEmbeddingInputCount\":%d,"
           "\"modelGraphPerLayerEmbeddingInputCount\":%d,"
           "\"modelGraphPositionInputCount\":%d,"
           "\"modelGraphMaskInputCount\":%d,"
           "\"modelGraphParamInputCount\":%d,"
           "\"modelGraphInputBytes\":%llu,"
           "\"modelGraphOutputBytes\":%llu,"
           "\"modelGraphIoSummary\":\"%s\","
           "\"modelGraphDecodeInputs\":\"%s\","
           "\"modelGraphDecodeOutputs\":\"%s\","
           "\"modelGraphInvocationPlan\":\"%s\"}",
           ready ? "true" : "false", status, status_code_name(status),
           escaped_message, escaped_format, escaped_model_path, escaped_mode,
           escaped_feature,
           delegate != NULL && delegate != &bridge_delegate && delegate->linked
               ? "true"
               : "false",
           delegate == &bridge_delegate ? "true" : "false",
           escaped_delegate_name, escaped_delegate_kind,
           delegate != NULL && delegate->linked ? "true" : "false",
           delegate != NULL && delegate->runnable ? "true" : "false",
           escaped_delegate_message, inspection.checked ? "true" : "false",
           inspection.readable ? "true" : "false", inspection.bytes,
           escaped_model_container,
           inspection.recognized ? "true" : "false",
           inspection.native_loadable ? "true" : "false",
           escaped_model_inspection, escaped_model_tokenizer_path,
           escaped_model_generation_config_path,
           escaped_model_generation_stop_token_ids,
           escaped_model_generation_stop_source,
           inspection.segment_count,
           inspection.loadable_segment_index,
           inspection.loadable_segment_offset,
           inspection.loadable_segment_bytes, inspection.signature_count,
           escaped_model_signatures,
           inspection.graph_compiled ? "true" : "false",
           inspection.graph_fully_accelerated ? "true" : "false",
           escaped_model_graph_layout, escaped_model_graph_segments,
           inspection.graph_decode_segment_index,
           inspection.graph_embedder_segment_index,
           inspection.graph_per_layer_segment_index,
           inspection.graph_auxiliary_compiled,
           inspection.graph_auxiliary_invoked,
           inspection.graph_auxiliary_output_bytes,
           escaped_model_graph_auxiliary_message,
           inspection.graph_decode_compiled, inspection.graph_decode_invoked,
           inspection.graph_decode_output_bytes,
           inspection.graph_decode_logits_bytes,
           inspection.graph_decode_greedy_token_id,
           escaped_model_graph_decode_top_token_ids,
           escaped_model_graph_decode_top_logits,
           escaped_model_graph_decode_top_token_texts,
           escaped_model_graph_decode_message,
           escaped_model_graph_message, inspection.graph_input_count,
           inspection.graph_output_count, inspection.graph_kv_cache_count,
           inspection.graph_kv_cache_input_count,
           inspection.graph_kv_cache_output_count,
           inspection.graph_logits_output ? "true" : "false",
           inspection.graph_token_input_count,
           inspection.graph_embedding_input_count,
           inspection.graph_per_layer_embedding_input_count,
           inspection.graph_position_input_count,
           inspection.graph_mask_input_count,
           inspection.graph_param_input_count,
           inspection.graph_input_bytes, inspection.graph_output_bytes,
           escaped_model_graph_io_summary, escaped_model_graph_decode_inputs,
           escaped_model_graph_decode_outputs,
           escaped_model_graph_invocation_plan);

  required = strlen(json) + 1;
  if (out_json == NULL || *inout_json_len < required) {
    *inout_json_len = required;
    set_error("output buffer is too small");
    return AQLI_EDGE_ERROR_BUFFER_TOO_SMALL;
  }

  memcpy(out_json, json, required);
  *inout_json_len = required;
  set_error(NULL);
  return AQLI_EDGE_OK;
}

int aqli_edge_runtime_adapter_diagnostics(const char *format,
                                            const char *model_path,
                                            const char *mode, char *out_json,
                                            size_t *inout_json_len) {
  const char *resolved_mode;
  const char *required_feature;
  const char *message;
  const char *next_step;
  const AqliEdgeDelegate *delegate;
  AqliEdgeModelInspection inspection;
  int status;
  int profile_ok;
  int adapter_ok;
  int model_file_ok;
  int model_format_ok;
  int model_graph_ok;
  int model_compile_ok;
  int model_io_ok;
  int model_invocation_plan_ok;
  int model_auxiliary_ok;
  int model_decode_ok;
  char escaped_format[96];
  char escaped_model_path[1152];
  char escaped_mode[96];
  char escaped_feature[96];
  char escaped_message[512];
  char escaped_delegate_name[96];
  char escaped_delegate_kind[64];
  char escaped_delegate_message[512];
  char escaped_model_container[64];
  char escaped_model_inspection[512];
  char escaped_model_tokenizer_path[1152];
  char escaped_model_generation_config_path[1152];
  char escaped_model_generation_stop_token_ids[192];
  char escaped_model_generation_stop_source[128];
  char escaped_model_signatures[512];
  char escaped_model_graph_layout[128];
  char escaped_model_graph_segments[512];
  char escaped_model_graph_message[512];
  char escaped_model_graph_auxiliary_message[512];
  char escaped_model_graph_decode_message[512];
  char escaped_model_graph_decode_top_token_ids[512];
  char escaped_model_graph_decode_top_logits[1024];
  char escaped_model_graph_decode_top_token_texts[1024];
  char escaped_model_graph_io_summary[1024];
  char escaped_model_graph_decode_inputs[2048];
  char escaped_model_graph_decode_outputs[2048];
  char escaped_model_graph_invocation_plan[1024];
  char escaped_next_step[512];
  char json[16384];
  size_t required;

  if (inout_json_len == NULL) {
    set_error("inout_json_len is required");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  resolved_mode = mode == NULL || mode[0] == '\0' ? "text" : mode;
  status = probe_status(format, model_path, resolved_mode, &required_feature,
                        &delegate, &message);
  inspect_model_file(format, model_path, &inspection);

  profile_ok = aqli_edge_runtime_supports_format(format) &&
               aqli_edge_runtime_supports_feature(required_feature);
  adapter_ok = delegate != NULL && delegate->linked && delegate->runnable;
  model_file_ok = !inspection.checked || inspection.readable;
  model_format_ok = !inspection.checked || inspection.recognized;
  model_graph_ok = !inspection.checked || !string_equals(format, "litert") ||
                   !string_equals(inspection.container, "litertlm") ||
                   (inspection.native_loadable &&
                    has_litert_lm_signature(inspection.signature_keys));
  model_compile_ok = !inspection.checked || !string_equals(format, "litert") ||
                     !string_equals(inspection.container, "litertlm") ||
                     inspection.graph_compiled;
  model_io_ok = !inspection.checked || !string_equals(format, "litert") ||
                !string_equals(inspection.container, "litertlm") ||
                (inspection.graph_input_count > 0 &&
                 inspection.graph_output_count > 0 &&
                 inspection.graph_logits_output);
  model_invocation_plan_ok =
      !inspection.checked || !string_equals(format, "litert") ||
      !string_equals(inspection.container, "litertlm") ||
      ((inspection.graph_token_input_count > 0 ||
        inspection.graph_embedding_input_count > 0) &&
       inspection.graph_position_input_count > 0 &&
       inspection.graph_kv_cache_input_count > 0 &&
       inspection.graph_kv_cache_output_count > 0 &&
       inspection.graph_logits_output);
  model_auxiliary_ok =
      !inspection.checked || !string_equals(format, "litert") ||
      !string_equals(inspection.container, "litertlm") ||
      !string_equals(inspection.graph_layout, "raw-self-contained") ||
      inspection.graph_auxiliary_invoked >= 2;
  model_decode_ok =
      !inspection.checked || !string_equals(format, "litert") ||
      !string_equals(inspection.container, "litertlm") ||
      !string_equals(inspection.graph_layout, "raw-self-contained") ||
      (inspection.graph_decode_invoked >= 3 &&
       inspection.graph_decode_logits_bytes > 0 &&
       inspection.graph_decode_greedy_token_id >= 0);

  if (!profile_ok && !aqli_edge_runtime_supports_format(format)) {
    next_step = "Rebuild the mobile runtime profile with this model format "
                "enabled.";
  } else if (!profile_ok) {
    next_step = "Rebuild the mobile runtime profile with the requested mobile "
                "feature enabled, or choose a matching run mode.";
  } else if (delegate == NULL || !delegate->linked) {
    next_step = "Package the native delegate libraries for this model format "
                "and rebuild the mobile runtime.";
  } else if (inspection.checked && !inspection.readable) {
    next_step = "Choose an existing readable model file before running.";
  } else if (inspection.checked &&
             contains_value(inspection.message, "container scan failed")) {
    next_step = "Grant the Flutter app read access to this model file, or "
                "select it again with the local model picker.";
  } else if (inspection.checked && !inspection.recognized) {
    next_step = "Choose a model file whose container is supported by the "
                "selected native delegate.";
  } else if (!model_graph_ok) {
    next_step = "Inspect the LiteRT-LM container until a native decode/prefill "
                "segment is loadable.";
  } else if (!model_compile_ok) {
    next_step = "Resolve LiteRT graph compilation before wiring tokenizer and "
                "decode invocation.";
  } else if (!model_io_ok) {
    next_step = "Resolve LiteRT decode signature I/O introspection before "
                "allocating KV-cache tensors.";
  } else if (!model_invocation_plan_ok) {
    next_step = "Resolve LiteRT decode token, position, KV-cache, and logits "
                "tensor mapping before invoking the graph.";
  } else if (!model_auxiliary_ok) {
    next_step = "Resolve LiteRT embedder/per-layer native invocation before "
                "feeding embeddings into decode.";
  } else if (!model_decode_ok) {
    next_step = "Resolve LiteRT one-token decode invocation and logits "
                "extraction before adding sampling.";
  } else if (!delegate->runnable && string_equals(format, "litert") &&
             string_equals(inspection.container, "litertlm") &&
             model_graph_ok) {
    next_step = "Wire tokenizer prompt ingestion, logits sampling, and stream "
                "decoding over the native LiteRT-LM step.";
  } else if (!delegate->runnable && string_equals(format, "litert") &&
             string_equals(inspection.container, "litertlm")) {
    next_step = "Inspect the LiteRT-LM container until a native decode/prefill "
                "segment is loadable.";
  } else if (!delegate->runnable) {
    next_step = "Wire the native inference adapter for this format and mode.";
  } else {
    next_step = "Adapter is ready.";
  }

  json_escape(format == NULL ? "" : format, escaped_format,
              sizeof(escaped_format));
  json_escape(model_path == NULL ? "" : model_path, escaped_model_path,
              sizeof(escaped_model_path));
  json_escape(resolved_mode, escaped_mode, sizeof(escaped_mode));
  json_escape(required_feature, escaped_feature, sizeof(escaped_feature));
  json_escape(message, escaped_message, sizeof(escaped_message));
  json_escape(delegate == NULL ? "none" : delegate->name,
              escaped_delegate_name, sizeof(escaped_delegate_name));
  json_escape(delegate == NULL ? "none" : delegate->kind,
              escaped_delegate_kind, sizeof(escaped_delegate_kind));
  json_escape(delegate == NULL ? "no delegate selected" : delegate->message,
              escaped_delegate_message, sizeof(escaped_delegate_message));
  json_escape(inspection.container, escaped_model_container,
              sizeof(escaped_model_container));
  json_escape(inspection.message, escaped_model_inspection,
              sizeof(escaped_model_inspection));
  json_escape(inspection.tokenizer_path, escaped_model_tokenizer_path,
              sizeof(escaped_model_tokenizer_path));
  json_escape(inspection.generation_config_path,
              escaped_model_generation_config_path,
              sizeof(escaped_model_generation_config_path));
  json_escape(inspection.generation_stop_token_ids,
              escaped_model_generation_stop_token_ids,
              sizeof(escaped_model_generation_stop_token_ids));
  json_escape(inspection.generation_stop_source,
              escaped_model_generation_stop_source,
              sizeof(escaped_model_generation_stop_source));
  json_escape(inspection.signature_keys, escaped_model_signatures,
              sizeof(escaped_model_signatures));
  json_escape(inspection.graph_layout, escaped_model_graph_layout,
              sizeof(escaped_model_graph_layout));
  json_escape(inspection.graph_segments, escaped_model_graph_segments,
              sizeof(escaped_model_graph_segments));
  json_escape(inspection.graph_message, escaped_model_graph_message,
              sizeof(escaped_model_graph_message));
  json_escape(inspection.graph_auxiliary_message,
              escaped_model_graph_auxiliary_message,
              sizeof(escaped_model_graph_auxiliary_message));
  json_escape(inspection.graph_decode_message, escaped_model_graph_decode_message,
              sizeof(escaped_model_graph_decode_message));
  json_escape(inspection.graph_decode_top_token_ids,
              escaped_model_graph_decode_top_token_ids,
              sizeof(escaped_model_graph_decode_top_token_ids));
  json_escape(inspection.graph_decode_top_logits,
              escaped_model_graph_decode_top_logits,
              sizeof(escaped_model_graph_decode_top_logits));
  json_escape(inspection.graph_decode_top_token_texts,
              escaped_model_graph_decode_top_token_texts,
              sizeof(escaped_model_graph_decode_top_token_texts));
  json_escape(inspection.graph_io_summary, escaped_model_graph_io_summary,
              sizeof(escaped_model_graph_io_summary));
  json_escape(inspection.graph_decode_input_names,
              escaped_model_graph_decode_inputs,
              sizeof(escaped_model_graph_decode_inputs));
  json_escape(inspection.graph_decode_output_names,
              escaped_model_graph_decode_outputs,
              sizeof(escaped_model_graph_decode_outputs));
  json_escape(inspection.graph_invocation_plan,
              escaped_model_graph_invocation_plan,
              sizeof(escaped_model_graph_invocation_plan));
  json_escape(next_step, escaped_next_step, sizeof(escaped_next_step));

  snprintf(json, sizeof(json),
           "{\"ready\":%s,\"status\":%d,\"code\":\"%s\","
           "\"message\":\"%s\",\"format\":\"%s\",\"modelPath\":\"%s\","
           "\"mode\":\"%s\",\"requiredFeature\":\"%s\","
           "\"adapterName\":\"%s\",\"adapterKind\":\"%s\","
           "\"adapterLinked\":%s,\"adapterRunnable\":%s,"
           "\"adapterMessage\":\"%s\","
           "\"modelFileChecked\":%s,\"modelFileReadable\":%s,"
           "\"modelFileBytes\":%llu,\"modelContainer\":\"%s\","
           "\"modelRecognized\":%s,\"modelNativeLoadable\":%s,"
           "\"modelInspection\":\"%s\","
           "\"modelTokenizerPath\":\"%s\","
           "\"modelGenerationConfigPath\":\"%s\","
           "\"modelGenerationStopTokens\":\"%s\","
           "\"modelGenerationStopSource\":\"%s\","
           "\"modelSegmentCount\":%d,"
           "\"modelLoadableSegmentIndex\":%d,"
           "\"modelLoadableSegmentOffset\":%llu,"
           "\"modelLoadableSegmentBytes\":%llu,"
           "\"modelSignatureCount\":%d,"
           "\"modelSignatures\":\"%s\","
           "\"modelGraphCompiled\":%s,"
           "\"modelGraphFullyAccelerated\":%s,"
           "\"modelGraphLayout\":\"%s\","
           "\"modelGraphSegments\":\"%s\","
           "\"modelGraphDecodeSegmentIndex\":%d,"
           "\"modelGraphEmbedderSegmentIndex\":%d,"
           "\"modelGraphPerLayerSegmentIndex\":%d,"
           "\"modelGraphAuxiliaryCompiled\":%d,"
           "\"modelGraphAuxiliaryInvoked\":%d,"
           "\"modelGraphAuxiliaryOutputBytes\":%llu,"
           "\"modelGraphAuxiliaryMessage\":\"%s\","
           "\"modelGraphDecodeCompiled\":%d,"
           "\"modelGraphDecodeInvoked\":%d,"
           "\"modelGraphDecodeOutputBytes\":%llu,"
           "\"modelGraphDecodeLogitsBytes\":%llu,"
           "\"modelGraphDecodeGreedyTokenId\":%d,"
           "\"modelGraphDecodeTopTokenIds\":\"%s\","
           "\"modelGraphDecodeTopLogits\":\"%s\","
           "\"modelGraphDecodeTopTokenTexts\":\"%s\","
           "\"modelGraphDecodeMessage\":\"%s\","
           "\"modelGraphMessage\":\"%s\","
           "\"modelGraphInputCount\":%d,"
           "\"modelGraphOutputCount\":%d,"
           "\"modelGraphKvCacheCount\":%d,"
           "\"modelGraphKvCacheInputCount\":%d,"
           "\"modelGraphKvCacheOutputCount\":%d,"
           "\"modelGraphLogitsOutput\":%s,"
           "\"modelGraphTokenInputCount\":%d,"
           "\"modelGraphEmbeddingInputCount\":%d,"
           "\"modelGraphPerLayerEmbeddingInputCount\":%d,"
           "\"modelGraphPositionInputCount\":%d,"
           "\"modelGraphMaskInputCount\":%d,"
           "\"modelGraphParamInputCount\":%d,"
           "\"modelGraphInputBytes\":%llu,"
           "\"modelGraphOutputBytes\":%llu,"
           "\"modelGraphIoSummary\":\"%s\","
           "\"modelGraphDecodeInputs\":\"%s\","
           "\"modelGraphDecodeOutputs\":\"%s\","
           "\"modelGraphInvocationPlan\":\"%s\","
           "\"nextStep\":\"%s\","
           "\"checks\":{\"runtimeProfile\":%s,\"nativeDelegate\":%s,"
           "\"modelFile\":%s,\"modelFormat\":%s,\"modelGraph\":%s,"
           "\"modelCompile\":%s,\"modelIo\":%s,"
           "\"modelInvocationPlan\":%s,\"modelAuxiliaryInvocation\":%s,"
           "\"modelDecodeInvocation\":%s,\"adapterRunnable\":%s}}",
           status == AQLI_EDGE_OK ? "true" : "false", status,
           status_code_name(status), escaped_message, escaped_format,
           escaped_model_path, escaped_mode, escaped_feature,
           escaped_delegate_name, escaped_delegate_kind,
           delegate != NULL && delegate->linked ? "true" : "false",
           delegate != NULL && delegate->runnable ? "true" : "false",
           escaped_delegate_message, inspection.checked ? "true" : "false",
           inspection.readable ? "true" : "false", inspection.bytes,
           escaped_model_container,
           inspection.recognized ? "true" : "false",
           inspection.native_loadable ? "true" : "false",
           escaped_model_inspection, escaped_model_tokenizer_path,
           escaped_model_generation_config_path,
           escaped_model_generation_stop_token_ids,
           escaped_model_generation_stop_source,
           inspection.segment_count,
           inspection.loadable_segment_index,
           inspection.loadable_segment_offset,
           inspection.loadable_segment_bytes, inspection.signature_count,
           escaped_model_signatures,
           inspection.graph_compiled ? "true" : "false",
           inspection.graph_fully_accelerated ? "true" : "false",
           escaped_model_graph_layout, escaped_model_graph_segments,
           inspection.graph_decode_segment_index,
           inspection.graph_embedder_segment_index,
           inspection.graph_per_layer_segment_index,
           inspection.graph_auxiliary_compiled,
           inspection.graph_auxiliary_invoked,
           inspection.graph_auxiliary_output_bytes,
           escaped_model_graph_auxiliary_message,
           inspection.graph_decode_compiled, inspection.graph_decode_invoked,
           inspection.graph_decode_output_bytes,
           inspection.graph_decode_logits_bytes,
           inspection.graph_decode_greedy_token_id,
           escaped_model_graph_decode_top_token_ids,
           escaped_model_graph_decode_top_logits,
           escaped_model_graph_decode_top_token_texts,
           escaped_model_graph_decode_message,
           escaped_model_graph_message, inspection.graph_input_count,
           inspection.graph_output_count, inspection.graph_kv_cache_count,
           inspection.graph_kv_cache_input_count,
           inspection.graph_kv_cache_output_count,
           inspection.graph_logits_output ? "true" : "false",
           inspection.graph_token_input_count,
           inspection.graph_embedding_input_count,
           inspection.graph_per_layer_embedding_input_count,
           inspection.graph_position_input_count,
           inspection.graph_mask_input_count,
           inspection.graph_param_input_count,
           inspection.graph_input_bytes, inspection.graph_output_bytes,
           escaped_model_graph_io_summary, escaped_model_graph_decode_inputs,
           escaped_model_graph_decode_outputs,
           escaped_model_graph_invocation_plan, escaped_next_step,
           profile_ok ? "true" : "false",
           delegate != NULL && delegate->linked ? "true" : "false",
           model_file_ok ? "true" : "false",
           model_format_ok ? "true" : "false",
           model_graph_ok ? "true" : "false",
           model_compile_ok ? "true" : "false",
           model_io_ok ? "true" : "false",
           model_invocation_plan_ok ? "true" : "false",
           model_auxiliary_ok ? "true" : "false",
           model_decode_ok ? "true" : "false",
           adapter_ok ? "true" : "false");

  required = strlen(json) + 1;
  if (out_json == NULL || *inout_json_len < required) {
    *inout_json_len = required;
    set_error("output buffer is too small");
    return AQLI_EDGE_ERROR_BUFFER_TOO_SMALL;
  }

  memcpy(out_json, json, required);
  *inout_json_len = required;
  set_error(NULL);
  return AQLI_EDGE_OK;
}

static int litert_first_token_step_ready(
    const AqliEdgeModelInspection *inspection) {
  return inspection != NULL && string_equals(inspection->container, "litertlm") &&
         string_equals(inspection->graph_layout, "raw-self-contained") &&
         inspection->graph_decode_invoked >= 3 &&
         inspection->graph_decode_logits_bytes > 0 &&
         inspection->graph_decode_greedy_token_id >= 0 &&
         inspection->graph_decode_top_token_ids[0] != '\0';
}

static int resolve_litert_generation_token_count(int requested) {
  if (requested <= 0) {
    return AQLI_EDGE_LITERT_DEFAULT_GENERATED_TOKENS;
  }
  if (requested > AQLI_EDGE_LITERT_MAX_GENERATED_TOKENS) {
    return AQLI_EDGE_LITERT_MAX_GENERATED_TOKENS;
  }
  return requested;
}

static int aqli_edge_runtime_infer_impl(uint64_t handle, const char *prompt,
                                          const char *mode, const char *voice,
                                          const char *output_path,
                                          int max_generated_tokens,
                                          char *out_text,
                                          size_t *inout_text_len,
                                          aqli_edge_token_callback callback, void *user_data) {
  AqliEdgeModelSlot *slot;
  const char *resolved_mode;
  const char *resolved_voice;
  const char *resolved_output_path;
  const char *required_feature;
  const char *probe_message;
  const AqliEdgeDelegate *delegate;
  int ready_status;
  char operation_input_path[1024] = "";
  char operation_prompt_text[1024] = "";
  char escaped_operation_prompt_text[1536] = "";
  AqliEdgeOperationInputInspection operation_input;
  char escaped_operation_input_message[192] = "";
  char response[16384];
  size_t required;

  if (handle == 0 || prompt == NULL || inout_text_len == NULL) {
    set_error("handle, prompt, and inout_text_len are required");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  slot = find_slot(handle);
  if (slot == NULL) {
    set_error("model handle is not open");
    return AQLI_EDGE_ERROR_INVALID_ARGUMENT;
  }

  resolved_mode = mode == NULL || mode[0] == '\0' ? "text" : mode;
  resolved_voice = voice == NULL || voice[0] == '\0' ? "none" : voice;
  resolved_output_path =
      output_path == NULL || output_path[0] == '\0' ? "none" : output_path;
  operation_input_path_for_prompt(resolved_mode, prompt, operation_input_path,
                                  sizeof(operation_input_path));
  operation_prompt_text_for_prompt(resolved_mode, prompt,
                                   operation_prompt_text,
                                   sizeof(operation_prompt_text));
  json_escape(operation_prompt_text, escaped_operation_prompt_text,
              sizeof(escaped_operation_prompt_text));
  inspect_operation_input_file(resolved_mode, operation_input_path,
                               &operation_input);
  json_escape(operation_input.message, escaped_operation_input_message,
              sizeof(escaped_operation_input_message));
  ready_status = probe_status(slot->format, slot->model_path, resolved_mode,
                              &required_feature, &delegate, &probe_message);
  if (ready_status != AQLI_EDGE_OK) {
    if (ready_status == AQLI_EDGE_ERROR_DELEGATE_NOT_READY &&
        string_equals(slot->format, "litert") &&
        string_equals(required_feature, "text")) {
      AqliEdgeModelInspection inspection;
      AqliEdgeTextFileCacheMetrics text_file_cache_before;
      AqliEdgeTokenIdLookupCacheMetrics token_lookup_cache_before;
      AqliEdgeTokenTextLookupCacheMetrics token_text_cache_before;
      AqliEdgeTokenizerIndexCacheMetrics tokenizer_index_cache_before;

      snapshot_text_file_cache_metrics(&text_file_cache_before);
      snapshot_token_id_lookup_cache_metrics(&token_lookup_cache_before);
      snapshot_token_text_lookup_cache_metrics(&token_text_cache_before);
      snapshot_tokenizer_index_cache_metrics(&tokenizer_index_cache_before);
      inspect_model_file(slot->format, slot->model_path, &inspection);
      if (litert_first_token_step_ready(&inspection)) {
        int generation_token_count =
            resolve_litert_generation_token_count(max_generated_tokens);
        int prompt_seed_token_id = 2;
        int prompt_token_count = 0;
        int run_compiled = 0;
        int run_invoked = 0;
        int run_greedy_token_id = -1;
        int run_generated_token_count = 0;
        int run_decode_step_count = 0;
        int run_prompt_decode_step_count = 0;
        int run_generated_decode_step_count = 0;
        unsigned long long run_output_bytes = 0;
        unsigned long long run_logits_bytes = 0;
        unsigned long long run_decode_millis = 0;
        unsigned long long run_decode_setup_millis = 0;
        unsigned long long run_decode_loop_millis = 0;
        double run_decode_millis_per_step = 0.0;
        double run_decode_steps_per_second = 0.0;
        double run_decode_loop_millis_per_step = 0.0;
        double run_decode_loop_steps_per_second = 0.0;
        double run_generated_tokens_per_second = 0.0;
        double run_generated_loop_tokens_per_second = 0.0;
        char prompt_token_ids[1024] = "";
        char prompt_token_texts[2048] = "";
        char prompt_text_preview[1024] = "";
        char escaped_prompt_text_preview[1536] = "";
        char prompt_format[64] = "";
        int32_t prompt_token_values[AQLI_EDGE_PROMPT_TOKEN_PREVIEW_MAX] = {0};
        int prompt_token_limit =
            (int)(sizeof(prompt_token_values) / sizeof(prompt_token_values[0]));
        int prompt_truncated = 0;
        char run_generated_token_ids[512] = "";
        char run_generated_token_texts[1024] = "";
        char run_generated_text_preview[1024] = "";
        char escaped_generated_text_preview[1536] = "";
        int32_t generation_stop_token_values[8] = {0};
        size_t generation_stop_token_count = 0;
        char generation_stop_token_ids[128] = "";
        char generation_stop_source[96] = "";
        char generation_config_path[1024] = "";
        char escaped_generation_config_path[1152] = "";
        char text_file_cache_summary[256] = "";
        char token_lookup_cache_summary[192] = "";
        char token_text_cache_summary[192] = "";
        char tokenizer_index_cache_summary[192] = "";
        AqliEdgeTextFileCacheMetrics text_file_cache_after;
        AqliEdgeTokenIdLookupCacheMetrics token_lookup_cache_after;
        AqliEdgeTokenTextLookupCacheMetrics token_text_cache_after;
        AqliEdgeTokenizerIndexCacheMetrics tokenizer_index_cache_after;
        int run_decode_stopped = 0;
        int run_decode_stop_token_id = -1;
        int run_decode_cache_hit = 0;
        int run_generated_stop_token_id = -1;
        char run_generated_stop_token_text[128] = "";
        char escaped_generated_stop_token_text[176] = "";
        const char *run_generated_text_status = "none";
        char run_top_token_ids[256] = "";
        char run_top_logits[512] = "";
        char run_top_token_texts[512] = "";
        char run_message[256] = "";
        int ran_prompt_seed_decode = 0;

        if (out_text == NULL || *inout_text_len < sizeof(response)) {
          *inout_text_len = sizeof(response);
          set_error("output buffer is too small");
          return AQLI_EDGE_ERROR_BUFFER_TOO_SMALL;
        }
        prompt_token_count = preview_prompt_tokens_from_tokenizer(
            inspection.tokenizer_path, prompt, prompt_token_ids,
            sizeof(prompt_token_ids), prompt_token_texts,
            sizeof(prompt_token_texts), prompt_token_values,
            (size_t)prompt_token_limit, &prompt_seed_token_id, prompt_format,
            sizeof(prompt_format), &prompt_truncated);
        if (inspection.tokenizer_path[0] != '\0' &&
            prompt_token_ids[0] != '\0') {
          describe_prompt_tokenizer_ids_and_text(
              inspection.tokenizer_path, prompt_token_ids, prompt_text_preview,
              sizeof(prompt_text_preview));
        }
        generation_stop_token_count =
            copy_generation_stop_info_from_inspection(
                &inspection, generation_stop_token_values,
                sizeof(generation_stop_token_values) /
                    sizeof(generation_stop_token_values[0]),
                generation_stop_token_ids, sizeof(generation_stop_token_ids),
                generation_stop_source, sizeof(generation_stop_source),
                generation_config_path, sizeof(generation_config_path));
        if (generation_stop_token_count == 0) {
          generation_stop_token_count = resolve_generation_stop_token_ids_ext(
              inspection.tokenizer_path, slot->model_path,
              generation_stop_token_values,
              sizeof(generation_stop_token_values) /
                  sizeof(generation_stop_token_values[0]),
              generation_stop_token_ids, sizeof(generation_stop_token_ids),
              generation_stop_source, sizeof(generation_stop_source),
              generation_config_path, sizeof(generation_config_path));
        }
        ran_prompt_seed_decode = litert_slot_decode_invocation(
            slot, inspection.graph_embedder_segment_index,
            inspection.graph_embedder_segment_offset,
            inspection.graph_embedder_segment_bytes,
            inspection.graph_per_layer_segment_index,
            inspection.graph_per_layer_segment_offset,
            inspection.graph_per_layer_segment_bytes,
            inspection.graph_decode_segment_index,
            inspection.graph_decode_segment_offset,
            inspection.graph_decode_segment_bytes, &run_decode_cache_hit,
            &run_compiled, &run_invoked, &run_output_bytes, &run_logits_bytes,
            prompt_seed_token_id,
            prompt_token_count > 0 ? prompt_token_values : NULL,
            prompt_token_count > 0 ? (size_t)prompt_token_count : 0,
            generation_token_count, generation_stop_token_values,
            generation_stop_token_count, &run_decode_stopped,
            &run_decode_stop_token_id, &run_decode_millis,
            &run_decode_setup_millis, &run_decode_loop_millis,
            &run_generated_token_count,
            run_generated_token_ids, sizeof(run_generated_token_ids),
            &run_greedy_token_id, run_top_token_ids, sizeof(run_top_token_ids),
            run_top_logits, sizeof(run_top_logits), callback, user_data, inspection.tokenizer_path, run_message,
            sizeof(run_message));
        if (ran_prompt_seed_decode && inspection.tokenizer_path[0] != '\0') {
          describe_generated_tokenizer_ids_and_text(
              inspection.tokenizer_path, run_generated_token_ids,
              run_generated_token_texts, sizeof(run_generated_token_texts),
              run_generated_text_preview, sizeof(run_generated_text_preview),
              generation_stop_token_values, generation_stop_token_count,
              &run_generated_stop_token_id, run_generated_stop_token_text,
              sizeof(run_generated_stop_token_text));
          describe_tokenizer_top_ids(inspection.tokenizer_path,
                                     run_top_token_ids, run_top_token_texts,
                                     sizeof(run_top_token_texts));
        }
        if (run_generated_stop_token_id < 0 && run_decode_stopped) {
          run_generated_stop_token_id = run_decode_stop_token_id;
        }
        if (!ran_prompt_seed_decode) {
          run_compiled = inspection.graph_decode_compiled;
          run_invoked = inspection.graph_decode_invoked;
          run_output_bytes = inspection.graph_decode_output_bytes;
          run_logits_bytes = inspection.graph_decode_logits_bytes;
          run_decode_millis = 0;
          run_decode_setup_millis = 0;
          run_decode_loop_millis = 0;
          run_decode_cache_hit = 0;
          run_decode_step_count = inspection.graph_decode_invoked / 3;
          run_prompt_decode_step_count = 0;
          run_generated_decode_step_count = 0;
          run_greedy_token_id = inspection.graph_decode_greedy_token_id;
          run_generated_token_count = 0;
          run_generated_token_ids[0] = '\0';
          run_generated_token_texts[0] = '\0';
          run_generated_text_preview[0] = '\0';
          run_generated_stop_token_id = -1;
          run_generated_stop_token_text[0] = '\0';
          snprintf(run_top_token_ids, sizeof(run_top_token_ids), "%s",
                   inspection.graph_decode_top_token_ids);
          snprintf(run_top_logits, sizeof(run_top_logits), "%s",
                   inspection.graph_decode_top_logits);
          snprintf(run_top_token_texts, sizeof(run_top_token_texts), "%s",
                   inspection.graph_decode_top_token_texts);
          snprintf(run_message, sizeof(run_message),
                   "prompt-seeded decode failed; using cached BOS decode");
        }
        json_escape(prompt_text_preview, escaped_prompt_text_preview,
                    sizeof(escaped_prompt_text_preview));
        json_escape(run_generated_text_preview, escaped_generated_text_preview,
                    sizeof(escaped_generated_text_preview));
        json_escape(run_generated_stop_token_text,
                    escaped_generated_stop_token_text,
                    sizeof(escaped_generated_stop_token_text));
        json_escape(generation_config_path, escaped_generation_config_path,
                    sizeof(escaped_generation_config_path));
        snapshot_text_file_cache_metrics(&text_file_cache_after);
        format_text_file_cache_metrics_delta(
            text_file_cache_summary, sizeof(text_file_cache_summary),
            &text_file_cache_before, &text_file_cache_after);
        snapshot_token_id_lookup_cache_metrics(&token_lookup_cache_after);
        format_token_id_lookup_cache_metrics_delta(
            token_lookup_cache_summary, sizeof(token_lookup_cache_summary),
            &token_lookup_cache_before, &token_lookup_cache_after);
        snapshot_token_text_lookup_cache_metrics(&token_text_cache_after);
        format_token_text_lookup_cache_metrics_delta(
            token_text_cache_summary, sizeof(token_text_cache_summary),
            &token_text_cache_before, &token_text_cache_after);
        snapshot_tokenizer_index_cache_metrics(&tokenizer_index_cache_after);
        format_tokenizer_index_cache_metrics_delta(
            tokenizer_index_cache_summary, sizeof(tokenizer_index_cache_summary),
            &tokenizer_index_cache_before, &tokenizer_index_cache_after);
        run_generated_text_status = generated_text_status(
            run_generated_text_preview, run_generated_token_count,
            inspection.tokenizer_path, run_generated_stop_token_id);
        if (ran_prompt_seed_decode && run_invoked > 0) {
          run_decode_step_count = run_invoked / 3;
          run_prompt_decode_step_count =
              prompt_token_count > 0 ? prompt_token_count : 1;
          if (run_prompt_decode_step_count > run_decode_step_count) {
            run_prompt_decode_step_count = run_decode_step_count;
          }
          run_generated_decode_step_count =
              run_decode_step_count - run_prompt_decode_step_count;
        }
        if (run_decode_millis > 0 && run_generated_token_count > 0) {
          run_generated_tokens_per_second =
              ((double)run_generated_token_count * 1000.0) /
              (double)run_decode_millis;
        }
        if (run_decode_loop_millis > 0 && run_generated_token_count > 0) {
          run_generated_loop_tokens_per_second =
              ((double)run_generated_token_count * 1000.0) /
              (double)run_decode_loop_millis;
        }
        if (run_decode_millis > 0 && run_decode_step_count > 0) {
          run_decode_millis_per_step =
              (double)run_decode_millis / (double)run_decode_step_count;
          run_decode_steps_per_second =
              ((double)run_decode_step_count * 1000.0) /
              (double)run_decode_millis;
        }
        if (run_decode_loop_millis > 0 && run_decode_step_count > 0) {
          run_decode_loop_millis_per_step =
              (double)run_decode_loop_millis / (double)run_decode_step_count;
          run_decode_loop_steps_per_second =
              ((double)run_decode_step_count * 1000.0) /
              (double)run_decode_loop_millis;
        }
        snprintf(response, sizeof(response),
                 "aqli_edge LiteRT native greedy decode completed "
                 "(promptBytes=%zu, inputPath=%s, inputPrompt=%s, "
                 "inputKind=%s, inputReadable=%s, inputBytes=%llu, "
                 "inputMessage=%s, "
                 "promptTokenCount=%d, "
                 "promptTokenLimit=%d, promptTruncated=%s, promptTokens=%s, "
                 "promptTokenTexts=%s, promptTextPreview=%s, "
                 "promptFormat=%s, seedToken=%d, "
                 "compiled=%d, invoked=%d, "
                 "decodeCache=%s, sessionPrepares=%llu, "
                 "sessionCacheHits=%llu, "
                 "decodeMillis=%llu, decodeSetupMillis=%llu, "
                 "decodeLoopMillis=%llu, decodeSteps=%d, "
                 "promptDecodeSteps=%d, generatedDecodeSteps=%d, "
                 "decodeMillisPerStep=%.2f, decodeStepsPerSecond=%.2f, "
                 "decodeLoopMillisPerStep=%.2f, "
                 "decodeLoopStepsPerSecond=%.2f, "
                 "generatedTokensPerSecond=%.2f, "
                 "generatedLoopTokensPerSecond=%.2f, "
                 "requestedGeneratedTokens=%d, "
                 "generationStopTokens=%s, generationStopSource=%s, "
                 "generatedTokenCount=%d, generatedTokens=%s, "
                 "generatedTokenTexts=%s, generatedTextPreview=%s, "
                 "generatedTextStatus=%s, "
                 "generatedStopped=%s, generatedStopToken=%d, "
                 "generatedStopTokenText=%s, "
                 "nextGreedyToken=%d, "
                 "nextTopTokens=%s, nextTopTokenTexts=%s, "
                 "topLogits=%s, logitsBytes=%llu, outputBytes=%llu, "
                 "tokenizer=%s, tokenizerStatus=%s, tokenizerMode=%s, "
                 "generationConfig=%s, "
                 "textFileCache=%s, tokenLookupCache=%s, "
                 "tokenTextCache=%s, tokenizerIndexCache=%s, "
                 "model=%s, decode=%s, "
                 "note=bounded greedy native continuation)",
                 strlen(prompt),
                 operation_input_path[0] == '\0' ? "none"
                                                  : operation_input_path,
                 escaped_operation_prompt_text[0] == '\0'
                     ? "none"
                     : escaped_operation_prompt_text,
                 operation_input.kind[0] == '\0' ? "none"
                                                  : operation_input.kind,
                 operation_input.readable ? "true" : "false",
                 operation_input.bytes,
                 escaped_operation_input_message[0] == '\0'
                     ? "none"
                     : escaped_operation_input_message,
                 prompt_token_count, prompt_token_limit,
                 prompt_truncated ? "true" : "false",
                 prompt_token_ids[0] == '\0' ? "unresolved" : prompt_token_ids,
                 prompt_token_texts[0] == '\0' ? "unresolved"
                                                : prompt_token_texts,
                 escaped_prompt_text_preview[0] == '\0'
                     ? "unresolved"
                     : escaped_prompt_text_preview,
                 prompt_format[0] == '\0' ? "unresolved" : prompt_format,
                 prompt_seed_token_id, run_compiled, run_invoked,
                 ran_prompt_seed_decode ? (run_decode_cache_hit ? "hit" : "miss")
                                        : "none",
                 slot->litert_decode_prepare_count,
                 slot->litert_decode_cache_hit_count,
                 run_decode_millis, run_decode_setup_millis,
                 run_decode_loop_millis, run_decode_step_count,
                 run_prompt_decode_step_count, run_generated_decode_step_count,
                 run_decode_millis_per_step, run_decode_steps_per_second,
                 run_decode_loop_millis_per_step,
                 run_decode_loop_steps_per_second,
                 run_generated_tokens_per_second,
                 run_generated_loop_tokens_per_second,
                 generation_token_count,
                 generation_stop_token_ids[0] == '\0' ? "fallback"
                                                       : generation_stop_token_ids,
                 generation_stop_source[0] == '\0' ? "fallback"
                                                    : generation_stop_source,
                 run_generated_token_count,
                 run_generated_token_ids[0] == '\0' ? "none"
                                                    : run_generated_token_ids,
                 run_generated_token_texts[0] == '\0'
                     ? "unresolved"
                     : run_generated_token_texts,
                 escaped_generated_text_preview[0] == '\0'
                     ? "unresolved"
                     : escaped_generated_text_preview,
                 run_generated_text_status,
                 run_generated_stop_token_id >= 0 ? "true" : "false",
                 run_generated_stop_token_id,
                 escaped_generated_stop_token_text[0] == '\0'
                     ? "none"
                     : escaped_generated_stop_token_text,
                 run_greedy_token_id, run_top_token_ids,
                 run_top_token_texts[0] == '\0'
                     ? "unresolved"
                     : run_top_token_texts,
                 run_top_logits, run_logits_bytes, run_output_bytes,
                 inspection.tokenizer_path[0] == '\0' ? "unresolved"
                                                       : inspection.tokenizer_path,
                 inspection.tokenizer_path[0] == '\0' ? "unresolved" : "ready",
                 inspection.tokenizer_path[0] == '\0' ? "unresolved"
                                                       : "companion-json",
                 escaped_generation_config_path[0] == '\0'
                     ? "unresolved"
                     : escaped_generation_config_path,
                 text_file_cache_summary[0] == '\0' ? "unresolved"
                                                     : text_file_cache_summary,
                 token_lookup_cache_summary[0] == '\0'
                     ? "unresolved"
                     : token_lookup_cache_summary,
                 token_text_cache_summary[0] == '\0'
                     ? "unresolved"
                     : token_text_cache_summary,
                 tokenizer_index_cache_summary[0] == '\0'
                     ? "unresolved"
                     : tokenizer_index_cache_summary,
                 slot->model_path, run_message);
        required = strlen(response) + 1;
        if (*inout_text_len < required) {
          *inout_text_len = required;
          set_error("output buffer is too small");
          return AQLI_EDGE_ERROR_BUFFER_TOO_SMALL;
        }
        memcpy(out_text, response, required);
        *inout_text_len = required;
        set_error(NULL);
        return AQLI_EDGE_OK;
      }
    }
    if (ready_status == AQLI_EDGE_ERROR_BACKEND_NOT_LINKED ||
        ready_status == AQLI_EDGE_ERROR_DELEGATE_NOT_READY) {
      snprintf(last_error, sizeof(last_error),
               "%s is not ready: %s", delegate == NULL ? slot->format
                                                       : delegate->name,
               probe_message);
    } else if (ready_status == AQLI_EDGE_ERROR_UNSUPPORTED_FEATURE) {
      snprintf(last_error, sizeof(last_error),
               "mobile runtime profile does not enable feature '%s'",
               required_feature);
    } else {
      set_error(probe_message);
    }
    return ready_status;
  }

  snprintf(response, sizeof(response),
           "aqli_edge native bridge accepted prompt "
           "(promptBytes=%zu, format=%s, mode=%s, inputPath=%s, "
           "inputPrompt=%s, "
           "inputKind=%s, inputReadable=%s, inputBytes=%llu, "
           "inputMessage=%s, voice=%s, "
           "output=%s, model=%s, delegate=%s, "
           "profile=%s)",
           strlen(prompt), slot->format, resolved_mode,
           operation_input_path[0] == '\0' ? "none" : operation_input_path,
           escaped_operation_prompt_text[0] == '\0'
               ? "none"
               : escaped_operation_prompt_text,
           operation_input.kind[0] == '\0' ? "none" : operation_input.kind,
           operation_input.readable ? "true" : "false", operation_input.bytes,
           escaped_operation_input_message[0] == '\0'
               ? "none"
               : escaped_operation_input_message,
           resolved_voice,
           resolved_output_path, slot->model_path,
           delegate == NULL ? "none" : delegate->name,
           AQLI_EDGE_BUILD_PROFILE);

  if (callback != NULL) {
    callback("[mock token 0]", 0, 0, user_data);
    callback("[mock token 1]", 1, 0, user_data);
    callback("", 1, 1, user_data);
  }

  required = strlen(response) + 1;
  if (out_text == NULL || *inout_text_len < required) {
    *inout_text_len = required;
    set_error("output buffer is too small");
    return AQLI_EDGE_ERROR_BUFFER_TOO_SMALL;
  } else {
    memcpy(out_text, response, required);
    *inout_text_len = required;
  }

  set_error(NULL);
  return AQLI_EDGE_OK;
}

int aqli_edge_runtime_run_operation(
    uint64_t handle, const char *prompt, const char *mode, const char *voice,
    const char *output_path, int max_generated_tokens, char *out_text,
    size_t *inout_text_len) {
  return aqli_edge_runtime_infer_impl(handle, prompt, mode, voice,
                                        output_path, max_generated_tokens,
                                        out_text, inout_text_len, NULL, NULL);
}

int aqli_edge_runtime_infer_with_options(
    uint64_t handle, const char *prompt, const char *mode, const char *voice,
    const char *output_path, int max_generated_tokens, char *out_text,
    size_t *inout_text_len) {
  return aqli_edge_runtime_run_operation(
      handle, prompt, mode, voice, output_path, max_generated_tokens, out_text,
      inout_text_len);
}

int aqli_edge_runtime_infer(uint64_t handle, const char *prompt,
                              const char *mode, const char *voice,
                              const char *output_path, char *out_text,
                              size_t *inout_text_len) {
  return aqli_edge_runtime_run_operation(
      handle, prompt, mode, voice, output_path, 0, out_text, inout_text_len);
}

int aqli_edge_runtime_infer_text(uint64_t handle, const char *prompt,
                                   char *out_text, size_t *inout_text_len) {
  return aqli_edge_runtime_infer(handle, prompt, "text", NULL, NULL,
                                   out_text, inout_text_len);
}


int aqli_edge_runtime_run_operation_streaming(
    uint64_t handle, const char *prompt, const char *mode, const char *voice,
    const char *output_path, int max_generated_tokens,
    aqli_edge_token_callback callback, void *user_data, char *out_text,
    size_t *inout_text_len) {
  return aqli_edge_runtime_infer_impl(handle, prompt, mode, voice,
                                        output_path, max_generated_tokens,
                                        out_text, inout_text_len, callback, user_data);
}
