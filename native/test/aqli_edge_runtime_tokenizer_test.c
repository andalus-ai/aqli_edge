#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if !defined(_WIN32)
#include <pthread.h>
#include <unistd.h>
#endif

#include "../src/aqli_edge_runtime.c"

static int expect_string(const char *label, const char *actual,
                         const char *expected) {
  if (actual == NULL || expected == NULL || strcmp(actual, expected) != 0) {
    fprintf(stderr, "%s mismatch\nexpected: [%s]\nactual:   [%s]\n", label,
            expected == NULL ? "(null)" : expected,
            actual == NULL ? "(null)" : actual);
    return 0;
  }
  return 1;
}

static int expect_contains(const char *label, const char *actual,
                           const char *needle) {
  if (actual == NULL || needle == NULL || strstr(actual, needle) == NULL) {
    fprintf(stderr, "%s missing [%s] in [%s]\n", label,
            needle == NULL ? "(null)" : needle,
            actual == NULL ? "(null)" : actual);
    return 0;
  }
  return 1;
}

#if !defined(_WIN32)
typedef struct {
  int worker_id;
  int failed;
} InspectionCacheWorker;

static void *inspection_cache_worker(void *opaque) {
  InspectionCacheWorker *worker = (InspectionCacheWorker *)opaque;
  int iteration;

  for (iteration = 0; iteration < 500; iteration++) {
    char format[64];
    char model_path[128];
    char marker[96];
    AqliEdgeModelInspection inspection;
    AqliEdgeModelInspection cached;

    snprintf(format, sizeof(format), "cache-test-%d", worker->worker_id);
    snprintf(model_path, sizeof(model_path), "memory://inspection-%d",
             worker->worker_id);
    snprintf(marker, sizeof(marker), "worker=%d iteration=%d",
             worker->worker_id, iteration);
    memset(&inspection, 0, sizeof(inspection));
    snprintf(inspection.message, sizeof(inspection.message), "%s", marker);
    inspection.checked = 1;

    store_model_inspection_cache(format, model_path,
                                 (unsigned long long)iteration,
                                 (long long)worker->worker_id, &inspection);
    memset(&cached, 0, sizeof(cached));
    if (cached_model_inspection(format, model_path,
                                (unsigned long long)iteration,
                                (long long)worker->worker_id, &cached) &&
        strcmp(cached.message, marker) != 0) {
      worker->failed = 1;
      return NULL;
    }
  }
  return NULL;
}

static int test_model_inspection_cache_concurrent_snapshots(void) {
  enum { WORKER_COUNT = 8 };
  pthread_t threads[WORKER_COUNT];
  InspectionCacheWorker workers[WORKER_COUNT];
  int i;

  for (i = 0; i < WORKER_COUNT; i++) {
    workers[i].worker_id = i;
    workers[i].failed = 0;
    if (pthread_create(&threads[i], NULL, inspection_cache_worker,
                       &workers[i]) != 0) {
      int j;
      for (j = 0; j < i; j++) {
        (void)pthread_join(threads[j], NULL);
      }
      fprintf(stderr, "failed to create inspection-cache worker %d\\n", i);
      return 0;
    }
  }
  for (i = 0; i < WORKER_COUNT; i++) {
    if (pthread_join(threads[i], NULL) != 0 || workers[i].failed) {
      fprintf(stderr, "inspection-cache worker %d failed\\n", i);
      return 0;
    }
  }
  return 1;
}
#endif

static int test_json_unicode_parsing(void) {
  char parsed[128];
  const char *after = parse_json_string(
      "\"\\u2581Hello\\n\\uD83D\\uDE00\\\\\\\"\"", parsed, sizeof(parsed));

  if (after == NULL) {
    fprintf(stderr, "unicode JSON parse returned NULL\n");
    return 0;
  }
  return expect_string("unicode JSON parse", parsed,
                       "\xE2\x96\x81"
                       "Hello\n"
                       "\xF0\x9F\x98\x80"
                       "\\\"");
}

static int test_describe_tokenizer_decodes_unicode_and_hex_bytes(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"<0xE2>\":200,"
      "\"<0x96>\":201,\"<0x81>\":202,\"<end>\":1}}}";
  char description[256];
  char text[128];

  describe_tokenizer_ids_from_content(content, "100,200,201,202,1",
                                      description, sizeof(description), text,
                                      sizeof(text));
  return expect_contains("token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("token description", description, "200=<0xE2>") &&
         expect_string("decoded token text", text, "Hello");
}

static int test_describe_tokenizer_decodes_byte_fallback_space(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"<0xE2>\":200,\"<0x96>\":201,"
      "\"<0x81>\":202,\"<0x41>\":203,\"<0x49>\":204,"
      "\"\\u2581edge\":100}}}";
  char description[256];
  char text[128];

  describe_tokenizer_ids_from_content(content, "200,201,202,203,204,100",
                                      description, sizeof(description), text,
                                      sizeof(text));
  return expect_contains("byte fallback token description", description,
                         "200=<0xE2>") &&
         expect_contains("byte fallback token description", description,
                         "204=<0x49>") &&
         expect_contains("byte fallback token description", description,
                         "100=\xE2\x96\x81"
                         "edge") &&
         expect_string("byte fallback decoded text", text, "AI edge");
}

static int test_describe_tokenizer_decodes_repeated_gpt_markers(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"Hello\":10,\"\\u010A\\u010A\":11,"
      "\"\\u0120world\":12,\"\\u010A\\u0120again\":13,"
      "\"\\u0120\\u0120wide\":14}}}";
  char description[256];
  char text[128];

  describe_tokenizer_ids_from_content(content, "10,11,12,13,14", description,
                                      sizeof(description), text, sizeof(text));
  return expect_contains("gpt marker token description", description,
                         "11=\xC4\x8A\xC4\x8A") &&
         expect_contains("gpt marker token description", description,
                         "12=\xC4\xA0"
                         "world") &&
         expect_contains("gpt marker token description", description,
                         "14=\xC4\xA0\xC4\xA0"
                         "wide") &&
         expect_string("gpt marker decoded text", text,
                       "Hello\n\n world\n again  wide");
}

static int test_describe_tokenizer_decodes_array_vocab(void) {
  const char *content =
      "{\"model\":{\"type\":\"Unigram\",\"vocab\":[[\"<bos>\",0.0],"
      "[\"<|turn>\",0.0],[\"user\",0.0],[\"\\u2581Hello\",-1.0],"
      "[\"\\u2581world\",-2.0],[\"<turn|>\",0.0],[\"model\",0.0],"
      "[\"<eos>\",0.0]]}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;
  int eos_id = -1;
  int world_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "3,4,7", description, sizeof(description), text, sizeof(text),
      0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("array vocab token description", description,
                         "3=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("array vocab token description", description,
                         "4=\xE2\x96\x81"
                         "world") &&
         expect_contains("array vocab token description", description,
                         "7=<eos>") &&
         expect_string("array vocab generated text", text, "Hello world") &&
         stop_id == 7 && expect_string("array vocab stop token", stop_text,
                                       "<eos>") &&
         lookup_token_id_in_tokenizer_content(content, "<eos>", &eos_id) &&
         eos_id == 7 &&
         lookup_token_id_in_tokenizer_content(content,
                                              "\xE2\x96\x81"
                                              "world",
                                              &world_id) &&
         world_id == 4;
}

static int test_describe_tokenizer_decodes_added_tokens(void) {
  const char *content =
      "{\"added_tokens\":[{\"id\":2,\"content\":\"<bos>\"},"
      "{\"id\":1,\"content\":\"<eos>\"}],"
      "\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;
  int eos_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,1,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("added token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("added token description", description, "1=<eos>") &&
         !strstr(description, "101=") &&
         expect_string("added token generated text", text, "Hello") &&
         stop_id == 1 &&
         expect_string("added token stop token", stop_text, "<eos>") &&
         lookup_token_id_in_tokenizer_content(content, "<eos>", &eos_id) &&
         eos_id == 1;
}

static int test_describe_tokenizer_decodes_added_tokens_decoder(void) {
  const char *content =
      "{\"added_tokens_decoder\":{\"2\":{\"content\":\"<bos>\","
      "\"special\":true},\"1\":{\"content\":\"<eos>\",\"special\":true}},"
      "\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;
  int eos_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,1,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("decoder added token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("decoder added token description", description,
                         "1=<eos>") &&
         !strstr(description, "101=") &&
         expect_string("decoder added token generated text", text, "Hello") &&
         stop_id == 1 &&
         expect_string("decoder added token stop token", stop_text, "<eos>") &&
         lookup_token_id_in_tokenizer_content(content, "<eos>", &eos_id) &&
         eos_id == 1;
}

static int test_tokenizer_index_search_preserves_added_token_precedence(void) {
  const char *content =
      "{\"added_tokens\":[{\"id\":7,\"content\":\"same\"}],"
      "\"model\":{\"vocab\":{\"same\":3,\"old\":7}}}";
  int same_id = -1;
  int old_id = -1;
  char description[128];
  char text[64];
  int ok;

  clear_tokenizer_text_cache();
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;

  describe_tokenizer_ids_from_content_options(
      content, "7", description, sizeof(description), text, sizeof(text), 0);
  ok = lookup_token_id_in_tokenizer_content(content, "same", &same_id) &&
       same_id == 7 &&
       lookup_token_id_in_tokenizer_content(content, "old", &old_id) &&
       old_id == 7 &&
       expect_contains("tokenizer index duplicate id description",
                       description, "7=same") &&
       strstr(description, "7=old") == NULL &&
       expect_string("tokenizer index duplicate id text", text, "same") &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_hits >= 2 && tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "tokenizer index precedence mismatch: same=%d old=%d "
            "description=[%s] text=[%s] index_hits=%llu "
            "index_misses=%llu index_builds=%llu index_evictions=%llu\n",
            same_id, old_id, description, text, tokenizer_index_cache_hits,
            tokenizer_index_cache_misses, tokenizer_index_cache_builds,
            tokenizer_index_cache_evictions);
  }
  return ok;
}

static int test_prompt_word_token_skips_oversized_candidates(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Summ\":146231,\"arize\":9123,"
      "\"\\u2581edge\":7377}}}";
  size_t max_token_bytes;
  int token_id = -1;
  char token_text[160] = "unchanged";
  int resolved;
  int ok;

  clear_tokenizer_text_cache();
  token_id_lookup_cache_hits = 0;
  token_id_lookup_cache_misses = 0;
  token_id_lookup_cache_stores = 0;
  token_id_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;

  max_token_bytes = tokenizer_index_max_token_bytes(content);
  resolved = resolve_prompt_word_token(
      content, NULL, NULL, "Supercalifragilistic", &token_id, token_text,
      sizeof(token_text), max_token_bytes);

  ok = max_token_bytes == strlen("\xE2\x96\x81"
                                 "Summ") &&
       !resolved && token_id == -1 &&
       expect_string("oversized word token unchanged", token_text,
                     "unchanged") &&
       token_id_lookup_cache_hits == 0 && token_id_lookup_cache_misses == 0 &&
       token_id_lookup_cache_stores == 0 &&
       token_id_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "oversized word candidate mismatch: max=%zu resolved=%d id=%d "
            "token=[%s] hits=%llu misses=%llu stores=%llu evictions=%llu "
            "index_hits=%llu index_misses=%llu index_builds=%llu "
            "index_evictions=%llu\n",
            max_token_bytes, resolved, token_id, token_text,
            token_id_lookup_cache_hits, token_id_lookup_cache_misses,
            token_id_lookup_cache_stores, token_id_lookup_cache_evictions,
            tokenizer_index_cache_hits, tokenizer_index_cache_misses,
            tokenizer_index_cache_builds, tokenizer_index_cache_evictions);
  }
  return ok;
}

static int test_prompt_word_token_deduplicates_case_variants(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"abcdefghijklmnop\":1}}}";
  size_t max_token_bytes;
  int token_id = -1;
  char token_text[160] = "unchanged";
  int resolved;
  int ok;

  clear_tokenizer_text_cache();
  token_id_lookup_cache_hits = 0;
  token_id_lookup_cache_misses = 0;
  token_id_lookup_cache_stores = 0;
  token_id_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;

  max_token_bytes = tokenizer_index_max_token_bytes(content);
  resolved = resolve_prompt_word_token(
      content, NULL, NULL, "where", &token_id, token_text,
      sizeof(token_text), max_token_bytes);

  ok = max_token_bytes == strlen("abcdefghijklmnop") && !resolved &&
       token_id == -1 &&
       expect_string("deduplicated word token unchanged", token_text,
                     "unchanged") &&
       token_id_lookup_cache_hits == 0 && token_id_lookup_cache_misses == 4 &&
       token_id_lookup_cache_stores == 4 &&
       token_id_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "word candidate dedupe mismatch: max=%zu resolved=%d id=%d "
            "token=[%s] hits=%llu misses=%llu stores=%llu evictions=%llu "
            "index_hits=%llu index_misses=%llu index_builds=%llu "
            "index_evictions=%llu\n",
            max_token_bytes, resolved, token_id, token_text,
            token_id_lookup_cache_hits, token_id_lookup_cache_misses,
            token_id_lookup_cache_stores, token_id_lookup_cache_evictions,
            tokenizer_index_cache_hits, tokenizer_index_cache_misses,
            tokenizer_index_cache_builds, tokenizer_index_cache_evictions);
  }
  return ok;
}

