#include "aqli_edge_session_bridge.h"

#include <stdlib.h>

struct AqliEdgeSessionBridge {
  AqliEdgeRegistry *registry;
};

typedef struct {
  AqliEdgeSessionOperation operation;
  uint64_t handle;
  void *user_data;
} AqliEdgeOperationContext;

typedef struct {
  AqliEdgeSessionDestroy destroy;
  uint64_t handle;
  void *user_data;
} AqliEdgeDestroyContext;

static uint32_t invoke_operation(void *opaque) {
  AqliEdgeOperationContext *context = (AqliEdgeOperationContext *)opaque;
  return context->operation(context->handle, context->user_data);
}

static uint32_t invoke_destroy(void *opaque) {
  AqliEdgeDestroyContext *context = (AqliEdgeDestroyContext *)opaque;
  return context->destroy(context->handle, context->user_data);
}

uint32_t aqli_edge_session_bridge_create(uint32_t capacity,
                                         AqliEdgeSessionBridge **out_bridge) {
  AqliEdgeSessionBridge *bridge;
  uint32_t status;

  if (out_bridge == NULL || capacity == 0) {
    return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
  }
  *out_bridge = NULL;
  bridge = (AqliEdgeSessionBridge *)calloc(1, sizeof(*bridge));
  if (bridge == NULL) {
    return AQLI_EDGE_REGISTRY_INTERNAL_PANIC;
  }
  status = aqli_edge_registry_create(capacity, &bridge->registry);
  if (status != AQLI_EDGE_REGISTRY_OK) {
    free(bridge);
    return status;
  }
  *out_bridge = bridge;
  return AQLI_EDGE_REGISTRY_OK;
}

uint32_t aqli_edge_session_bridge_destroy(AqliEdgeSessionBridge *bridge) {
  uint32_t status;

  if (bridge == NULL || bridge->registry == NULL) {
    return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
  }
  status = aqli_edge_registry_destroy(bridge->registry);
  if (status == AQLI_EDGE_REGISTRY_OK) {
    bridge->registry = NULL;
    free(bridge);
  }
  return status;
}

uint32_t aqli_edge_session_bridge_open(
    AqliEdgeSessionBridge *bridge, AqliEdgeSessionPrepare prepare,
    AqliEdgeSessionDestroy rollback, void *user_data, uint64_t *out_handle) {
  AqliEdgeReservation *reservation = NULL;
  uint64_t reserved_handle = 0;
  uint64_t published_handle = 0;
  uint32_t status;

  if (out_handle != NULL) {
    *out_handle = 0;
  }
  if (bridge == NULL || bridge->registry == NULL || prepare == NULL ||
      out_handle == NULL) {
    return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
  }

  status = aqli_edge_registry_reserve(bridge->registry, &reservation,
                                      &reserved_handle);
  if (status != AQLI_EDGE_REGISTRY_OK) {
    return status;
  }

  status = prepare(reserved_handle, user_data);
  if (status != AQLI_EDGE_REGISTRY_OK) {
    uint32_t cancel_status = aqli_edge_registry_cancel(reservation);
    return cancel_status == AQLI_EDGE_REGISTRY_OK ? status : cancel_status;
  }

  status = aqli_edge_registry_publish(reservation, &published_handle);
  if (status != AQLI_EDGE_REGISTRY_OK) {
    if (rollback != NULL) {
      (void)rollback(reserved_handle, user_data);
    }
    return status;
  }
  if (published_handle == 0 || published_handle != reserved_handle) {
    /* Publication consumed the reservation. Retire the unexpected published
     * handle before rolling backend resources back. */
    if (published_handle != 0) {
      (void)aqli_edge_registry_close(bridge->registry, published_handle);
    } else {
      (void)aqli_edge_registry_close(bridge->registry, reserved_handle);
    }
    if (rollback != NULL) {
      (void)rollback(reserved_handle, user_data);
    }
    return AQLI_EDGE_REGISTRY_INTERNAL_PANIC;
  }

  *out_handle = published_handle;
  return AQLI_EDGE_REGISTRY_OK;
}

uint32_t aqli_edge_session_bridge_execute(
    AqliEdgeSessionBridge *bridge, uint64_t handle,
    AqliEdgeSessionOperation operation, void *user_data) {
  AqliEdgeLease *lease = NULL;
  AqliEdgeOperationContext context;
  uint32_t status;
  uint32_t operation_status;
  uint32_t release_status;

  if (bridge == NULL || bridge->registry == NULL || handle == 0 ||
      operation == NULL) {
    return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
  }

  status = aqli_edge_registry_acquire(bridge->registry, handle, &lease);
  if (status != AQLI_EDGE_REGISTRY_OK) {
    return status;
  }

  context.operation = operation;
  context.handle = handle;
  context.user_data = user_data;
  operation_status =
      aqli_edge_registry_with_operation(lease, invoke_operation, &context);
  release_status = aqli_edge_registry_release(lease);

  if (operation_status != AQLI_EDGE_REGISTRY_OK) {
    return operation_status;
  }
  return release_status;
}

uint32_t aqli_edge_session_bridge_close(
    AqliEdgeSessionBridge *bridge, uint64_t handle,
    AqliEdgeSessionDestroy destroy, void *user_data) {
  AqliEdgeDestroyContext context;
  uint32_t status;

  if (bridge == NULL || bridge->registry == NULL || handle == 0 ||
      destroy == NULL) {
    return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
  }

  status = aqli_edge_registry_close(bridge->registry, handle);
  if (status != AQLI_EDGE_REGISTRY_OK) {
    return status;
  }

  context.destroy = destroy;
  context.handle = handle;
  context.user_data = user_data;
  return invoke_destroy(&context);
}
