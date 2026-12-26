//! Narrow C ABI for the backend-neutral session registry.
//!
//! Every exported operation contains Rust panics. Pointers must originate from
//! this API and must be consumed exactly once. The caller must quiesce all API
//! calls before destroying a registry context.

use aqli_edge_session_registry::{Lease, RegistryError, Reservation, SessionRegistry};
use std::ffi::c_void;
use std::panic::{catch_unwind, AssertUnwindSafe};

pub const AQLI_EDGE_REGISTRY_OK: u32 = 0;
pub const AQLI_EDGE_REGISTRY_INVALID_ARGUMENT: u32 = 1;
pub const AQLI_EDGE_REGISTRY_CAPACITY_EXHAUSTED: u32 = 2;
pub const AQLI_EDGE_REGISTRY_INVALID_HANDLE: u32 = 3;
pub const AQLI_EDGE_REGISTRY_CLOSING: u32 = 4;
pub const AQLI_EDGE_REGISTRY_INTERNAL_PANIC: u32 = 255;

#[repr(C)]
pub struct AqliEdgeRegistry {
    inner: SessionRegistry,
}

#[repr(C)]
pub struct AqliEdgeReservation {
    inner: Option<Reservation>,
}

#[repr(C)]
pub struct AqliEdgeLease {
    _inner: Lease,
}

fn status(error: RegistryError) -> u32 {
    match error {
        RegistryError::CapacityExhausted => AQLI_EDGE_REGISTRY_CAPACITY_EXHAUSTED,
        RegistryError::InvalidHandle | RegistryError::ReservationLost => {
            AQLI_EDGE_REGISTRY_INVALID_HANDLE
        }
        RegistryError::Closing => AQLI_EDGE_REGISTRY_CLOSING,
    }
}

fn guarded(operation: impl FnOnce() -> u32) -> u32 {
    catch_unwind(AssertUnwindSafe(operation)).unwrap_or(AQLI_EDGE_REGISTRY_INTERNAL_PANIC)
}

/// Create a bounded registry. On success, writes an owned opaque context.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_create(
    capacity: u32,
    out_registry: *mut *mut AqliEdgeRegistry,
) -> u32 {
    guarded(|| {
        if out_registry.is_null() || capacity == 0 {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: checked non-null; caller provides writable output storage.
        unsafe { *out_registry = std::ptr::null_mut() };
        let registry = Box::new(AqliEdgeRegistry {
            inner: SessionRegistry::new(capacity as usize),
        });
        // SAFETY: Box::into_raw transfers ownership to the C caller.
        unsafe { *out_registry = Box::into_raw(registry) };
        AQLI_EDGE_REGISTRY_OK
    })
}

/// Destroy a context after the caller has stopped and joined all API users.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_destroy(registry: *mut AqliEdgeRegistry) -> u32 {
    guarded(|| {
        if registry.is_null() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: pointer must be a live, uniquely-owned value returned by create.
        unsafe { drop(Box::from_raw(registry)) };
        AQLI_EDGE_REGISTRY_OK
    })
}

/// Reserve an unpublished slot. Cancel or publish the returned reservation once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_reserve(
    registry: *const AqliEdgeRegistry,
    out_reservation: *mut *mut AqliEdgeReservation,
    out_handle: *mut u64,
) -> u32 {
    guarded(|| {
        if registry.is_null() || out_reservation.is_null() || out_handle.is_null() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: output pointers were checked and are caller-owned writable storage.
        unsafe {
            *out_reservation = std::ptr::null_mut();
            *out_handle = 0;
        }
        // SAFETY: registry must be a live context returned by create; concurrent
        // ordinary operations are supported, concurrent destroy is not.
        let registry = unsafe { &*registry };
        match registry.inner.reserve() {
            Ok(reservation) => {
                let handle = reservation.handle();
                let boxed = Box::new(AqliEdgeReservation {
                    inner: Some(reservation),
                });
                // SAFETY: outputs are valid and ownership transfers to caller.
                unsafe {
                    *out_handle = handle;
                    *out_reservation = Box::into_raw(boxed);
                }
                AQLI_EDGE_REGISTRY_OK
            }
            Err(error) => status(error),
        }
    })
}