static int test_prompt_word_token_skips_truncated_case_variants(void) {
  char long_word[150];
  char truncated_lower[128];
  char content[256];
  size_t max_token_bytes;
  int token_id = -1;
  char token_text[160] = "unchanged";
  int resolved;
  int ok;

  memset(long_word, 'A', sizeof(long_word) - 1);
  long_word[sizeof(long_word) - 1] = '\0';
  memset(truncated_lower, 'a', sizeof(truncated_lower) - 1);
  truncated_lower[sizeof(truncated_lower) - 1] = '\0';
  snprintf(content, sizeof(content), "{\"model\":{\"vocab\":{\"%s\":42}}}",
           truncated_lower);

  clear_tokenizer_text_cache();
  token_id_lookup_cache_hits = 0;
  token_id_lookup_cache_misses = 0;
  token_id_lookup_cache_stores = 0;
  token_id_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;

  max_token_bytes = tokenizer_index_max_token_bytes(content);
  resolved = resolve_prompt_word_token(content, NULL, NULL, long_word,
                                       &token_id, token_text,
                                       sizeof(token_text), max_token_bytes);

  ok = max_token_bytes == strlen(truncated_lower) && !resolved &&
       token_id == -1 &&
       expect_string("truncated case variant token unchanged", token_text,
                     "unchanged") &&
       token_id_lookup_cache_hits == 0 && token_id_lookup_cache_misses == 0 &&
       token_id_lookup_cache_stores == 0 &&
       token_id_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "truncated case variant mismatch: max=%zu resolved=%d id=%d "
            "token=[%s] hits=%llu misses=%llu stores=%llu evictions=%llu "
            "index_hits=%llu index_misses=%llu index_builds=%llu "
            "index_evictions=%llu\n",
            max_token_bytes, resolved, token_id, token_text,
            token_id_lookup_cache_hits, token_id_lookup_cache_misses,
            token_id_lookup_cache_stores, token_id_lookup_cache_evictions,
            tokenizer_index_cache_hits, tokenizer_index_cache_misses,
            tokenizer_index_cache_builds, tokenizer_index_cache_evictions);
  }
  return ok;
}

static int test_prompt_word_scan_consumes_oversized_word(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581tailtailtailtailtailtail\":91}}}";
  const char *tail = "tailtailtailtailtailtail";
  char prompt[192];
  char ids[64] = "";
  char texts[128] = "";
  int32_t token_values[4] = {0};
  size_t prefix_len = AQLI_EDGE_PROMPT_WORD_BYTES - 1;
  size_t max_token_bytes;
  int count = 0;
  int seed = 0;
  int truncated = 0;
  int appended;
  int ok;

  memset(prompt, 'A', prefix_len);
  snprintf(prompt + prefix_len, sizeof(prompt) - prefix_len, "%s", tail);

  clear_tokenizer_text_cache();
  max_token_bytes = tokenizer_index_max_token_bytes(content);
  appended = append_prompt_word_tokens_preview(
      content, NULL, NULL, prompt, ids, sizeof(ids), texts, sizeof(texts),
      token_values, sizeof(token_values) / sizeof(token_values[0]), &count, 4,
      0, &seed, &truncated, max_token_bytes);

  ok = appended == 0 && count == 0 && seed == 0 && truncated == 1 &&
       ids[0] == '\0' && texts[0] == '\0' && token_values[0] == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "oversized word scan mismatch: appended=%d count=%d seed=%d "
            "truncated=%d ids=[%s] texts=[%s] first=%d max=%zu\n",
            appended, count, seed, truncated, ids, texts, token_values[0],
            max_token_bytes);
  }
  return ok;
}

static int test_prompt_subword_uses_tokenizer_max_token_length(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Summ\":146231,\"arize\":9123,"
      "\"\\u2581edge\":7377}}}";
  size_t max_token_bytes;
  size_t consumed = 99;
  int token_id = -1;
  char token_text[160] = "unchanged";
  int resolved;
  int ok;

  clear_tokenizer_text_cache();
  token_id_lookup_cache_hits = 0;
  token_id_lookup_cache_misses = 0;
  token_id_lookup_cache_stores = 0;
  token_id_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;

  max_token_bytes = tokenizer_index_max_token_bytes(content);
  resolved = resolve_prompt_subword_token(
      content, NULL, NULL, "Supercalifragilistic", 0, 1, &token_id,
      token_text, sizeof(token_text), max_token_bytes, &consumed);

  ok = max_token_bytes == strlen("\xE2\x96\x81"
                                 "Summ") &&
       !resolved && token_id == -1 && consumed == 0 &&
       token_id_lookup_cache_hits == 0 && token_id_lookup_cache_misses == 11 &&
       token_id_lookup_cache_stores == 11 &&
       token_id_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "subword max length cap mismatch: max=%zu resolved=%d id=%d "
            "consumed=%zu token=[%s] hits=%llu misses=%llu stores=%llu "
            "evictions=%llu index_hits=%llu index_misses=%llu "
            "index_builds=%llu index_evictions=%llu\n",
            max_token_bytes, resolved, token_id, consumed, token_text,
            token_id_lookup_cache_hits, token_id_lookup_cache_misses,
            token_id_lookup_cache_stores, token_id_lookup_cache_evictions,
            tokenizer_index_cache_hits, tokenizer_index_cache_misses,
            tokenizer_index_cache_builds, tokenizer_index_cache_evictions);
  }
  return ok;
}

static int test_prompt_token_candidate_skips_vocab_rescan_after_indexed_miss(
    void) {
  const char *content = "{\"model\":{\"vocab\":{\"present\":1}}}";
  const char *fallback_vocab = "{\"ghost\":42}";
  const char *fallback_start = fallback_vocab + 1;
  const char *fallback_end = fallback_vocab + strlen(fallback_vocab) - 1;
  int indexed_id = -1;
  int fallback_id = -1;
  char indexed_token[64] = "unchanged";
  char fallback_token[64] = "";
  int indexed_found;
  int fallback_found;
  int ok;

  clear_tokenizer_text_cache();
  token_id_lookup_cache_hits = 0;
  token_id_lookup_cache_misses = 0;
  token_id_lookup_cache_stores = 0;
  token_id_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;

  indexed_found = try_prompt_token_candidate(
      content, fallback_start, fallback_end, "ghost", &indexed_id,
      indexed_token, sizeof(indexed_token));
  fallback_found = try_prompt_token_candidate(
      NULL, fallback_start, fallback_end, "ghost", &fallback_id,
      fallback_token, sizeof(fallback_token));

  ok = !indexed_found && indexed_id == -1 &&
       expect_string("indexed miss token unchanged", indexed_token,
                     "unchanged") &&
       fallback_found && fallback_id == 42 &&
       expect_string("fallback token", fallback_token, "ghost") &&
       token_id_lookup_cache_hits == 0 && token_id_lookup_cache_misses == 1 &&
       token_id_lookup_cache_stores == 1 &&
       token_id_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "prompt candidate indexed miss mismatch: indexed=%d/%d/%s "
            "fallback=%d/%d/%s hits=%llu misses=%llu stores=%llu "
            "evictions=%llu index_hits=%llu index_misses=%llu "
            "index_builds=%llu index_evictions=%llu\n",
            indexed_found, indexed_id, indexed_token, fallback_found,
            fallback_id, fallback_token, token_id_lookup_cache_hits,
            token_id_lookup_cache_misses, token_id_lookup_cache_stores,
            token_id_lookup_cache_evictions, tokenizer_index_cache_hits,
            tokenizer_index_cache_misses, tokenizer_index_cache_builds,
            tokenizer_index_cache_evictions);
  }
  return ok;
}

static int test_generated_preview_stops_at_control_token(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"<turn|>\":106,"
      "\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,106,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("generated token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("generated token description", description,
                         "106=<turn|>") &&
         !strstr(description, "101=") &&
         expect_string("generated text stops before control", text, "Hello") &&
         stop_id == 106 &&
         expect_string("generated stop token text", stop_text, "<turn|>");
}

static int test_generated_preview_stops_at_explicit_stop_token(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"\\u2581STOP\":999,"
      "\"\\u2581World\":101}}}";
  int32_t stop_ids[] = {999};
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,999,101", description, sizeof(description), text,
      sizeof(text), 0, 1, stop_ids, sizeof(stop_ids) / sizeof(stop_ids[0]),
      &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("explicit stop token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("explicit stop token description", description,
                         "999=\xE2\x96\x81"
                         "STOP") &&
         !strstr(description, "101=") &&
         expect_string("generated text stops before explicit stop", text,
                       "Hello") &&
         stop_id == 999 &&
         expect_string("explicit stop token text", stop_text,
                       "\xE2\x96\x81"
                       "STOP");
}

static int test_generated_preview_stops_at_unknown_explicit_stop_token(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"\\u2581World\":101}}}";
  int32_t stop_ids[] = {999};
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,999,101", description, sizeof(description), text,
      sizeof(text), 0, 1, stop_ids, sizeof(stop_ids) / sizeof(stop_ids[0]),
      &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("unknown explicit stop token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         !strstr(description, "101=") &&
         expect_string("generated text stops before unknown explicit stop", text,
                       "Hello") &&
         stop_id == 999 && expect_string("unknown explicit stop token text",
                                         stop_text, "");
}

static int test_generated_preview_skips_bracket_special_tokens(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"[UNK]\":0,"
      "\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,0,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("bracket special token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("bracket special token description", description,
                         "0=[UNK]") &&
         expect_contains("bracket special token description", description,
                         "101=\xE2\x96\x81"
                         "World") &&
         expect_string("bracket special generated text", text,
                       "Hello World") &&
         stop_id == -1 &&
         expect_string("bracket special stop token text", stop_text, "");
}

static int test_generated_preview_stops_at_bracket_eos_token(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"\\u2581Hello\":100,\"[EOS]\":1,"
      "\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,1,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("bracket eos token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("bracket eos token description", description,
                         "1=[EOS]") &&
         !strstr(description, "101=") &&
         expect_string("bracket eos generated text", text, "Hello") &&
         stop_id == 1 &&
         expect_string("bracket eos stop token text", stop_text, "[EOS]");
}

static int test_generated_preview_skips_added_tokens_marked_special(void) {
  const char *content =
      "{\"added_tokens\":[{\"id\":77,\"content\":\"[CUSTOM]\","
      "\"special\":true}],"
      "\"model\":{\"vocab\":{\"\\u2581Hello\":100,"
      "\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,77,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("added special token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("added special token description", description,
                         "77=[CUSTOM]") &&
         expect_contains("added special token description", description,
                         "101=\xE2\x96\x81"
                         "World") &&
         expect_string("added special generated text", text, "Hello World") &&
         stop_id == -1 &&
         expect_string("added special stop token text", stop_text, "");
}

static int test_generated_preview_skips_added_tokens_decoder_marked_special(
    void) {
  const char *content =
      "{\"added_tokens_decoder\":{\"88\":{\"content\":\"[CUSTOM_DECODER]\","
      "\"special\":true}},"
      "\"model\":{\"vocab\":{\"\\u2581Hello\":100,"
      "\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,88,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  return expect_contains("decoder special token description", description,
                         "100=\xE2\x96\x81"
                         "Hello") &&
         expect_contains("decoder special token description", description,
                         "88=[CUSTOM_DECODER]") &&
         expect_contains("decoder special token description", description,
                         "101=\xE2\x96\x81"
                         "World") &&
         expect_string("decoder special generated text", text,
                       "Hello World") &&
         stop_id == -1 &&
         expect_string("decoder special stop token text", stop_text, "");
}

