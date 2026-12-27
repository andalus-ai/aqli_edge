#include "aqli_edge_session_bridge.h"

#include <assert.h>
#include <stdint.h>
#include <stdio.h>

typedef struct {
  int prepared;
  int rolled_back;
  int destroyed;
  int operations;
  int fail_prepare;
} TestContext;

static uint32_t prepare_session(uint64_t handle, void *opaque) {
  TestContext *context = (TestContext *)opaque;
  assert(handle != 0);
  if (context->fail_prepare) {
    return 73;
  }
  context->prepared++;
  return AQLI_EDGE_REGISTRY_OK;
}

static uint32_t rollback_session(uint64_t handle, void *opaque) {
  TestContext *context = (TestContext *)opaque;
  assert(handle != 0);
  context->rolled_back++;
  return AQLI_EDGE_REGISTRY_OK;
}

static uint32_t run_operation(uint64_t handle, void *opaque) {
  TestContext *context = (TestContext *)opaque;
  assert(handle != 0);
  context->operations++;
  return AQLI_EDGE_REGISTRY_OK;
}

static uint32_t destroy_session(uint64_t handle, void *opaque) {
  TestContext *context = (TestContext *)opaque;
  assert(handle != 0);
  context->destroyed++;
  return AQLI_EDGE_REGISTRY_OK;
}

int main(void) {
  AqliEdgeSessionBridge *bridge = NULL;
  TestContext context = {0};
  uint64_t handle = UINT64_MAX;

  assert(aqli_edge_session_bridge_create(1, &bridge) ==
         AQLI_EDGE_REGISTRY_OK);
  assert(bridge != NULL);

  context.fail_prepare = 1;
  assert(aqli_edge_session_bridge_open(bridge, prepare_session,
                                       rollback_session, &context, &handle) ==
         73);
  assert(handle == 0);
  assert(context.prepared == 0);
  assert(context.rolled_back == 0);

  context.fail_prepare = 0;
  assert(aqli_edge_session_bridge_open(bridge, prepare_session,
                                       rollback_session, &context, &handle) ==
         AQLI_EDGE_REGISTRY_OK);
  assert(handle != 0);
  assert(context.prepared == 1);

  assert(aqli_edge_session_bridge_execute(bridge, handle, run_operation,
                                          &context) == AQLI_EDGE_REGISTRY_OK);
  assert(context.operations == 1);

  assert(aqli_edge_session_bridge_close(bridge, handle, destroy_session,
                                        &context) == AQLI_EDGE_REGISTRY_OK);
  assert(context.destroyed == 1);
  assert(aqli_edge_session_bridge_execute(bridge, handle, run_operation,
                                          &context) ==
         AQLI_EDGE_REGISTRY_INVALID_HANDLE);
  assert(context.operations == 1);

  assert(aqli_edge_session_bridge_destroy(bridge) == AQLI_EDGE_REGISTRY_OK);
  puts("session registry bridge test passed");
  return 0;
}