/// Publish a reservation and consume its opaque token exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_publish(
    reservation: *mut AqliEdgeReservation,
    out_handle: *mut u64,
) -> u32 {
    guarded(|| {
        if reservation.is_null() || out_handle.is_null() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: token must be a live value returned by reserve and not consumed.
        unsafe { *out_handle = 0 };
        let mut reservation = unsafe { Box::from_raw(reservation) };
        let Some(inner) = reservation.inner.take() else {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        };
        match inner.publish() {
            Ok(handle) => {
                // SAFETY: checked writable output pointer.
                unsafe { *out_handle = handle };
                AQLI_EDGE_REGISTRY_OK
            }
            Err(error) => status(error),
        }
    })
}

/// Cancel and consume an unpublished reservation; dropping it rolls back the slot.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_cancel(
    reservation: *mut AqliEdgeReservation,
) -> u32 {
    guarded(|| {
        if reservation.is_null() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: token must be a live value returned by reserve and not consumed.
        unsafe { drop(Box::from_raw(reservation)) };
        AQLI_EDGE_REGISTRY_OK
    })
}

/// Acquire a lease that keeps the session alive until release.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_acquire(
    registry: *const AqliEdgeRegistry,
    handle: u64,
    out_lease: *mut *mut AqliEdgeLease,
) -> u32 {
    guarded(|| {
        if registry.is_null() || out_lease.is_null() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: checked writable output pointer.
        unsafe { *out_lease = std::ptr::null_mut() };
        // SAFETY: registry must be a live context returned by create.
        let registry = unsafe { &*registry };
        match registry.inner.acquire(handle) {
            Ok(lease) => {
                let boxed = Box::new(AqliEdgeLease { _inner: lease });
                // SAFETY: ownership transfers to caller.
                unsafe { *out_lease = Box::into_raw(boxed) };
                AQLI_EDGE_REGISTRY_OK
            }
            Err(error) => status(error),
        }
    })
}

/// Release and consume a lease. A concurrent close may finish after this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_release(lease: *mut AqliEdgeLease) -> u32 {
    guarded(|| {
        if lease.is_null() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: token must be a live value returned by acquire and not consumed.
        unsafe { drop(Box::from_raw(lease)) };
        AQLI_EDGE_REGISTRY_OK
    })
}

/// Run a C operation while holding this session's Rust operation mutex.
/// The callback must not re-enter this lock or synchronously close this session.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_with_operation(
    lease: *const AqliEdgeLease,
    callback: Option<unsafe extern "C" fn(*mut c_void) -> u32>,
    user_data: *mut c_void,
) -> u32 {
    guarded(|| {
        if lease.is_null() || callback.is_none() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: lease and callback context remain valid until this synchronous call returns.
        let lease = unsafe { &*lease };
        let _operation = lease._inner.lock_operation();
        // SAFETY: callback was checked and caller guarantees its C ABI contract.
        unsafe { callback.expect("checked callback")(user_data) }
    })
}