static int test_generated_preview_reuses_indexed_special_metadata(void) {
  const char *content =
      "{\"added_tokens\":[{\"id\":77,\"content\":\"[CUSTOM]\","
      "\"special\":true}],"
      "\"model\":{\"vocab\":{\"\\u2581Hello\":100,"
      "\"\\u2581World\":101}}}";
  char description[256];
  char text[128];
  char stop_text[64];
  int stop_id = -1;
  int ok;

  clear_tokenizer_text_cache();
  token_text_lookup_cache_hits = 0;
  token_text_lookup_cache_misses = 0;
  token_text_lookup_cache_stores = 0;
  token_text_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;

  describe_tokenizer_ids_from_content_options_ext(
      content, "100,77,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));
  describe_tokenizer_ids_from_content_options_ext(
      content, "100,77,101", description, sizeof(description), text,
      sizeof(text), 0, 1, NULL, 0, &stop_id, stop_text, sizeof(stop_text));

  ok = expect_contains("indexed special token description", description,
                       "77=[CUSTOM]") &&
       expect_string("indexed special generated text", text, "Hello World") &&
       stop_id == -1 && expect_string("indexed special stop token", stop_text,
                                      "") &&
       token_text_lookup_cache_hits == 3 &&
       token_text_lookup_cache_misses == 3 &&
       token_text_lookup_cache_stores == 3 &&
       token_text_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_hits == 2 &&
       tokenizer_index_cache_evictions == 0;
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "indexed special metadata reuse mismatch: description=[%s] "
            "text=[%s] stop=%d/%s text_hits=%llu text_misses=%llu "
            "text_stores=%llu text_evictions=%llu index_hits=%llu "
            "index_misses=%llu index_builds=%llu index_evictions=%llu\n",
            description, text, stop_id, stop_text, token_text_lookup_cache_hits,
            token_text_lookup_cache_misses, token_text_lookup_cache_stores,
            token_text_lookup_cache_evictions, tokenizer_index_cache_hits,
            tokenizer_index_cache_misses, tokenizer_index_cache_builds,
            tokenizer_index_cache_evictions);
  }
  return ok;
}

static int test_generated_text_status_classifies_preview_quality(void) {
  return expect_string("generated text status text",
                       generated_text_status("Hello", 1, "/tmp/tokenizer.json",
                                             -1),
                       "text") &&
         expect_string("generated text status empty stop",
                       generated_text_status("", 1, "/tmp/tokenizer.json", 106),
                       "empty-stop") &&
         expect_string("generated text status tokenizer unresolved",
                       generated_text_status("", 3, "", -1),
                       "tokenizer-unresolved") &&
         expect_string("generated text status empty",
                       generated_text_status("", 2, "/tmp/tokenizer.json", -1),
                       "empty") &&
         expect_string("generated text status none",
                       generated_text_status("", 0, "/tmp/tokenizer.json", -1),
                       "none");
}

static int test_generated_token_id_stop_detection(void) {
  int32_t explicit_stops[] = {999, 1001};

  return generated_token_id_is_stop(106, NULL, 0) &&
         generated_token_id_is_stop(1, NULL, 0) &&
         !generated_token_id_is_stop(107, NULL, 0) &&
         generated_token_id_is_stop(999, explicit_stops,
                                    sizeof(explicit_stops) /
                                        sizeof(explicit_stops[0])) &&
         !generated_token_id_is_stop(106, explicit_stops,
                                     sizeof(explicit_stops) /
                                         sizeof(explicit_stops[0]));
}

static int test_litert_generation_token_count_clamps(void) {
  return resolve_litert_generation_token_count(0) ==
             AQLI_EDGE_LITERT_DEFAULT_GENERATED_TOKENS &&
         resolve_litert_generation_token_count(-8) ==
             AQLI_EDGE_LITERT_DEFAULT_GENERATED_TOKENS &&
         resolve_litert_generation_token_count(12) == 12 &&
         resolve_litert_generation_token_count(99) ==
             AQLI_EDGE_LITERT_MAX_GENERATED_TOKENS;
}

static int test_describe_prompt_preview_skips_chat_wrapper(void) {
  const char *content =
      "{\"model\":{\"vocab\":{\"<bos>\":2,\"<|turn>\":105,"
      "\"<turn|>\":106,\"user\":2364,\"model\":4368,"
      "\"\\u2581what\":100,\"\\u2581model\":101}}}";
  char text[128];

  describe_tokenizer_ids_from_content_options(
      content, "2,105,2364,100,101,106,105,4368", NULL, 0, text,
      sizeof(text), 1);
  return expect_string("prompt preview text", text, "what model");
}

static int write_temp_tokenizer(char *path, size_t path_len) {
#if defined(_WIN32)
  (void)path;
  (void)path_len;
  return 0;
#else
  int fd;
  FILE *file;

  snprintf(path, path_len, "/tmp/aqli_edge_tokenizer_test_XXXXXX");
  fd = mkstemp(path);
  if (fd < 0) {
    perror("mkstemp");
    return 0;
  }
  file = fdopen(fd, "wb");
  if (file == NULL) {
    perror("fdopen");
    close(fd);
    unlink(path);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"\\u2581where\":1298,\"\\u2581is\":563,"
        "\"\\u2581Indonesia\":4242,\"?\":77,\"<bos>\":2,\"<|turn>\":105,"
        "\"<turn|>\":106,\"user\":2364,\"model\":4368}}}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_cache_probe_tokenizer(const char *path, int where_id,
                                       const char *extra_vocab_entry) {
#if defined(_WIN32)
  (void)path;
  (void)where_id;
  (void)extra_vocab_entry;
  return 0;
#else
  FILE *file;

  if (path == NULL || path[0] == '\0') {
    return 0;
  }
  file = fopen(path, "wb");
  if (file == NULL) {
    perror("fopen cache probe tokenizer");
    return 0;
  }
  fprintf(file,
          "{\"model\":{\"vocab\":{\"\\u2581where\":%d,\"\\u2581is\":563,"
          "\"\\u2581Indonesia\":4242,\"<bos>\":2,\"<|turn>\":105,"
          "\"<turn|>\":106,\"user\":2364,\"model\":4368%s}}}",
          where_id, extra_vocab_entry == NULL ? "" : extra_vocab_entry);
  fclose(file);
  return 1;
#endif
}

static int write_cache_probe_text_file(const char *path, const char *content) {
#if defined(_WIN32)
  (void)path;
  (void)content;
  return 0;
#else
  FILE *file;

  if (path == NULL || path[0] == '\0' || content == NULL) {
    return 0;
  }
  file = fopen(path, "wb");
  if (file == NULL) {
    perror("fopen cache probe text file");
    return 0;
  }
  fputs(content, file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_array_tokenizer(char *path, size_t path_len) {
#if defined(_WIN32)
  (void)path;
  (void)path_len;
  return 0;
#else
  int fd;
  FILE *file;

  snprintf(path, path_len, "/tmp/aqli_edge_array_tokenizer_test_XXXXXX");
  fd = mkstemp(path);
  if (fd < 0) {
    perror("mkstemp array tokenizer");
    return 0;
  }
  file = fdopen(fd, "wb");
  if (file == NULL) {
    perror("fdopen array tokenizer");
    close(fd);
    unlink(path);
    return 0;
  }
  fputs("{\"model\":{\"type\":\"Unigram\",\"vocab\":[[\"<bos>\",0.0],"
        "[\"<|turn>\",0.0],[\"user\",0.0],[\"\\u2581where\",-1.0],"
        "[\"\\u2581is\",-2.0],[\"\\u2581Indonesia\",-3.0],"
        "[\"<turn|>\",0.0],[\"model\",0.0]]}}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_added_tokens_tokenizer(char *path, size_t path_len) {
#if defined(_WIN32)
  (void)path;
  (void)path_len;
  return 0;
#else
  int fd;
  FILE *file;

  snprintf(path, path_len, "/tmp/aqli_edge_added_tokenizer_test_XXXXXX");
  fd = mkstemp(path);
  if (fd < 0) {
    perror("mkstemp added tokenizer");
    return 0;
  }
  file = fdopen(fd, "wb");
  if (file == NULL) {
    perror("fdopen added tokenizer");
    close(fd);
    unlink(path);
    return 0;
  }
  fputs("{\"added_tokens\":[{\"id\":2,\"content\":\"<bos>\"},"
        "{\"id\":105,\"content\":\"<start_of_turn>\"},"
        "{\"id\":106,\"content\":\"<end_of_turn>\"}],"
        "\"model\":{\"vocab\":{\"user\":2364,\"model\":4368,"
        "\"\\u2581where\":1298,\"\\u2581is\":563,"
        "\"\\u2581Indonesia\":4242}}}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_added_tokens_decoder_tokenizer(char *path,
                                                     size_t path_len) {
#if defined(_WIN32)
  (void)path;
  (void)path_len;
  return 0;
#else
  int fd;
  FILE *file;

  snprintf(path, path_len,
           "/tmp/aqli_edge_added_decoder_tokenizer_test_XXXXXX");
  fd = mkstemp(path);
  if (fd < 0) {
    perror("mkstemp added decoder tokenizer");
    return 0;
  }
  file = fdopen(fd, "wb");
  if (file == NULL) {
    perror("fdopen added decoder tokenizer");
    close(fd);
    unlink(path);
    return 0;
  }
  fputs("{\"added_tokens_decoder\":{\"2\":{\"content\":\"<bos>\","
        "\"special\":true},\"105\":{\"content\":\"<start_of_turn>\","
        "\"special\":true},\"106\":{\"content\":\"<end_of_turn>\","
        "\"special\":true},\"1\":{\"content\":\"<eos>\",\"special\":true}},"
        "\"model\":{\"vocab\":{\"user\":2364,\"model\":4368,"
        "\"\\u2581where\":1298,\"\\u2581is\":563,"
        "\"\\u2581Indonesia\":4242}}}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_tokenizer_bundle(char *dir, size_t dir_len,
                                       char *tokenizer_path,
                                       size_t tokenizer_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)tokenizer_path;
  (void)tokenizer_path_len;
  return 0;
#else
  FILE *file;
  char generation_config_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_tokenizer_bundle_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp");
    return 0;
  }
  snprintf(tokenizer_path, tokenizer_path_len, "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen tokenizer");
    rmdir(dir);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<turn|>\":106,\"<eos>\":1}}}", file);
  fclose(file);

  snprintf(generation_config_path, sizeof(generation_config_path),
           "%s/generation_config.json", dir);
  file = fopen(generation_config_path, "wb");
  if (file == NULL) {
    perror("fopen generation config");
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"eos_token_id\":[999,106],\"stop_token_ids\":[1001]}", file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_tokenizer_special_bundle(char *dir, size_t dir_len,
                                               char *tokenizer_path,
                                               size_t tokenizer_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)tokenizer_path;
  (void)tokenizer_path_len;
  return 0;
#else
  FILE *file;
  char tokenizer_config_path[512];
  char special_tokens_map_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_tokenizer_special_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp special tokenizer");
    return 0;
  }
  snprintf(tokenizer_path, tokenizer_path_len, "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen special tokenizer");
    rmdir(dir);
    return 0;
  }
  fputs("{\"added_tokens_decoder\":{\"501\":{\"content\":\"<custom_end>\","
        "\"special\":true},\"502\":{\"content\":\"<extra_stop>\","
        "\"special\":true}},\"model\":{\"vocab\":{}}}",
        file);
  fclose(file);

  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  file = fopen(tokenizer_config_path, "wb");
  if (file == NULL) {
    perror("fopen tokenizer config");
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"eos_token\":{\"content\":\"<custom_end>\"}}", file);
  fclose(file);

  snprintf(special_tokens_map_path, sizeof(special_tokens_map_path),
           "%s/special_tokens_map.json", dir);
  file = fopen(special_tokens_map_path, "wb");
  if (file == NULL) {
    perror("fopen special tokens map");
    unlink(tokenizer_config_path);
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"additional_special_tokens\":[\"<extra_stop>\"]}", file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_generation_config_bundle(char *dir, size_t dir_len,
                                               char *model_path,
                                               size_t model_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)model_path;
  (void)model_path_len;
  return 0;
#else
  FILE *file;
  char generation_config_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_generation_config_bundle_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp");
    return 0;
  }
  snprintf(model_path, model_path_len, "%s/model.litertlm", dir);
  file = fopen(model_path, "wb");
  if (file == NULL) {
    perror("fopen model");
    rmdir(dir);
    return 0;
  }
  fputs("model", file);
  fclose(file);

  snprintf(generation_config_path, sizeof(generation_config_path),
           "%s/generation_config.json", dir);
  file = fopen(generation_config_path, "wb");
  if (file == NULL) {
    perror("fopen generation config");
    unlink(model_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"eos_token_id\":999,\"stop_token_ids\":[1001]}", file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_byte_fallback_tokenizer(char *path, size_t path_len) {
#if defined(_WIN32)
  (void)path;
  (void)path_len;
  return 0;
#else
  int fd;
  FILE *file;

  snprintf(path, path_len, "/tmp/aqli_edge_tokenizer_test_XXXXXX");
  fd = mkstemp(path);
  if (fd < 0) {
    perror("mkstemp");
    return 0;
  }
  file = fdopen(fd, "wb");
  if (file == NULL) {
    perror("fdopen");
    close(fd);
    unlink(path);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<bos>\":2,\"<|turn>\":105,"
        "\"<turn|>\":106,\"user\":2364,\"model\":4368,"
        "\"\\u2581edge\":7377,\"<0xE2>\":464,\"<0x96>\":388,"
        "\"<0x81>\":367,\"<0x41>\":303,\"<0x49>\":311,"
        "\"<0x3F>\":333,\"<0x0A>\":334}}}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_subword_tokenizer(char *path, size_t path_len) {
#if defined(_WIN32)
  (void)path;
  (void)path_len;
  return 0;
#else
  int fd;
  FILE *file;

  snprintf(path, path_len, "/tmp/aqli_edge_tokenizer_test_XXXXXX");
  fd = mkstemp(path);
  if (fd < 0) {
    perror("mkstemp");
    return 0;
  }
  file = fdopen(fd, "wb");
  if (file == NULL) {
    perror("fdopen");
    close(fd);
    unlink(path);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<bos>\":2,\"<|turn>\":105,"
        "\"<turn|>\":106,\"user\":2364,\"model\":4368,"
        "\"\\u2581Summ\":146231,\"arize\":9123,"
        "\"\\u2581edge\":7377}}}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_truncation_tokenizer(char *path, size_t path_len) {
#if defined(_WIN32)
  (void)path;
  (void)path_len;
  return 0;
#else
  int fd;
  FILE *file;

  snprintf(path, path_len, "/tmp/aqli_edge_tokenizer_test_XXXXXX");
  fd = mkstemp(path);
  if (fd < 0) {
    perror("mkstemp");
    return 0;
  }
  file = fdopen(fd, "wb");
  if (file == NULL) {
    perror("fdopen");
    close(fd);
    unlink(path);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<bos>\":2,\"<|turn>\":105,"
        "\"<turn|>\":106,\"user\":2364,\"model\":4368,"
        "\"\\u2581one\":1001,\"\\u2581two\":1002,"
        "\"\\u2581three\":1003,\"\\u2581four\":1004,"
        "\"\\u2581five\":1005,\"\\u2581six\":1006,"
        "\"\\u2581seven\":1007,\"\\u2581eight\":1008,"
        "\"\\u2581nine\":1009,\"\\u2581ten\":1010,"
        "\"\\u2581eleven\":1011,\"\\u2581twelve\":1012,"
        "\"\\u2581thirteen\":1013,\"\\u2581fourteen\":1014,"
        "\"\\u2581fifteen\":1015,\"\\u2581sixteen\":1016,"
        "\"\\u2581seventeen\":1017,\"\\u2581eighteen\":1018,"
        "\"\\u2581nineteen\":1019,\"\\u2581twenty\":1020}}}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_chat_template_tokenizer_bundle(char *dir, size_t dir_len,
                                                     char *tokenizer_path,
                                                     size_t tokenizer_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)tokenizer_path;
  (void)tokenizer_path_len;
  return 0;
#else
  FILE *file;
  char tokenizer_config_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_chat_template_tokenizer_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp chat template tokenizer");
    return 0;
  }
  snprintf(tokenizer_path, tokenizer_path_len, "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen chat template tokenizer");
    rmdir(dir);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<custom_bos>\":7,\"<start_of_turn>\":105,"
        "\"<end_of_turn>\":106,\"user\":2364,\"model\":4368,"
        "\"<0x0A>\":10,\"\\u2581where\":1298,\"\\u2581is\":563,"
        "\"\\u2581Indonesia\":4242}}}",
        file);
  fclose(file);

  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  file = fopen(tokenizer_config_path, "wb");
  if (file == NULL) {
    perror("fopen chat template config");
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"bos_token\":{\"content\":\"<custom_bos>\"},"
        "\"chat_template\":\"{{ bos_token }}{% for message in messages %}"
        "<start_of_turn>{{ message['role'] }}\\n{{ message['content'] }}"
        "<end_of_turn>\\n{% endfor %}{% if add_generation_prompt %}"
        "<start_of_turn>model\\n{% endif %}\"}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_assistant_chat_template_tokenizer_bundle(
    char *dir, size_t dir_len, char *tokenizer_path,
    size_t tokenizer_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)tokenizer_path;
  (void)tokenizer_path_len;
  return 0;
#else
  FILE *file;
  char tokenizer_config_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_assistant_template_tokenizer_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp assistant template tokenizer");
    return 0;
  }
  snprintf(tokenizer_path, tokenizer_path_len, "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen assistant template tokenizer");
    rmdir(dir);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<s>\":1,\"<start_of_turn>\":105,"
        "\"<end_of_turn>\":106,\"user\":2364,\"assistant\":8899,"
        "\"<0x0A>\":10,\"\\u2581where\":1298,\"\\u2581is\":563,"
        "\"\\u2581Indonesia\":4242}}}",
        file);
  fclose(file);

  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  file = fopen(tokenizer_config_path, "wb");
  if (file == NULL) {
    perror("fopen assistant template config");
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"chat_template\":\"{{ bos_token }}{% for message in messages %}"
        "<start_of_turn>{{ message['role'] }}\\n{{ message['content'] }}"
        "<end_of_turn>\\n{% endfor %}{% if add_generation_prompt %}"
        "<start_of_turn>assistant\\n{% endif %}\"}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_chatml_no_bos_tokenizer_bundle(
    char *dir, size_t dir_len, char *tokenizer_path,
    size_t tokenizer_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)tokenizer_path;
  (void)tokenizer_path_len;
  return 0;
#else
  FILE *file;
  char tokenizer_config_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_chatml_no_bos_tokenizer_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp chatml tokenizer");
    return 0;
  }
  snprintf(tokenizer_path, tokenizer_path_len, "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen chatml tokenizer");
    rmdir(dir);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<s>\":1,\"<|im_start|>\":105,"
        "\"<|im_end|>\":106,\"<start_of_turn>\":205,"
        "\"<end_of_turn>\":206,\"user\":2364,\"assistant\":8899,"
        "\"model\":4368,\"<0x0A>\":10,\"\\u2581where\":1298,\"\\u2581is\":563,"
        "\"\\u2581Indonesia\":4242}}}",
        file);
  fclose(file);

  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  file = fopen(tokenizer_config_path, "wb");
  if (file == NULL) {
    perror("fopen chatml config");
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"chat_template\":\"{% for message in messages %}<|im_start|>"
        "{{ message['role'] }}\\n{{ message['content'] }}<|im_end|>\\n"
        "{% endfor %}{% if add_generation_prompt %}<|im_start|>"
        "assistant\\n{% endif %}\"}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_llama3_chat_template_tokenizer_bundle(
    char *dir, size_t dir_len, char *tokenizer_path,
    size_t tokenizer_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)tokenizer_path;
  (void)tokenizer_path_len;
  return 0;
#else
  FILE *file;
  char tokenizer_config_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_llama3_tokenizer_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp llama3 tokenizer");
    return 0;
  }
  snprintf(tokenizer_path, tokenizer_path_len, "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen llama3 tokenizer");
    rmdir(dir);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<|begin_of_text|>\":128000,"
        "\"<|start_header_id|>\":128006,\"<|end_header_id|>\":128007,"
        "\"<|eot_id|>\":128009,\"user\":882,\"assistant\":78191,"
        "\"model\":4368,\"<0x0A>\":10,\"\\u2581where\":1298,"
        "\"\\u2581is\":563,\"\\u2581Indonesia\":4242}}}",
        file);
  fclose(file);

  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  file = fopen(tokenizer_config_path, "wb");
  if (file == NULL) {
    perror("fopen llama3 config");
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"bos_token\":{\"content\":\"<|begin_of_text|>\"},"
        "\"chat_template\":\"{{ bos_token }}{% for message in messages %}"
        "<|start_header_id|>{{ message['role'] }}<|end_header_id|>\\n\\n"
        "{{ message['content'] }}<|eot_id|>{% endfor %}"
        "{% if add_generation_prompt %}<|start_header_id|>assistant"
        "<|end_header_id|>\\n\\n{% endif %}\"}",
        file);
  fclose(file);
  return 1;
