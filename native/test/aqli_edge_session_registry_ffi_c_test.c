#include "aqli_edge_session_registry_ffi.h"

#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>

#define CHECK(expr) do { \
  if (!(expr)) { \
    fprintf(stderr, "CHECK failed at %s:%d: %s\n", __FILE__, __LINE__, #expr); \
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


#define OPERATION_WORKERS 8
#define OPERATIONS_PER_WORKER 250

typedef struct {
  atomic_int active_callbacks;
  atomic_int overlap_detected;
  atomic_uint completed_callbacks;
} OperationContext;

typedef struct {
  const AqliEdgeRegistry *registry;
  uint64_t handle;
  OperationContext *operation_context;
  uint32_t status;
} OperationWorker;

static uint32_t observe_serialized_operation(void *opaque) {
  OperationContext *context = (OperationContext *)opaque;
  int previous = atomic_fetch_add_explicit(
      &context->active_callbacks, 1, memory_order_acq_rel);
  if (previous != 0) {
    atomic_store_explicit(&context->overlap_detected, 1, memory_order_release);
  }
  /* Encourage scheduler interleaving while the Rust per-session lock is held. */
  sched_yield();
  atomic_fetch_add_explicit(&context->completed_callbacks, 1,
                            memory_order_relaxed);
  atomic_fetch_sub_explicit(&context->active_callbacks, 1, memory_order_release);
  return AQLI_EDGE_REGISTRY_OK;
}

static void *run_serialized_operations(void *opaque) {
  OperationWorker *worker = (OperationWorker *)opaque;
  AqliEdgeLease *lease = NULL;
  unsigned int i;

  worker->status = aqli_edge_registry_acquire(
      worker->registry, worker->handle, &lease);
  if (worker->status != AQLI_EDGE_REGISTRY_OK) {
    return NULL;
  }
  for (i = 0; i < OPERATIONS_PER_WORKER; ++i) {
    worker->status = aqli_edge_registry_with_operation(
        lease, observe_serialized_operation, worker->operation_context);
    if (worker->status != AQLI_EDGE_REGISTRY_OK) {
      break;
    }
  }
  {
    uint32_t release_status = aqli_edge_registry_release(lease);
    if (worker->status == AQLI_EDGE_REGISTRY_OK) {
      worker->status = release_status;
    }
  }
  return NULL;
}

static int verify_same_session_operations_are_serialized(void) {
  AqliEdgeRegistry *registry = NULL;
  AqliEdgeReservation *reservation = NULL;
  uint64_t reserved_handle = 0;
  uint64_t handle = 0;
  pthread_t threads[OPERATION_WORKERS];
  OperationWorker workers[OPERATION_WORKERS];
  OperationContext context;
  unsigned int i;
  unsigned int launched = 0;

  atomic_init(&context.active_callbacks, 0);
  atomic_init(&context.overlap_detected, 0);
  atomic_init(&context.completed_callbacks, 0);

  CHECK(aqli_edge_registry_create(1, &registry) == AQLI_EDGE_REGISTRY_OK);
  CHECK(aqli_edge_registry_reserve(registry, &reservation, &reserved_handle) ==
        AQLI_EDGE_REGISTRY_OK);
  CHECK(aqli_edge_registry_publish(reservation, &handle) == AQLI_EDGE_REGISTRY_OK);
  CHECK(handle == reserved_handle);

  for (i = 0; i < OPERATION_WORKERS; ++i) {
    workers[i].registry = registry;
    workers[i].handle = handle;
    workers[i].operation_context = &context;
    workers[i].status = AQLI_EDGE_REGISTRY_INTERNAL_PANIC;
    if (pthread_create(&threads[i], NULL, run_serialized_operations,
                       &workers[i]) != 0) {
      unsigned int joined;
      for (joined = 0; joined < launched; ++joined) {
        (void)pthread_join(threads[joined], NULL);
      }
      (void)aqli_edge_registry_close(registry, handle);
      (void)aqli_edge_registry_destroy(registry);
      return 1;
    }
    launched++;
  }

  for (i = 0; i < launched; ++i) {
    CHECK(pthread_join(threads[i], NULL) == 0);
    CHECK(workers[i].status == AQLI_EDGE_REGISTRY_OK);
  }

  CHECK(atomic_load_explicit(&context.overlap_detected, memory_order_acquire) == 0);
  CHECK(atomic_load_explicit(&context.active_callbacks, memory_order_acquire) == 0);
  CHECK(atomic_load_explicit(&context.completed_callbacks, memory_order_relaxed) ==
        OPERATION_WORKERS * OPERATIONS_PER_WORKER);
  CHECK(aqli_edge_registry_close(registry, handle) == AQLI_EDGE_REGISTRY_OK);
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
  CHECK(verify_same_session_operations_are_serialized() == 0);
  puts("C ABI lifecycle, close-drain, and operation-serialization tests passed");
  return 0;
}