/// Stop admission and wait until all leases for this handle have been released.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn aqli_edge_registry_close(
    registry: *const AqliEdgeRegistry,
    handle: u64,
) -> u32 {
    guarded(|| {
        if registry.is_null() {
            return AQLI_EDGE_REGISTRY_INVALID_ARGUMENT;
        }
        // SAFETY: registry must be a live context returned by create.
        let registry = unsafe { &*registry };
        registry.inner.close_and_drain(handle).map_or_else(status, |_| AQLI_EDGE_REGISTRY_OK)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn c_abi_lifecycle_reservation_lease_and_close() {
        let mut registry = std::ptr::null_mut();
        // SAFETY: output pointer is valid local storage.
        assert_eq!(unsafe { aqli_edge_registry_create(1, &mut registry) }, AQLI_EDGE_REGISTRY_OK);
        assert!(!registry.is_null());

        let mut reservation = std::ptr::null_mut();
        let mut handle = 0;
        // SAFETY: registry and output pointers are live and valid.
        assert_eq!(
            unsafe { aqli_edge_registry_reserve(registry, &mut reservation, &mut handle) },
            AQLI_EDGE_REGISTRY_OK
        );
        assert_ne!(handle, 0);
        let mut published = 0;
        // SAFETY: reservation is consumed exactly once; output is valid.
        assert_eq!(
            unsafe { aqli_edge_registry_publish(reservation, &mut published) },
            AQLI_EDGE_REGISTRY_OK
        );
        assert_eq!(published, handle);

        let mut lease = std::ptr::null_mut();
        // SAFETY: registry and output pointer are valid.
        assert_eq!(
            unsafe { aqli_edge_registry_acquire(registry, handle, &mut lease) },
            AQLI_EDGE_REGISTRY_OK
        );
        assert!(!lease.is_null());
        // SAFETY: lease is consumed exactly once.
        assert_eq!(unsafe { aqli_edge_registry_release(lease) }, AQLI_EDGE_REGISTRY_OK);
        // SAFETY: registry is live and no leases remain.
        assert_eq!(unsafe { aqli_edge_registry_close(registry, handle) }, AQLI_EDGE_REGISTRY_OK);
        // SAFETY: registry is uniquely owned and no API calls are in flight.
        assert_eq!(unsafe { aqli_edge_registry_destroy(registry) }, AQLI_EDGE_REGISTRY_OK);
    }

    #[test]
    fn c_callback_runs_inside_an_acquired_session_lease() {
        unsafe extern "C" fn callback(user_data: *mut c_void) -> u32 {
            // SAFETY: the test passes a live pointer to a u32 for this call.
            let value = unsafe { &mut *(user_data.cast::<u32>()) };
            *value += 1;
            AQLI_EDGE_REGISTRY_OK
        }

        let mut registry = std::ptr::null_mut();
        // SAFETY: output pointer is valid local storage.
        assert_eq!(unsafe { aqli_edge_registry_create(1, &mut registry) }, AQLI_EDGE_REGISTRY_OK);
        let mut reservation = std::ptr::null_mut();
        let mut handle = 0;
        // SAFETY: registry and output pointers are live.
        assert_eq!(unsafe { aqli_edge_registry_reserve(registry, &mut reservation, &mut handle) }, AQLI_EDGE_REGISTRY_OK);
        let mut published = 0;
        // SAFETY: reservation is consumed once.
        assert_eq!(unsafe { aqli_edge_registry_publish(reservation, &mut published) }, AQLI_EDGE_REGISTRY_OK);
        let mut lease = std::ptr::null_mut();
        // SAFETY: registry and output pointer are live.
        assert_eq!(unsafe { aqli_edge_registry_acquire(registry, handle, &mut lease) }, AQLI_EDGE_REGISTRY_OK);
        let mut value = 41u32;
        // SAFETY: lease, callback, and user data remain valid for the synchronous call.
        assert_eq!(unsafe { aqli_edge_registry_with_operation(lease, Some(callback), (&mut value as *mut u32).cast()) }, AQLI_EDGE_REGISTRY_OK);
        assert_eq!(value, 42);
        // SAFETY: lease is consumed once; no users remain before close/destroy.
        assert_eq!(unsafe { aqli_edge_registry_release(lease) }, AQLI_EDGE_REGISTRY_OK);
        assert_eq!(unsafe { aqli_edge_registry_close(registry, handle) }, AQLI_EDGE_REGISTRY_OK);
        assert_eq!(unsafe { aqli_edge_registry_destroy(registry) }, AQLI_EDGE_REGISTRY_OK);
    }

    #[test]
    fn invalid_arguments_are_reported_without_panicking() {
        // SAFETY: null pointers are explicitly rejected before dereference.
        assert_eq!(
            unsafe { aqli_edge_registry_create(0, std::ptr::null_mut()) },
            AQLI_EDGE_REGISTRY_INVALID_ARGUMENT
        );
        // SAFETY: null pointers are explicitly rejected.
        assert_eq!(
            unsafe { aqli_edge_registry_destroy(std::ptr::null_mut()) },
            AQLI_EDGE_REGISTRY_INVALID_ARGUMENT
        );
    }
}