#endif
}

static int write_temp_mistral_inst_tokenizer_bundle(char *dir, size_t dir_len,
                                                    char *tokenizer_path,
                                                    size_t tokenizer_path_len) {
#if defined(_WIN32)
  (void)dir;
  (void)dir_len;
  (void)tokenizer_path;
  (void)tokenizer_path_len;
  return 0;
#else
  FILE *file;
  char tokenizer_config_path[512];

  snprintf(dir, dir_len, "/tmp/aqli_edge_mistral_inst_tokenizer_XXXXXX");
  if (mkdtemp(dir) == NULL) {
    perror("mkdtemp mistral tokenizer");
    return 0;
  }
  snprintf(tokenizer_path, tokenizer_path_len, "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen mistral tokenizer");
    rmdir(dir);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{\"<s>\":1,\"[INST]\":32001,"
        "\"[/INST]\":32002,\"\\u2581where\":1298,\"\\u2581is\":563,"
        "\"\\u2581Indonesia\":4242}}}",
        file);
  fclose(file);

  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  file = fopen(tokenizer_config_path, "wb");
  if (file == NULL) {
    perror("fopen mistral config");
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"bos_token\":{\"content\":\"<s>\"},"
        "\"chat_template\":\"{{ bos_token }}[INST] {{ messages[0]['content'] }}"
        " [/INST]\"}",
        file);
  fclose(file);
  return 1;
#endif
}

static int test_resolve_generation_stop_token_ids_from_tokenizer(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  int32_t ids[4] = {0};
  char csv[64];
  size_t count;
  int ok;

  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = resolve_generation_stop_token_ids(tokenizer_path, ids,
                                            sizeof(ids) / sizeof(ids[0]), csv,
                                            sizeof(csv));
  ok = count == 1 && ids[0] == 106 &&
       expect_string("generation stop token ids", csv, "106");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr, "generation stop ids mismatch: count=%zu csv=[%s]\n", count,
            csv);
  }
  return ok;
#endif
}

static int test_resolve_generation_stop_token_ids_from_added_tokens_decoder(
    void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  int32_t ids[4] = {0};
  char csv[64];
  size_t count;
  int ok;

  if (!write_temp_added_tokens_decoder_tokenizer(tokenizer_path,
                                                 sizeof(tokenizer_path))) {
    return 0;
  }
  count = resolve_generation_stop_token_ids(tokenizer_path, ids,
                                            sizeof(ids) / sizeof(ids[0]), csv,
                                            sizeof(csv));
  ok = count == 2 && ids[0] == 1 && ids[1] == 106 &&
       expect_string("generation decoder stop token ids", csv, "1,106");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "generation decoder stop ids mismatch: count=%zu csv=[%s]\n",
            count, csv);
  }
  return ok;
#endif
}

static int test_resolve_generation_stop_token_ids_from_sidecar(void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char tokenizer_path[512];
  char generation_config_path[512];
  int32_t ids[6] = {0};
  char csv[96];
  char source[96];
  char config_path[512];
  size_t count;
  int ok;

  if (!write_temp_tokenizer_bundle(dir, sizeof(dir), tokenizer_path,
                                   sizeof(tokenizer_path))) {
    return 0;
  }
  count = resolve_generation_stop_token_ids_ext(
      tokenizer_path, tokenizer_path, ids, sizeof(ids) / sizeof(ids[0]), csv,
      sizeof(csv), source, sizeof(source), config_path, sizeof(config_path));
  snprintf(generation_config_path, sizeof(generation_config_path),
           "%s/generation_config.json", dir);
  ok = count == 4 && ids[0] == 999 && ids[1] == 106 && ids[2] == 1001 &&
       ids[3] == 1 &&
       expect_string("generation sidecar stop ids", csv, "999,106,1001,1") &&
       expect_string("generation stop source", source,
                     "generation-config+tokenizer-vocab") &&
       expect_string("generation config path", config_path,
                     generation_config_path);
  unlink(generation_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "generation sidecar stops mismatch: count=%zu csv=[%s] source=[%s] "
            "config=[%s]\n",
            count, csv, source, config_path);
  }
  return ok;
#endif
}

