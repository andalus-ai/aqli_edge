#ifndef AQLI_EDGE_SESSION_BRIDGE_H_
#define AQLI_EDGE_SESSION_BRIDGE_H_

#include "aqli_edge_session_registry_ffi.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct AqliEdgeSessionBridge AqliEdgeSessionBridge;
typedef uint32_t (*AqliEdgeSessionPrepare)(uint64_t handle, void *user_data);
typedef uint32_t (*AqliEdgeSessionOperation)(uint64_t handle, void *user_data);
typedef uint32_t (*AqliEdgeSessionDestroy)(uint64_t handle, void *user_data);

/* Creates a bridge with a bounded number of concurrently published sessions.
 * The bridge owns the Rust registry, but not backend resources. */
uint32_t aqli_edge_session_bridge_create(uint32_t capacity,
                                         AqliEdgeSessionBridge **out_bridge);

/* Destroys the registry. Caller must stop/join every bridge user first and
 * close every published session. */
uint32_t aqli_edge_session_bridge_destroy(AqliEdgeSessionBridge *bridge);

/* Prepare runs against an unpublished reservation. On prepare failure the
 * reservation is cancelled. Publish happens only after prepare succeeds.
 * rollback is called if publication fails after successful preparation.
 * The output handle is zero on every failure. */
uint32_t aqli_edge_session_bridge_open(
    AqliEdgeSessionBridge *bridge, AqliEdgeSessionPrepare prepare,
    AqliEdgeSessionDestroy rollback, void *user_data, uint64_t *out_handle);

/* Acquires a lease, serializes the callback with other operations on this
 * session, then releases the lease. The callback must not re-enter the same
 * session or synchronously close it. */
uint32_t aqli_edge_session_bridge_execute(
    AqliEdgeSessionBridge *bridge, uint64_t handle,
    AqliEdgeSessionOperation operation, void *user_data);

/* Stops admission, drains active operations, then destroys backend resources.
 * If destroy fails, the registry handle is already closed; caller must treat
 * the backend slot as quarantined and must not reuse it automatically. */
uint32_t aqli_edge_session_bridge_close(
    AqliEdgeSessionBridge *bridge, uint64_t handle,
    AqliEdgeSessionDestroy destroy, void *user_data);

#ifdef __cplusplus
}
#endif

#endif /* AQLI_EDGE_SESSION_BRIDGE_H_ */
