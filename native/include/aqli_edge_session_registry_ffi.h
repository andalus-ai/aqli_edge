#ifndef AQLI_EDGE_SESSION_REGISTRY_FFI_H_
#define AQLI_EDGE_SESSION_REGISTRY_FFI_H_

#include <stdint.h>

#if defined(_WIN32)
#if defined(AQLI_EDGE_SESSION_REGISTRY_FFI_BUILD)
#define AQLI_EDGE_REGISTRY_EXPORT __declspec(dllexport)
#else
#define AQLI_EDGE_REGISTRY_EXPORT
#endif
#else
#define AQLI_EDGE_REGISTRY_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct AqliEdgeRegistry AqliEdgeRegistry;
typedef struct AqliEdgeReservation AqliEdgeReservation;
typedef struct AqliEdgeLease AqliEdgeLease;
typedef uint32_t (*AqliEdgeRegistryOperation)(void *user_data);

enum {
  AQLI_EDGE_REGISTRY_OK = 0,
  AQLI_EDGE_REGISTRY_INVALID_ARGUMENT = 1,
  AQLI_EDGE_REGISTRY_CAPACITY_EXHAUSTED = 2,
  AQLI_EDGE_REGISTRY_INVALID_HANDLE = 3,
  AQLI_EDGE_REGISTRY_CLOSING = 4,
  AQLI_EDGE_REGISTRY_INTERNAL_PANIC = 255
};

/* All returned objects are opaque and must be consumed exactly once.
 * Do not pass fabricated, stale, or already-consumed pointers.
 * Stop/join all users before destroy; destroy must not race any API call. */
AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_create(uint32_t capacity, AqliEdgeRegistry **out_registry);
AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_destroy(AqliEdgeRegistry *registry);

AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_reserve(const AqliEdgeRegistry *registry,
                           AqliEdgeReservation **out_reservation,
                           uint64_t *out_handle);
AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_publish(AqliEdgeReservation *reservation,
                           uint64_t *out_handle);
AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_cancel(AqliEdgeReservation *reservation);

AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_acquire(const AqliEdgeRegistry *registry, uint64_t handle,
                           AqliEdgeLease **out_lease);
AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_release(AqliEdgeLease *lease);
/* Executes callback under the session operation lock. Do not re-enter the
 * lock or synchronously close the same session from the callback. */
AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_with_operation(const AqliEdgeLease *lease,
                                  AqliEdgeRegistryOperation callback,
                                  void *user_data);
AQLI_EDGE_REGISTRY_EXPORT uint32_t
aqli_edge_registry_close(const AqliEdgeRegistry *registry, uint64_t handle);

#ifdef __cplusplus
}
#endif

#endif /* AQLI_EDGE_SESSION_REGISTRY_FFI_H_ */