static int test_resolve_generation_stop_token_ids_from_tokenizer_specials(
    void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char special_tokens_map_path[512];
  int32_t ids[4] = {0};
  char csv[96];
  char source[96];
  char config_path[512];
  size_t count;
  int ok;

  if (!write_temp_tokenizer_special_bundle(dir, sizeof(dir), tokenizer_path,
                                           sizeof(tokenizer_path))) {
    return 0;
  }
  count = resolve_generation_stop_token_ids_ext(
      tokenizer_path, tokenizer_path, ids, sizeof(ids) / sizeof(ids[0]), csv,
      sizeof(csv), source, sizeof(source), config_path, sizeof(config_path));
  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  snprintf(special_tokens_map_path, sizeof(special_tokens_map_path),
           "%s/special_tokens_map.json", dir);
  ok = count == 2 && ids[0] == 501 && ids[1] == 502 &&
       expect_string("tokenizer special stop ids", csv, "501,502") &&
       expect_string("tokenizer special stop source", source,
                     "tokenizer-specials") &&
       expect_string("tokenizer special generation config path", config_path,
                     "");
  unlink(special_tokens_map_path);
  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "tokenizer special stops mismatch: count=%zu csv=[%s] "
            "source=[%s] config=[%s]\n",
            count, csv, source, config_path);
  }
  return ok;
#endif
}

static int test_resolve_generation_stop_token_ids_from_tokenizer_fallback(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_dir[256];
  char model_dir[256];
  char tokenizer_path[512];
  char model_path[512];
  char tokenizer_generation_config_path[512];
  int32_t ids[6] = {0};
  char csv[96];
  char source[96];
  char config_path[512];
  FILE *file;
  size_t count;
  int ok;

  if (!write_temp_tokenizer_bundle(tokenizer_dir, sizeof(tokenizer_dir),
                                   tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  snprintf(model_dir, sizeof(model_dir),
           "/tmp/aqli_edge_generation_config_model_XXXXXX");
  if (mkdtemp(model_dir) == NULL) {
    perror("mkdtemp model fallback");
    unlink(tokenizer_path);
    snprintf(tokenizer_generation_config_path,
             sizeof(tokenizer_generation_config_path),
             "%s/generation_config.json", tokenizer_dir);
    unlink(tokenizer_generation_config_path);
    rmdir(tokenizer_dir);
    return 0;
  }
  snprintf(model_path, sizeof(model_path), "%s/model.litertlm", model_dir);
  file = fopen(model_path, "wb");
  if (file == NULL) {
    perror("fopen model fallback");
    rmdir(model_dir);
    unlink(tokenizer_path);
    snprintf(tokenizer_generation_config_path,
             sizeof(tokenizer_generation_config_path),
             "%s/generation_config.json", tokenizer_dir);
    unlink(tokenizer_generation_config_path);
    rmdir(tokenizer_dir);
    return 0;
  }
  fputs("model", file);
  fclose(file);

  count = resolve_generation_stop_token_ids_ext(
      tokenizer_path, model_path, ids, sizeof(ids) / sizeof(ids[0]), csv,
      sizeof(csv), source, sizeof(source), config_path, sizeof(config_path));
  snprintf(tokenizer_generation_config_path,
           sizeof(tokenizer_generation_config_path),
           "%s/generation_config.json", tokenizer_dir);
  ok = count == 4 && ids[0] == 999 && ids[1] == 106 && ids[2] == 1001 &&
       ids[3] == 1 &&
       expect_string("tokenizer fallback sidecar stop ids", csv,
                     "999,106,1001,1") &&
       expect_string("tokenizer fallback stop source", source,
                     "generation-config+tokenizer-vocab") &&
       expect_string("tokenizer fallback generation config path", config_path,
                     tokenizer_generation_config_path);
  unlink(model_path);
  rmdir(model_dir);
  unlink(tokenizer_generation_config_path);
  unlink(tokenizer_path);
  rmdir(tokenizer_dir);
  if (!ok) {
    fprintf(stderr,
            "tokenizer fallback stops mismatch: count=%zu csv=[%s] "
            "source=[%s] config=[%s]\n",
            count, csv, source, config_path);
  }
  return ok;
#endif
}

static int test_resolve_generation_stop_token_ids_from_model_sidecar(void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char model_path[512];
  char generation_config_path[512];
  int32_t ids[4] = {0};
  char csv[96];
  char source[96];
  char config_path[512];
  size_t count;
  int ok;

  if (!write_temp_generation_config_bundle(dir, sizeof(dir), model_path,
                                           sizeof(model_path))) {
    return 0;
  }
  count = resolve_generation_stop_token_ids_ext(
      NULL, model_path, ids, sizeof(ids) / sizeof(ids[0]), csv, sizeof(csv),
      source, sizeof(source), config_path, sizeof(config_path));
  snprintf(generation_config_path, sizeof(generation_config_path),
           "%s/generation_config.json", dir);
  ok = count == 2 && ids[0] == 999 && ids[1] == 1001 &&
       expect_string("model sidecar stop ids", csv, "999,1001") &&
       expect_string("model sidecar stop source", source,
                     "generation-config") &&
       expect_string("model sidecar generation config path", config_path,
                     generation_config_path);
  unlink(generation_config_path);
  unlink(model_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "model sidecar stops mismatch: count=%zu csv=[%s] source=[%s] "
            "config=[%s]\n",
            count, csv, source, config_path);
  }
  return ok;
#endif
}

static int test_model_inspection_cache_invalidates_generation_config_sidecar(
    void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char model_path[512];
  char tokenizer_path[512];
  char generation_config_path[512];
  struct stat stat_buffer;
  AqliEdgeModelInspection inspection;
  AqliEdgeModelInspection cached;
  FILE *file;
  int hit_before;
  int hit_after;
  int ok;

  if (!write_temp_generation_config_bundle(dir, sizeof(dir), model_path,
                                           sizeof(model_path))) {
    return 0;
  }
  snprintf(tokenizer_path, sizeof(tokenizer_path), "%s/tokenizer.json", dir);
  file = fopen(tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen cache tokenizer");
    snprintf(generation_config_path, sizeof(generation_config_path),
             "%s/generation_config.json", dir);
    unlink(generation_config_path);
    unlink(model_path);
    rmdir(dir);
    return 0;
  }
  fputs("{\"model\":{\"vocab\":{}}}", file);
  fclose(file);

  if (stat(model_path, &stat_buffer) != 0) {
    perror("stat cache model");
    snprintf(generation_config_path, sizeof(generation_config_path),
             "%s/generation_config.json", dir);
    unlink(generation_config_path);
    unlink(tokenizer_path);
    unlink(model_path);
    rmdir(dir);
    return 0;
  }

  memset(&model_inspection_cache, 0, sizeof(model_inspection_cache));
  memset(&inspection, 0, sizeof(inspection));
  snprintf(inspection.container, sizeof(inspection.container), "litertlm");
  store_model_inspection_cache("litert", model_path,
                               (unsigned long long)stat_buffer.st_size,
                               (long long)stat_buffer.st_mtime, &inspection);

  hit_before = cached_model_inspection(
      "litert", model_path, (unsigned long long)stat_buffer.st_size,
      (long long)stat_buffer.st_mtime, &cached);

  snprintf(generation_config_path, sizeof(generation_config_path),
           "%s/generation_config.json", dir);
  file = fopen(generation_config_path, "ab");
  if (file == NULL) {
    perror("append generation config");
    unlink(generation_config_path);
    unlink(tokenizer_path);
    unlink(model_path);
    rmdir(dir);
    memset(&model_inspection_cache, 0, sizeof(model_inspection_cache));
    return 0;
  }
  fputs("\n ", file);
  fclose(file);

  hit_after = cached_model_inspection(
      "litert", model_path, (unsigned long long)stat_buffer.st_size,
      (long long)stat_buffer.st_mtime, &cached);
  ok = hit_before && !hit_after;

  unlink(generation_config_path);
  unlink(tokenizer_path);
  unlink(model_path);
  rmdir(dir);
  memset(&model_inspection_cache, 0, sizeof(model_inspection_cache));
  if (!ok) {
    fprintf(stderr,
            "model inspection cache sidecar mismatch: before=%d after=%d\n",
            hit_before, hit_after);
  }
  return ok;
#endif
}

static int test_model_inspection_cache_invalidates_tokenizer_special_sidecar(
    void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char model_path[512];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char special_tokens_map_path[512];
  struct stat stat_buffer;
  AqliEdgeModelInspection inspection;
  AqliEdgeModelInspection cached;
  FILE *file;
  int hit_before;
  int hit_after;
  int ok;

  if (!write_temp_tokenizer_special_bundle(dir, sizeof(dir), tokenizer_path,
                                           sizeof(tokenizer_path))) {
    return 0;
  }
  snprintf(model_path, sizeof(model_path), "%s/model.litertlm", dir);
  file = fopen(model_path, "wb");
  if (file == NULL) {
    perror("fopen special cache model");
    snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
             "%s/tokenizer_config.json", dir);
    snprintf(special_tokens_map_path, sizeof(special_tokens_map_path),
             "%s/special_tokens_map.json", dir);
    unlink(special_tokens_map_path);
    unlink(tokenizer_config_path);
    unlink(tokenizer_path);
    rmdir(dir);
    return 0;
  }
  fputs("model", file);
  fclose(file);

  if (stat(model_path, &stat_buffer) != 0) {
    perror("stat special cache model");
    snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
             "%s/tokenizer_config.json", dir);
    snprintf(special_tokens_map_path, sizeof(special_tokens_map_path),
             "%s/special_tokens_map.json", dir);
    unlink(special_tokens_map_path);
    unlink(tokenizer_config_path);
    unlink(tokenizer_path);
    unlink(model_path);
    rmdir(dir);
    return 0;
  }

  memset(&model_inspection_cache, 0, sizeof(model_inspection_cache));
  memset(&inspection, 0, sizeof(inspection));
  snprintf(inspection.container, sizeof(inspection.container), "litertlm");
  snprintf(inspection.tokenizer_path, sizeof(inspection.tokenizer_path), "%s",
           tokenizer_path);
  store_model_inspection_cache("litert", model_path,
                               (unsigned long long)stat_buffer.st_size,
                               (long long)stat_buffer.st_mtime, &inspection);

  hit_before = cached_model_inspection(
      "litert", model_path, (unsigned long long)stat_buffer.st_size,
      (long long)stat_buffer.st_mtime, &cached);

  snprintf(special_tokens_map_path, sizeof(special_tokens_map_path),
           "%s/special_tokens_map.json", dir);
  file = fopen(special_tokens_map_path, "ab");
  if (file == NULL) {
    perror("append special tokens map");
    snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
             "%s/tokenizer_config.json", dir);
    unlink(special_tokens_map_path);
    unlink(tokenizer_config_path);
    unlink(tokenizer_path);
    unlink(model_path);
    rmdir(dir);
    memset(&model_inspection_cache, 0, sizeof(model_inspection_cache));
    return 0;
  }
  fputs("\n ", file);
  fclose(file);

  hit_after = cached_model_inspection(
      "litert", model_path, (unsigned long long)stat_buffer.st_size,
      (long long)stat_buffer.st_mtime, &cached);
  ok = hit_before && !hit_after;

  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  unlink(special_tokens_map_path);
  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  unlink(model_path);
  rmdir(dir);
  memset(&model_inspection_cache, 0, sizeof(model_inspection_cache));
  if (!ok) {
    fprintf(stderr,
            "model inspection cache special sidecar mismatch: before=%d "
            "after=%d\n",
            hit_before, hit_after);
  }
  return ok;
#endif
}

