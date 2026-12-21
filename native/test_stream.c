#include <stdio.h>
#include <stdlib.h>
#include "aqli_edge_runtime.h"

void callback(const char* token, int id, int is_final, void* user_data) {
    printf("Token: %d, text: '%s', is_final: %d\n", id, token, is_final);
    if (is_final) {
        printf("Final token received!\n");
    }
}

int main() {
    uint64_t handle = 0;
    int open_res = aqli_edge_runtime_open_model("memory://example-model", "text", &handle);
    if (open_res != 0 || handle == 0) {
        printf("Failed to load model\n");
        return 1;
    }
    
    char out_text[256];
    size_t out_text_len = sizeof(out_text);
    
    printf("Running operation...\n");
    int result = aqli_edge_runtime_run_operation_streaming(
        handle,
        "test prompt",
        "text",
        NULL,
        NULL,
        2, // max_generated_tokens
        callback,
        NULL,
        out_text,
        &out_text_len
    );
    
    printf("Result: %d\n", result);
    return 0;
}
