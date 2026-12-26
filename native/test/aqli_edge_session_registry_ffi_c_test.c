#include "aqli_edge_session_registry_ffi.h"

#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>

#define CHECK(expr) do { \
  if (!(expr)) { \
    fprintf(stderr, "CHECK failed at %s:%d: %s\\n", __FILE__, __LINE__, #expr); \
    return 1; \
  } \
} while (0)

typedef struct {
  const AqliEdgeRegistry *registry;
  uint64_t handle;
  atomic_int finished;
  uint32_t close_status;
} CloseContext;

static void *close_on_worker(void *opaque) {
  CloseContext *context = (CloseContext *)opaque;
  context->close_status =
      aqli_edge_registry_close(context->registry, context->handle);
  atomic_store_explicit(&context->finished, 1, memory_order_release);
  return NULL;
}

static int verify_close_drains_outstanding_lease(void) {
  AqliEdgeRegistry *registry = NULL;
  AqliEdgeReservation *reservation = NULL;
  AqliEdgeLease *held_lease = NULL;
  AqliEdgeLease *probe_lease = NULL;
  uint64_t reserved_handle = 0;
  uint64_t handle = 0;
  pthread_t closer;
  CloseContext context;
  uint32_t acquire_status = AQLI_EDGE_REGISTRY_OK;
  int observed_closing = 0;
  unsigned int attempt;

  CHECK(aqli_edge_registry_create(1, &registry) == AQLI_EDGE_REGISTRY_OK);
  CHECK(aqli_edge_registry_reserve(registry, &reservation, &reserved_handle) ==
        AQLI_EDGE_REGISTRY_OK);
  CHECK(aqli_edge_registry_publish(reservation, &handle) == AQLI_EDGE_REGISTRY_OK);
  CHECK(handle == reserved_handle);
  CHECK(aqli_edge_registry_acquire(registry, handle, &held_lease) ==
        AQLI_EDGE_REGISTRY_OK);

  context.registry = registry;
  context.handle = handle;
  context.close_status = AQLI_EDGE_REGISTRY_INTERNAL_PANIC;
  atomic_init(&context.finished, 0);
  CHECK(pthread_create(&closer, NULL, close_on_worker, &context) == 0);

  /* Wait until close has atomically stopped admission of new leases. */
  for (attempt = 0; attempt < 1000000U; ++attempt) {
    acquire_status = aqli_edge_registry_acquire(registry, handle, &probe_lease);
    if (acquire_status == AQLI_EDGE_REGISTRY_CLOSING) {
      observed_closing = 1;
      break;
    }
    if (acquire_status != AQLI_EDGE_REGISTRY_OK || probe_lease == NULL) {
      break;
    }
    (void)aqli_edge_registry_release(probe_lease);
    probe_lease = NULL;
    sched_yield();
  }

  CHECK(observed_closing);
  CHECK(probe_lease == NULL);
  CHECK(atomic_load_explicit(&context.finished, memory_order_acquire) == 0);

  /* The close worker may finish only after the outstanding lease is released. */
  CHECK(aqli_edge_registry_release(held_lease) == AQLI_EDGE_REGISTRY_OK);
  held_lease = NULL;
  CHECK(pthread_join(closer, NULL) == 0);
  CHECK(atomic_load_explicit(&context.finished, memory_order_acquire) == 1);
  CHECK(context.close_status == AQLI_EDGE_REGISTRY_OK);
  CHECK(aqli_edge_registry_acquire(registry, handle, &probe_lease) ==
        AQLI_EDGE_REGISTRY_INVALID_HANDLE);
  CHECK(probe_lease == NULL);
  CHECK(aqli_edge_registry_destroy(registry) == AQLI_EDGE_REGISTRY_OK);
  return 0;
}

int main(void) {
  AqliEdgeRegistry *registry = NULL;
  AqliEdgeReservation *reservation = NULL;
  AqliEdgeLease *lease = NULL;
  uint64_t reserved_handle = 0;
  uint64_t active_handle = 0;

  CHECK(aqli_edge_registry_create(1, &registry) == AQLI_EDGE_REGISTRY_OK);
  CHECK(registry != NULL);

  /* Cancellation must roll back the unpublished slot. */
  CHECK(aqli_edge_registry_reserve(registry, &reservation, &reserved_handle) ==
        AQLI_EDGE_REGISTRY_OK);
  CHECK(reservation != NULL);
  CHECK(reserved_handle != 0);
  CHECK(aqli_edge_registry_cancel(reservation) == AQLI_EDGE_REGISTRY_OK);
  reservation = NULL;

  /* A fresh reservation must succeed after rollback. */
  CHECK(aqli_edge_registry_reserve(registry, &reservation, &reserved_handle) ==
        AQLI_EDGE_REGISTRY_OK);
  CHECK(aqli_edge_registry_publish(reservation, &active_handle) ==
        AQLI_EDGE_REGISTRY_OK);
  reservation = NULL;
  CHECK(active_handle == reserved_handle);

  /* Capacity is bounded and active handles can be leased. */
  CHECK(aqli_edge_registry_reserve(registry, &reservation, &reserved_handle) ==
        AQLI_EDGE_REGISTRY_CAPACITY_EXHAUSTED);
  CHECK(reservation == NULL);
  CHECK(reserved_handle == 0);

  CHECK(aqli_edge_registry_acquire(registry, active_handle, &lease) ==
        AQLI_EDGE_REGISTRY_OK);
  CHECK(lease != NULL);
  CHECK(aqli_edge_registry_release(lease) == AQLI_EDGE_REGISTRY_OK);
  lease = NULL;

  CHECK(aqli_edge_registry_close(registry, active_handle) == AQLI_EDGE_REGISTRY_OK);
  CHECK(aqli_edge_registry_acquire(registry, active_handle, &lease) ==
        AQLI_EDGE_REGISTRY_INVALID_HANDLE);
  CHECK(lease == NULL);

  CHECK(aqli_edge_registry_destroy(registry) == AQLI_EDGE_REGISTRY_OK);
  CHECK(verify_close_drains_outstanding_lease() == 0);
  puts("C ABI session registry lifecycle and close-drain tests passed");
  return 0;
}