static int test_sidecar_snapshot_prefers_sibling_tokenizer_over_cached_hint(
    void) {
#if defined(_WIN32)
  return 1;
#else
  char model_dir[256];
  char external_dir[256];
  char model_path[512];
  char external_tokenizer_path[512];
  char sibling_tokenizer_path[512];
  AqliEdgeFileSnapshot tokenizer_file;
  AqliEdgeFileSnapshot generation_config_file;
  AqliEdgeFileSnapshot tokenizer_config_file;
  AqliEdgeFileSnapshot special_tokens_map_file;
  FILE *file;
  int ok;

  snprintf(model_dir, sizeof(model_dir),
           "/tmp/aqli_edge_sidecar_snapshot_model_XXXXXX");
  if (mkdtemp(model_dir) == NULL) {
    perror("mkdtemp sidecar snapshot model");
    return 0;
  }
  snprintf(external_dir, sizeof(external_dir),
           "/tmp/aqli_edge_sidecar_snapshot_external_XXXXXX");
  if (mkdtemp(external_dir) == NULL) {
    perror("mkdtemp sidecar snapshot external");
    rmdir(model_dir);
    return 0;
  }

  snprintf(model_path, sizeof(model_path), "%s/model.litertlm", model_dir);
  file = fopen(model_path, "wb");
  if (file == NULL) {
    perror("fopen sidecar snapshot model");
    rmdir(external_dir);
    rmdir(model_dir);
    return 0;
  }
  fputs("model", file);
  fclose(file);

  snprintf(external_tokenizer_path, sizeof(external_tokenizer_path),
           "%s/tokenizer.json", external_dir);
  file = fopen(external_tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen external tokenizer");
    unlink(model_path);
    rmdir(external_dir);
    rmdir(model_dir);
    return 0;
  }
  fputs("{\"external\":true}", file);
  fclose(file);

  capture_model_sidecar_snapshots_with_hint(
      model_path, external_tokenizer_path, 0, &tokenizer_file,
      &generation_config_file, &tokenizer_config_file,
      &special_tokens_map_file);
  ok = expect_string("cached tokenizer hint", tokenizer_file.path,
                     external_tokenizer_path);

  snprintf(sibling_tokenizer_path, sizeof(sibling_tokenizer_path),
           "%s/tokenizer.json", model_dir);
  file = fopen(sibling_tokenizer_path, "wb");
  if (file == NULL) {
    perror("fopen sibling tokenizer");
    unlink(external_tokenizer_path);
    unlink(model_path);
    rmdir(external_dir);
    rmdir(model_dir);
    return 0;
  }
  fputs("{\"sibling\":true}", file);
  fclose(file);

  capture_model_sidecar_snapshots_with_hint(
      model_path, external_tokenizer_path, 0, &tokenizer_file,
      &generation_config_file, &tokenizer_config_file,
      &special_tokens_map_file);
  ok = ok && expect_string("sibling tokenizer sidecar", tokenizer_file.path,
                           sibling_tokenizer_path);

  unlink(sibling_tokenizer_path);
  unlink(external_tokenizer_path);
  unlink(model_path);
  rmdir(external_dir);
  rmdir(model_dir);
  return ok;
#endif
}

static int test_tokenizer_text_cache_invalidates_rewritten_tokenizer(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[192];
  char texts[512];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int first_count;
  int second_count;
  int ok;

  clear_tokenizer_text_cache();
  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }

  first_count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  if (!write_cache_probe_tokenizer(tokenizer_path, 13001,
                                   ",\"cache_probe_padding_token\":9000")) {
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }
  memset(token_values, 0, sizeof(token_values));
  ids[0] = '\0';
  texts[0] = '\0';
  format[0] = '\0';
  seed = 0;
  truncated = 0;
  second_count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);

  ok = first_count == 9 && second_count == 9 && token_values[3] == 13001 &&
       expect_contains("rewritten tokenizer token texts", texts,
                       "13001=\xE2\x96\x81"
                       "where") &&
       expect_string("rewritten tokenizer prompt format", format,
                     "gemma4-chat-preview");

  unlink(tokenizer_path);
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "tokenizer text cache rewrite mismatch: first=%d second=%d "
            "ids=[%s] texts=[%s] format=[%s] seed=%d truncated=%d\n",
            first_count, second_count, ids, texts, format, seed, truncated);
  }
  return ok;
#endif
}

static int test_text_file_cache_keeps_pinned_rewritten_tokenizer(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  AqliEdgeTextFileRead first_read;
  AqliEdgeTextFileRead second_read;
  char cache_summary[256];
  int first_id_before = -1;
  int first_id_after = -1;
  int second_id = -1;
  int same_content = 0;
  int ok;

  clear_tokenizer_text_cache();
  text_file_cache_hits = 0;
  text_file_cache_misses = 0;
  text_file_cache_owned_reads = 0;
  text_file_cache_evictions = 0;
  text_file_cache_invalidations = 0;
  reset_text_file_read(&first_read);
  reset_text_file_read(&second_read);
  cache_summary[0] = '\0';
  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &first_read)) {
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }
  lookup_token_id_in_tokenizer_content(first_read.content,
                                       "\xE2\x96\x81"
                                       "where",
                                       &first_id_before);
  if (!write_cache_probe_tokenizer(tokenizer_path, 14001,
                                   ",\"cache_probe_padding_token\":9000")) {
    release_text_file_read(&first_read);
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &second_read)) {
    release_text_file_read(&first_read);
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }
  lookup_token_id_in_tokenizer_content(first_read.content,
                                       "\xE2\x96\x81"
                                       "where",
                                       &first_id_after);
  lookup_token_id_in_tokenizer_content(second_read.content,
                                       "\xE2\x96\x81"
                                       "where",
                                       &second_id);
  format_text_file_cache_metrics(cache_summary, sizeof(cache_summary));
  same_content = first_read.content == second_read.content;
  ok = first_id_before == 1298 && first_id_after == 1298 &&
       second_id == 14001 && !same_content &&
       expect_contains("pinned cache metrics misses", cache_summary,
                       "hits:0/misses:2/") &&
       expect_contains("pinned cache metrics invalidations", cache_summary,
                       "invalidations:1") &&
       expect_contains("pinned cache metrics pins", cache_summary,
                       "pinned:2/stale:1");

  release_text_file_read(&second_read);
  release_text_file_read(&first_read);
  unlink(tokenizer_path);
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "pinned tokenizer cache mismatch: first_before=%d first_after=%d "
            "second=%d same_content=%d cache=[%s]\n",
            first_id_before, first_id_after, second_id, same_content,
            cache_summary);
  }
  return ok;
#endif
}

static int test_text_file_cache_delta_reports_current_run_reads(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  AqliEdgeTextFileRead first_read;
  AqliEdgeTextFileRead second_read;
  AqliEdgeTextFileCacheMetrics before;
  AqliEdgeTextFileCacheMetrics after;
  char first_delta[256];
  char second_delta[256];
  int ok;

  clear_tokenizer_text_cache();
  text_file_cache_hits = 0;
  text_file_cache_misses = 0;
  text_file_cache_owned_reads = 0;
  text_file_cache_evictions = 0;
  text_file_cache_invalidations = 0;
  reset_text_file_read(&first_read);
  reset_text_file_read(&second_read);
  first_delta[0] = '\0';
  second_delta[0] = '\0';
  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }

  snapshot_text_file_cache_metrics(&before);
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &first_read)) {
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }
  snapshot_text_file_cache_metrics(&after);
  format_text_file_cache_metrics_delta(first_delta, sizeof(first_delta),
                                       &before, &after);
  release_text_file_read(&first_read);

  snapshot_text_file_cache_metrics(&before);
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &second_read)) {
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }
  snapshot_text_file_cache_metrics(&after);
  format_text_file_cache_metrics_delta(second_delta, sizeof(second_delta),
                                       &before, &after);

  ok = expect_contains("first cache delta miss", first_delta,
                       "hits:0/misses:1/owned:0/") &&
       expect_contains("first cache delta slots", first_delta,
                       "slots:1/pinned:1/stale:0") &&
       expect_contains("second cache delta hit", second_delta,
                       "hits:1/misses:0/owned:0/") &&
       expect_contains("second cache delta slots", second_delta,
                       "slots:1/pinned:1/stale:0");

  release_text_file_read(&second_read);
  unlink(tokenizer_path);
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr, "text file cache delta mismatch: first=[%s] second=[%s]\n",
            first_delta, second_delta);
  }
  return ok;
#endif
}

static int test_token_id_lookup_cache_reuses_tokenizer_vocab_results(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  AqliEdgeTextFileRead read;
  int first_id = -1;
  int second_id = -1;
  int missing_first_id = -1;
  int missing_second_id = -1;
  int first_found;
  int second_found;
  int missing_first_found;
  int missing_second_found;
  int ok;

  clear_tokenizer_text_cache();
  token_id_lookup_cache_hits = 0;
  token_id_lookup_cache_misses = 0;
  token_id_lookup_cache_stores = 0;
  token_id_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;
  reset_text_file_read(&read);
  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &read)) {
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }

  first_found = lookup_token_id_in_tokenizer_content(
      read.content,
      "\xE2\x96\x81"
      "where",
      &first_id);
  second_found = lookup_token_id_in_tokenizer_content(
      read.content,
      "\xE2\x96\x81"
      "where",
      &second_id);
  missing_first_found =
      lookup_token_id_in_tokenizer_content(read.content, "<missing-token>",
                                           &missing_first_id);
  missing_second_found =
      lookup_token_id_in_tokenizer_content(read.content, "<missing-token>",
                                           &missing_second_id);

  ok = first_found && second_found && first_id == 1298 && second_id == 1298 &&
       !missing_first_found && !missing_second_found &&
       missing_first_id == -1 && missing_second_id == -1 &&
       token_id_lookup_cache_misses == 2 && token_id_lookup_cache_hits == 2 &&
       token_id_lookup_cache_stores == 2 &&
       token_id_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_hits == 1 && tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;

  release_text_file_read(&read);
  unlink(tokenizer_path);
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "token id lookup cache mismatch: first=%d/%d second=%d/%d "
            "missing=%d/%d %d/%d hits=%llu misses=%llu stores=%llu "
            "evictions=%llu index_hits=%llu index_misses=%llu "
            "index_builds=%llu index_evictions=%llu\n",
            first_found, first_id, second_found, second_id,
            missing_first_found, missing_first_id, missing_second_found,
            missing_second_id, token_id_lookup_cache_hits,
            token_id_lookup_cache_misses, token_id_lookup_cache_stores,
            token_id_lookup_cache_evictions, tokenizer_index_cache_hits,
            tokenizer_index_cache_misses, tokenizer_index_cache_builds,
            tokenizer_index_cache_evictions);
  }
  return ok;
#endif
}

static int test_token_text_lookup_cache_reuses_tokenizer_vocab_results(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  AqliEdgeTextFileRead read;
  char first_description[256];
  char second_description[256];
  char first_text[128];
  char second_text[128];
  int ok;

  clear_tokenizer_text_cache();
  token_text_lookup_cache_hits = 0;
  token_text_lookup_cache_misses = 0;
  token_text_lookup_cache_stores = 0;
  token_text_lookup_cache_evictions = 0;
  tokenizer_index_cache_hits = 0;
  tokenizer_index_cache_misses = 0;
  tokenizer_index_cache_builds = 0;
  tokenizer_index_cache_evictions = 0;
  reset_text_file_read(&read);
  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  if (!read_cached_tokenizer_text_file(tokenizer_path, 96L * 1024L * 1024L,
                                       &read)) {
    unlink(tokenizer_path);
    clear_tokenizer_text_cache();
    return 0;
  }

  describe_tokenizer_ids_from_content_options(
      read.content, "1298,4242,999999", first_description,
      sizeof(first_description), first_text, sizeof(first_text), 0);
  describe_tokenizer_ids_from_content_options(
      read.content, "1298,4242,999999", second_description,
      sizeof(second_description), second_text, sizeof(second_text), 0);

  ok = expect_contains("first token text cache description", first_description,
                       "1298=\xE2\x96\x81"
                       "where") &&
       expect_contains("first token text cache description", first_description,
                       "4242=\xE2\x96\x81"
                       "Indonesia") &&
       expect_string("second token text cache description", second_description,
                     first_description) &&
       expect_string("first token text cache text", first_text,
                     "where Indonesia") &&
       expect_string("second token text cache text", second_text,
                     "where Indonesia") &&
       token_text_lookup_cache_misses == 3 &&
       token_text_lookup_cache_hits == 3 &&
       token_text_lookup_cache_stores == 3 &&
       token_text_lookup_cache_evictions == 0 &&
       tokenizer_index_cache_misses == 1 &&
       tokenizer_index_cache_hits == 2 && tokenizer_index_cache_builds == 1 &&
       tokenizer_index_cache_evictions == 0;

  release_text_file_read(&read);
  unlink(tokenizer_path);
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "token text lookup cache mismatch: first=[%s]/[%s] "
            "second=[%s]/[%s] hits=%llu misses=%llu stores=%llu "
            "evictions=%llu index_hits=%llu index_misses=%llu "
            "index_builds=%llu index_evictions=%llu\n",
            first_description, first_text, second_description, second_text,
            token_text_lookup_cache_hits, token_text_lookup_cache_misses,
            token_text_lookup_cache_stores, token_text_lookup_cache_evictions,
            tokenizer_index_cache_hits, tokenizer_index_cache_misses,
            tokenizer_index_cache_builds, tokenizer_index_cache_evictions);
  }
  return ok;
#endif
}

