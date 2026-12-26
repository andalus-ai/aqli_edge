#include "aqli_edge_session_registry_ffi.h"

#include <stdint.h>
#include <stdio.h>

#define CHECK(expr) do { \
  if (!(expr)) { \
    fprintf(stderr, "CHECK failed at %s:%d: %s\n", __FILE__, __LINE__, #expr); \
    return 1; \
  } \
} while (0)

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
  puts("C ABI session registry smoke test passed");
  return 0;
}