static int test_text_file_cache_invalidates_rewritten_tokenizer_config(void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[512];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char format[64];
  int newlines = 0;
  int requires_bos = 0;
  int first_ok;
  int second_ok;
  int ok;

  clear_tokenizer_text_cache();
  if (!write_temp_chat_template_tokenizer_bundle(dir, sizeof(dir),
                                                 tokenizer_path,
                                                 sizeof(tokenizer_path))) {
    return 0;
  }
  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  first_ok = tokenizer_chat_template_prompt_options(
      tokenizer_path, format, sizeof(format), &newlines, &requires_bos);
  first_ok = first_ok && expect_string("cached config first format", format,
                                       "gemma-chat-template") &&
             newlines == 1 && requires_bos == 1;

  if (!write_cache_probe_text_file(
          tokenizer_config_path,
          "{\"chat_template\":\"{% for message in messages %}<|im_start|>{{ "
          "message['role'] }}\\n{{ message['content'] }}<|im_end|>\\n{% "
          "endfor %}<|im_start|>assistant\\n\","
          "\"cache_probe_padding\":\"changed-size\"}")) {
    unlink(tokenizer_config_path);
    unlink(tokenizer_path);
    rmdir(dir);
    clear_tokenizer_text_cache();
    return 0;
  }
  format[0] = '\0';
  newlines = 0;
  requires_bos = 1;
  second_ok = tokenizer_chat_template_prompt_options(
      tokenizer_path, format, sizeof(format), &newlines, &requires_bos);
  second_ok = second_ok && expect_string("cached config second format", format,
                                         "chatml-chat-template") &&
              newlines == 1 && requires_bos == 0;
  ok = first_ok && second_ok;

  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  clear_tokenizer_text_cache();
  if (!ok) {
    fprintf(stderr,
            "tokenizer config cache rewrite mismatch: first=%d second=%d "
            "format=[%s] newlines=%d requires_bos=%d\n",
            first_ok, second_ok, format, newlines, requires_bos);
  }
  return ok;
#endif
}

static int test_copy_generation_stop_info_from_inspection(void) {
  AqliEdgeModelInspection inspection;
  int32_t ids[4] = {0};
  char csv[64];
  char source[64];
  char config_path[128];
  size_t count;
  int ok;

  memset(&inspection, 0, sizeof(inspection));
  snprintf(inspection.generation_stop_token_ids,
           sizeof(inspection.generation_stop_token_ids), "999,106,1001");
  snprintf(inspection.generation_stop_source,
           sizeof(inspection.generation_stop_source), "generation-config");
  snprintf(inspection.generation_config_path,
           sizeof(inspection.generation_config_path),
           "/tmp/generation_config.json");

  count = copy_generation_stop_info_from_inspection(
      &inspection, ids, sizeof(ids) / sizeof(ids[0]), csv, sizeof(csv),
      source, sizeof(source), config_path, sizeof(config_path));
  ok = count == 3 && ids[0] == 999 && ids[1] == 106 && ids[2] == 1001 &&
       expect_string("inspection generation stop ids", csv, "999,106,1001") &&
       expect_string("inspection generation stop source", source,
                     "generation-config") &&
       expect_string("inspection generation config path", config_path,
                     "/tmp/generation_config.json");
  if (!ok) {
    fprintf(stderr,
            "inspection generation stop copy mismatch: count=%zu ids=%d,%d,%d "
            "csv=[%s] source=[%s] config=[%s]\n",
            count, ids[0], ids[1], ids[2], csv, source, config_path);
  }
  return ok;
}

static int test_prompt_preview_uses_unicode_vocab_tokens(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[128];
  char texts[256];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values, sizeof(token_values) / sizeof(token_values[0]),
      &seed, format, sizeof(format), &truncated);
  ok = count == 9 && seed == 4368 && truncated == 0 && token_values[0] == 2 &&
       token_values[1] == 105 && token_values[2] == 2364 &&
       token_values[3] == 1298 && token_values[4] == 563 &&
       token_values[5] == 4242 && token_values[6] == 106 &&
       token_values[7] == 105 && token_values[8] == 4368 &&
       expect_string("prompt token ids", ids,
                     "2,105,2364,1298,563,4242,106,105,4368") &&
       expect_string("prompt format", format, "gemma4-chat-preview") &&
       expect_contains("prompt token texts", texts,
                       "1298=\xE2\x96\x81"
                       "where") &&
       expect_contains("prompt token texts", texts,
                       "4242=\xE2\x96\x81"
                       "Indonesia");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "prompt preview mismatch: count=%d seed=%d ids=[%s] texts=[%s]\n",
            count, seed, ids, texts);
  }
  return ok;
#endif
}

static int test_prompt_preview_preserves_punctuation_tokens(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[192];
  char texts[512];
  char prompt_text[128];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia?", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 10 && seed == 4368 && truncated == 0 &&
       token_values[0] == 2 && token_values[1] == 105 &&
       token_values[2] == 2364 && token_values[3] == 1298 &&
       token_values[4] == 563 && token_values[5] == 4242 &&
       token_values[6] == 77 && token_values[7] == 106 &&
       token_values[8] == 105 && token_values[9] == 4368 &&
       expect_string("punctuation prompt token ids", ids,
                     "2,105,2364,1298,563,4242,77,106,105,4368") &&
       expect_string("punctuation prompt format", format,
                     "gemma4-chat-preview") &&
       expect_contains("punctuation token texts", texts, "77=?") &&
       expect_string("punctuation prompt text", prompt_text,
                     "where is Indonesia?");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "punctuation prompt preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_array_vocab_tokens(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[256];
  char texts[512];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_array_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  ok = count == 9 && seed == 7 && truncated == 0 &&
       expect_string("array prompt token ids", ids, "0,1,2,3,4,5,6,1,7") &&
       expect_string("array prompt format", format, "gemma4-chat-preview") &&
       expect_contains("array prompt token texts", texts,
                       "5=\xE2\x96\x81"
                       "Indonesia");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "array prompt preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_added_special_tokens(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[256];
  char texts[512];
  char prompt_text[128];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_added_tokens_tokenizer(tokenizer_path,
                                         sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 9 && seed == 4368 && truncated == 0 &&
       token_values[0] == 2 && token_values[1] == 105 &&
       token_values[2] == 2364 && token_values[3] == 1298 &&
       token_values[4] == 563 && token_values[5] == 4242 &&
       token_values[6] == 106 && token_values[7] == 105 &&
       token_values[8] == 4368 &&
       expect_string("added special prompt token ids", ids,
                     "2,105,2364,1298,563,4242,106,105,4368") &&
       expect_string("added special prompt format", format,
                     "gemma4-chat-preview") &&
       expect_contains("added special prompt token texts", texts,
                       "105=<start_of_turn>") &&
       expect_contains("added special prompt token texts", texts,
                       "106=<end_of_turn>") &&
       expect_string("added special prompt text", prompt_text,
                     "where is Indonesia");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "added special prompt mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_added_tokens_decoder(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[256];
  char texts[512];
  char prompt_text[128];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_added_tokens_decoder_tokenizer(tokenizer_path,
                                                 sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 9 && seed == 4368 && truncated == 0 &&
       expect_string("decoder prompt token ids", ids,
                     "2,105,2364,1298,563,4242,106,105,4368") &&
       expect_string("decoder prompt format", format, "gemma4-chat-preview") &&
       expect_contains("decoder prompt token texts", texts,
                       "105=<start_of_turn>") &&
       expect_contains("decoder prompt token texts", texts,
                       "106=<end_of_turn>") &&
       expect_string("decoder prompt text", prompt_text, "where is Indonesia");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "decoder prompt preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_greedy_subword_tokens(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[192];
  char texts[512];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_subword_tokenizer(tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "Summarize edge", ids, sizeof(ids), texts, sizeof(texts),
      token_values, sizeof(token_values) / sizeof(token_values[0]), &seed,
      format, sizeof(format), &truncated);
  ok = count == 9 && seed == 4368 && truncated == 0 && token_values[0] == 2 &&
       token_values[1] == 105 && token_values[2] == 2364 &&
       token_values[3] == 146231 && token_values[4] == 9123 &&
       token_values[5] == 7377 && token_values[6] == 106 &&
       token_values[7] == 105 && token_values[8] == 4368 &&
       expect_string("subword prompt token ids", ids,
                     "2,105,2364,146231,9123,7377,106,105,4368") &&
       expect_string("subword prompt format", format, "gemma4-chat-preview") &&
       expect_contains("subword token texts", texts,
                       "146231=\xE2\x96\x81"
                       "Summ") &&
       expect_contains("subword token texts", texts, "9123=arize") &&
       expect_contains("subword token texts", texts,
                       "7377=\xE2\x96\x81"
                       "edge");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "subword preview mismatch: count=%d seed=%d ids=[%s] texts=[%s]\n",
            count, seed, ids, texts);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_byte_fallback_for_unknown_words(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[192];
  char texts[512];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_byte_fallback_tokenizer(tokenizer_path,
                                          sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "AI edge", ids, sizeof(ids), texts, sizeof(texts),
      token_values, sizeof(token_values) / sizeof(token_values[0]), &seed,
      format, sizeof(format), &truncated);
  ok = count == 12 && seed == 4368 && truncated == 0 && token_values[0] == 2 &&
       token_values[1] == 105 && token_values[2] == 2364 &&
       token_values[3] == 464 && token_values[4] == 388 &&
       token_values[5] == 367 && token_values[6] == 303 &&
       token_values[7] == 311 && token_values[8] == 7377 &&
       token_values[9] == 106 && token_values[10] == 105 &&
       token_values[11] == 4368 &&
       expect_string("byte fallback prompt token ids", ids,
                     "2,105,2364,464,388,367,303,311,7377,106,105,4368") &&
       expect_string("byte fallback prompt format", format,
                     "gemma4-chat-preview") &&
       expect_contains("byte fallback token texts", texts, "464=<0xE2>") &&
       expect_contains("byte fallback token texts", texts, "303=<0x41>") &&
       expect_contains("byte fallback token texts", texts,
                       "7377=\xE2\x96\x81"
                       "edge");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "byte fallback preview mismatch: count=%d seed=%d ids=[%s] "
            "texts=[%s]\n",
            count, seed, ids, texts);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_byte_fallback_for_punctuation(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[224];
  char texts[640];
  char prompt_text[128];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_byte_fallback_tokenizer(tokenizer_path,
                                          sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "AI? edge", ids, sizeof(ids), texts, sizeof(texts),
      token_values, sizeof(token_values) / sizeof(token_values[0]), &seed,
      format, sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 13 && seed == 4368 && truncated == 0 &&
       token_values[0] == 2 && token_values[1] == 105 &&
       token_values[2] == 2364 && token_values[3] == 464 &&
       token_values[4] == 388 && token_values[5] == 367 &&
       token_values[6] == 303 && token_values[7] == 311 &&
       token_values[8] == 333 && token_values[9] == 7377 &&
       token_values[10] == 106 && token_values[11] == 105 &&
       token_values[12] == 4368 &&
       expect_string("punctuation byte fallback prompt token ids", ids,
                     "2,105,2364,464,388,367,303,311,333,7377,106,105,4368") &&
       expect_string("punctuation byte fallback prompt format", format,
                     "gemma4-chat-preview") &&
       expect_contains("punctuation byte fallback token texts", texts,
                       "333=<0x3F>") &&
       expect_string("punctuation byte fallback prompt text", prompt_text,
                     "AI? edge");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "punctuation byte fallback mismatch: count=%d seed=%d "
            "truncated=%d ids=[%s] texts=[%s] prompt=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_byte_fallback_for_newline(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[224];
  char texts[640];
  char prompt_text[128];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_byte_fallback_tokenizer(tokenizer_path,
                                          sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "AI\nedge", ids, sizeof(ids), texts, sizeof(texts),
      token_values, sizeof(token_values) / sizeof(token_values[0]), &seed,
      format, sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 13 && seed == 4368 && truncated == 0 &&
       token_values[0] == 2 && token_values[1] == 105 &&
       token_values[2] == 2364 && token_values[3] == 464 &&
       token_values[4] == 388 && token_values[5] == 367 &&
       token_values[6] == 303 && token_values[7] == 311 &&
       token_values[8] == 334 && token_values[9] == 7377 &&
       token_values[10] == 106 && token_values[11] == 105 &&
       token_values[12] == 4368 &&
       expect_string("newline byte fallback prompt token ids", ids,
                     "2,105,2364,464,388,367,303,311,334,7377,106,105,4368") &&
       expect_string("newline byte fallback prompt format",
                     format, "gemma4-chat-preview") &&
       expect_contains("newline byte fallback token texts", texts,
                       "334=<0x0A>") &&
       expect_string("newline byte fallback prompt text", prompt_text,
                     "AI\n edge");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "newline byte fallback mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text);
  }
  return ok;
#endif
}

static int test_prompt_preview_reports_truncation(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[256];
  char texts[1024];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_truncation_tokenizer(tokenizer_path,
                                       sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path,
      "one two three four five six seven eight nine ten eleven", ids,
      sizeof(ids), texts, sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  ok = count == 16 && seed == 4368 && truncated == 1 &&
       expect_string("truncated prompt token ids", ids,
                     "2,105,2364,1001,1002,1003,1004,1005,1006,1007,1008,"
                     "1009,1010,106,105,4368") &&
       expect_string("truncated prompt format", format,
                     "gemma4-chat-preview") &&
       expect_contains("truncated token texts", texts,
                       "1010=\xE2\x96\x81"
                       "ten") &&
       !strstr(texts, "eleven");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "truncated preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s]\n",
            count, seed, truncated, ids, texts);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_extended_prompt_capacity(void) {
#if defined(_WIN32)
  return 1;
#else
  char tokenizer_path[256];
  char ids[512];
  char texts[2048];
  char prompt_text[512];
  char format[64];
  int32_t token_values[32] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_truncation_tokenizer(tokenizer_path,
                                       sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path,
      "one two three four five six seven eight nine ten eleven twelve thirteen "
      "fourteen fifteen sixteen seventeen eighteen nineteen twenty",
      ids, sizeof(ids), texts, sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 26 && seed == 4368 && truncated == 0 &&
       expect_string("extended prompt token ids", ids,
                     "2,105,2364,1001,1002,1003,1004,1005,1006,1007,1008,"
                     "1009,1010,1011,1012,1013,1014,1015,1016,1017,1018,"
                     "1019,1020,106,105,4368") &&
       expect_string("extended prompt format", format,
                     "gemma4-chat-preview") &&
       expect_contains("extended token texts", texts,
                       "1020=\xE2\x96\x81"
                       "twenty") &&
       expect_contains("extended prompt text", prompt_text,
                       "nineteen twenty");
  unlink(tokenizer_path);
  if (!ok) {
    fprintf(stderr,
            "extended preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_tokenizer_config_chat_template_newlines(
    void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char ids[256];
  char texts[1024];
  char prompt_text[256];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_chat_template_tokenizer_bundle(dir, sizeof(dir),
                                                 tokenizer_path,
                                                 sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 12 && seed == 10 && truncated == 0 &&
       expect_string("chat template prompt token ids", ids,
                     "7,105,2364,10,1298,563,4242,106,10,105,4368,10") &&
       expect_string("chat template prompt format", format,
                     "gemma-chat-template") &&
       expect_contains("chat template token texts", texts, "10=<0x0A>") &&
       expect_string("chat template prompt text", prompt_text,
                     "where is Indonesia");
  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "chat template preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_assistant_role_chat_template(void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char ids[256];
  char texts[1024];
  char prompt_text[256];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_assistant_chat_template_tokenizer_bundle(
          dir, sizeof(dir), tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 12 && seed == 10 && truncated == 0 &&
       token_values[0] == 1 && token_values[10] == 8899 &&
       expect_string("assistant template prompt token ids", ids,
                     "1,105,2364,10,1298,563,4242,106,10,105,8899,10") &&
       expect_string("assistant template prompt format", format,
                     "gemma-chat-template") &&
       expect_contains("assistant template token texts", texts,
                       "8899=assistant") &&
       expect_string("assistant template prompt text", prompt_text,
                     "where is Indonesia");
  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "assistant template preview mismatch: count=%d seed=%d "
            "truncated=%d ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_chatml_template_without_bos(void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char ids[256];
  char texts[1024];
  char prompt_text[256];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_chatml_no_bos_tokenizer_bundle(
          dir, sizeof(dir), tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 11 && seed == 10 && truncated == 0 &&
       token_values[0] == 105 && token_values[9] == 8899 &&
       expect_string("chatml no bos prompt token ids", ids,
                     "105,2364,10,1298,563,4242,106,10,105,8899,10") &&
       expect_string("chatml no bos prompt format", format,
                     "chatml-chat-template") &&
       expect_contains("chatml no bos token texts", texts,
                       "105=<|im_start|>") &&
       expect_contains("chatml no bos token texts", texts,
                       "106=<|im_end|>") &&
       expect_string("chatml no bos prompt text", prompt_text,
                     "where is Indonesia");
  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "chatml no bos preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_llama3_header_chat_template(void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char ids[512];
  char texts[1536];
  char prompt_text[256];
  char format[64];
  int32_t token_values[24] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_llama3_chat_template_tokenizer_bundle(
          dir, sizeof(dir), tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 15 && seed == 10 && truncated == 0 &&
       token_values[0] == 128000 && token_values[1] == 128006 &&
       token_values[3] == 128007 && token_values[9] == 128009 &&
       token_values[11] == 78191 &&
       expect_string("llama3 prompt token ids", ids,
                     "128000,128006,882,128007,10,10,1298,563,4242,"
                     "128009,128006,78191,128007,10,10") &&
       expect_string("llama3 prompt format", format,
                     "llama3-chat-template") &&
       expect_contains("llama3 token texts", texts,
                       "128006=<|start_header_id|>") &&
       expect_contains("llama3 token texts", texts,
                       "128009=<|eot_id|>") &&
       expect_string("llama3 prompt text", prompt_text,
                     "where is Indonesia");
  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "llama3 preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

static int test_prompt_preview_uses_mistral_inst_chat_template(void) {
#if defined(_WIN32)
  return 1;
#else
  char dir[256];
  char tokenizer_path[512];
  char tokenizer_config_path[512];
  char ids[256];
  char texts[1024];
  char prompt_text[256];
  char format[64];
  int32_t token_values[16] = {0};
  int seed = 0;
  int truncated = 0;
  int count;
  int ok;

  if (!write_temp_mistral_inst_tokenizer_bundle(
          dir, sizeof(dir), tokenizer_path, sizeof(tokenizer_path))) {
    return 0;
  }
  count = preview_prompt_tokens_from_tokenizer(
      tokenizer_path, "where is Indonesia", ids, sizeof(ids), texts,
      sizeof(texts), token_values,
      sizeof(token_values) / sizeof(token_values[0]), &seed, format,
      sizeof(format), &truncated);
  describe_prompt_tokenizer_ids_and_text(tokenizer_path, ids, prompt_text,
                                         sizeof(prompt_text));
  ok = count == 6 && seed == 32002 && truncated == 0 &&
       token_values[0] == 1 && token_values[1] == 32001 &&
       token_values[5] == 32002 &&
       expect_string("mistral prompt token ids", ids,
                     "1,32001,1298,563,4242,32002") &&
       expect_string("mistral prompt format", format,
                     "mistral-inst-template") &&
       expect_contains("mistral token texts", texts, "32001=[INST]") &&
       expect_contains("mistral token texts", texts, "32002=[/INST]") &&
       expect_string("mistral prompt text", prompt_text,
                     "where is Indonesia");
  snprintf(tokenizer_config_path, sizeof(tokenizer_config_path),
           "%s/tokenizer_config.json", dir);
  unlink(tokenizer_config_path);
  unlink(tokenizer_path);
  rmdir(dir);
  if (!ok) {
    fprintf(stderr,
            "mistral preview mismatch: count=%d seed=%d truncated=%d "
            "ids=[%s] texts=[%s] prompt=[%s] format=[%s]\n",
            count, seed, truncated, ids, texts, prompt_text, format);
  }
  return ok;
#endif
}

int main(void) {
  if (!test_json_unicode_parsing()) {
    return 1;
  }
  if (!test_describe_tokenizer_decodes_unicode_and_hex_bytes()) {
    return 1;
  }
  if (!test_describe_tokenizer_decodes_byte_fallback_space()) {
    return 1;
  }
  if (!test_describe_tokenizer_decodes_repeated_gpt_markers()) {
    return 1;
  }
  if (!test_describe_tokenizer_decodes_array_vocab()) {
    return 1;
  }
  if (!test_describe_tokenizer_decodes_added_tokens()) {
    return 1;
  }
  if (!test_describe_tokenizer_decodes_added_tokens_decoder()) {
    return 1;
  }
  if (!test_tokenizer_index_search_preserves_added_token_precedence()) {
    return 1;
  }
  if (!test_prompt_word_token_skips_oversized_candidates()) {
    return 1;
  }
  if (!test_prompt_word_token_deduplicates_case_variants()) {
    return 1;
  }
  if (!test_prompt_word_token_skips_truncated_case_variants()) {
    return 1;
  }
  if (!test_prompt_word_scan_consumes_oversized_word()) {
    return 1;
  }
  if (!test_prompt_subword_uses_tokenizer_max_token_length()) {
    return 1;
  }
  if (!test_prompt_token_candidate_skips_vocab_rescan_after_indexed_miss()) {
    return 1;
  }
  if (!test_generated_preview_stops_at_control_token()) {
    return 1;
  }
  if (!test_generated_preview_stops_at_explicit_stop_token()) {
    return 1;
  }
  if (!test_generated_preview_stops_at_unknown_explicit_stop_token()) {
    return 1;
  }
  if (!test_generated_preview_skips_bracket_special_tokens()) {
    return 1;
  }
  if (!test_generated_preview_stops_at_bracket_eos_token()) {
    return 1;
  }
  if (!test_generated_preview_skips_added_tokens_marked_special()) {
    return 1;
  }
  if (!test_generated_preview_skips_added_tokens_decoder_marked_special()) {
    return 1;
  }
  if (!test_generated_preview_reuses_indexed_special_metadata()) {
    return 1;
  }
  if (!test_generated_text_status_classifies_preview_quality()) {
    return 1;
  }
  if (!test_generated_token_id_stop_detection()) {
    return 1;
  }
  if (!test_litert_generation_token_count_clamps()) {
    return 1;
  }
  if (!test_describe_prompt_preview_skips_chat_wrapper()) {
    return 1;
  }
  if (!test_resolve_generation_stop_token_ids_from_tokenizer()) {
    return 1;
  }
  if (!test_resolve_generation_stop_token_ids_from_added_tokens_decoder()) {
    return 1;
  }
  if (!test_resolve_generation_stop_token_ids_from_sidecar()) {
    return 1;
  }
  if (!test_resolve_generation_stop_token_ids_from_tokenizer_specials()) {
    return 1;
  }
  if (!test_resolve_generation_stop_token_ids_from_tokenizer_fallback()) {
    return 1;
  }
  if (!test_resolve_generation_stop_token_ids_from_model_sidecar()) {
    return 1;
  }
#if !defined(_WIN32)\n  if (!test_model_inspection_cache_concurrent_snapshots()) {\n    return 1;\n  }\n#endif\n  if (!test_model_inspection_cache_invalidates_generation_config_sidecar()) {
    return 1;
  }
  if (!test_model_inspection_cache_invalidates_tokenizer_special_sidecar()) {
    return 1;
  }
  if (!test_sidecar_snapshot_prefers_sibling_tokenizer_over_cached_hint()) {
    return 1;
  }
  if (!test_tokenizer_text_cache_invalidates_rewritten_tokenizer()) {
    return 1;
  }
  if (!test_text_file_cache_keeps_pinned_rewritten_tokenizer()) {
    return 1;
  }
  if (!test_text_file_cache_delta_reports_current_run_reads()) {
    return 1;
  }
  if (!test_token_id_lookup_cache_reuses_tokenizer_vocab_results()) {
    return 1;
  }
  if (!test_token_text_lookup_cache_reuses_tokenizer_vocab_results()) {
    return 1;
  }
  if (!test_text_file_cache_invalidates_rewritten_tokenizer_config()) {
    return 1;
  }
  if (!test_copy_generation_stop_info_from_inspection()) {
    return 1;
  }
  if (!test_prompt_preview_uses_unicode_vocab_tokens()) {
    return 1;
  }
  if (!test_prompt_preview_preserves_punctuation_tokens()) {
    return 1;
  }
  if (!test_prompt_preview_uses_array_vocab_tokens()) {
    return 1;
  }
  if (!test_prompt_preview_uses_added_special_tokens()) {
    return 1;
  }
  if (!test_prompt_preview_uses_added_tokens_decoder()) {
    return 1;
  }
  if (!test_prompt_preview_uses_greedy_subword_tokens()) {
    return 1;
  }
  if (!test_prompt_preview_uses_byte_fallback_for_unknown_words()) {
    return 1;
  }
  if (!test_prompt_preview_uses_byte_fallback_for_punctuation()) {
    return 1;
  }
  if (!test_prompt_preview_uses_byte_fallback_for_newline()) {
    return 1;
  }
  if (!test_prompt_preview_reports_truncation()) {
    return 1;
  }
  if (!test_prompt_preview_uses_extended_prompt_capacity()) {
    return 1;
  }
  if (!test_prompt_preview_uses_tokenizer_config_chat_template_newlines()) {
    return 1;
  }
  if (!test_prompt_preview_uses_assistant_role_chat_template()) {
    return 1;
  }
  if (!test_prompt_preview_uses_chatml_template_without_bos()) {
    return 1;
  }
  if (!test_prompt_preview_uses_llama3_header_chat_template()) {
    return 1;
  }
  if (!test_prompt_preview_uses_mistral_inst_chat_template()) {
    return 1;
  }
  return 0;
}
