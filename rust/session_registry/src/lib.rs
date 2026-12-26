//! Backend-neutral, bounded model-session registry.
//!
//! This crate is the first Rust-owned runtime component. It deliberately does
//! not own LiteRT/ONNX objects or expose a C ABI yet. The native C runtime can
//! adopt it behind a narrow FFI boundary after the contract and tests mature.

use std::sync::{Arc, Condvar, Mutex, MutexGuard};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RegistryError {
    CapacityExhausted,
    InvalidHandle,
    Closing,
    ReservationLost,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum SlotState {
    Free,
    Reserved,
    Active,
    Closing,
    Retired,
}

struct Session {
    lease_count: Mutex<usize>,
    drained: Condvar,
    operation: Mutex<()>,
}

impl Session {
    fn new() -> Self {
        Self {
            lease_count: Mutex::new(0),
            drained: Condvar::new(),
            operation: Mutex::new(()),
        }
    }
}

struct Slot {
    generation: u32,
    state: SlotState,
    session: Option<Arc<Session>>,
}

impl Slot {
    fn empty() -> Self {
        Self {
            generation: 0,
            state: SlotState::Free,
            session: None,
        }
    }
}

struct RegistryInner {
    slots: Mutex<Vec<Slot>>,
}

#[derive(Clone)]
pub struct SessionRegistry {
    inner: Arc<RegistryInner>,
}

impl SessionRegistry {
    pub fn new(capacity: usize) -> Self {
        assert!(capacity > 0 && capacity <= u32::MAX as usize);
        Self {
            inner: Arc::new(RegistryInner {
                slots: Mutex::new((0..capacity).map(|_| Slot::empty()).collect()),
            }),
        }
    }

    /// Reserve an unpublished slot. Dropping the reservation rolls it back.
    pub fn reserve(&self) -> Result<Reservation, RegistryError> {
        let mut slots = lock(&self.inner.slots);
        let (index, slot) = slots
            .iter_mut()
            .enumerate()
            .find(|(_, slot)| slot.state == SlotState::Free && slot.generation < u32::MAX)
            .ok_or(RegistryError::CapacityExhausted)?;

        // Never wrap generations: a wrapped handle could make an ancient
        // stale handle valid again (the ABA problem). Exhausted slots retire.
        slot.generation += 1;
        slot.state = SlotState::Reserved;
        let session = Arc::new(Session::new());
        slot.session = Some(Arc::clone(&session));

        Ok(Reservation {
            inner: Arc::clone(&self.inner),
            index,
            generation: slot.generation,
            handle: encode_handle(index, slot.generation),
            session,
            published: false,
        })
    }

    /// Admit an operation only while the slot is ACTIVE.
    pub fn acquire(&self, handle: u64) -> Result<Lease, RegistryError> {
        let (index, generation) = decode_handle(handle)?;
        let slots = lock(&self.inner.slots);
        let slot = slots.get(index).ok_or(RegistryError::InvalidHandle)?;
        if slot.generation != generation {
            return Err(RegistryError::InvalidHandle);
        }
        match slot.state {
            SlotState::Active => {}
            SlotState::Closing => return Err(RegistryError::Closing),
            SlotState::Free | SlotState::Reserved | SlotState::Retired => {
                return Err(RegistryError::InvalidHandle);
            }
        }
        let session = slot
            .session
            .as_ref()
            .cloned()
            .ok_or(RegistryError::InvalidHandle)?;
        let mut count = lock(&session.lease_count);
        *count = count.checked_add(1).ok_or(RegistryError::CapacityExhausted)?;
        drop(count);
        drop(slots);
        Ok(Lease { session })
    }

    /// Stop admission, wait for all admitted operations, then free the slot.
    /// This is intentionally unbounded: timeout is never permission to destroy
    /// resources while an operation may still be using them.
    pub fn close_and_drain(&self, handle: u64) -> Result<(), RegistryError> {
        let (index, generation) = decode_handle(handle)?;
        let session = {
            let mut slots = lock(&self.inner.slots);
            let slot = slots.get_mut(index).ok_or(RegistryError::InvalidHandle)?;
            if slot.generation != generation {
                return Err(RegistryError::InvalidHandle);
            }
            match slot.state {
                SlotState::Active => slot.state = SlotState::Closing,
                SlotState::Closing => return Err(RegistryError::Closing),
                SlotState::Free | SlotState::Reserved | SlotState::Retired => {
                    return Err(RegistryError::InvalidHandle);
                }
            }
            slot.session
                .as_ref()
                .cloned()
                .ok_or(RegistryError::InvalidHandle)?
        };

        let mut count = lock(&session.lease_count);
        while *count != 0 {
            count = session
                .drained
                .wait(count)
                .unwrap_or_else(std::sync::PoisonError::into_inner);
        }
        drop(count);

        let mut slots = lock(&self.inner.slots);
        let slot = slots.get_mut(index).ok_or(RegistryError::InvalidHandle)?;
        if slot.generation != generation || slot.state != SlotState::Closing {
            return Err(RegistryError::InvalidHandle);
        }
        slot.session = None;
        slot.state = if slot.generation == u32::MAX { SlotState::Retired } else { SlotState::Free };
        Ok(())
    }

    #[cfg(test)]
    fn state_for_test(&self, handle: u64) -> Option<SlotState> {
        let (index, generation) = decode_handle(handle).ok()?;
        let slots = lock(&self.inner.slots);
        let slot = slots.get(index)?;
        (slot.generation == generation).then_some(slot.state)
    }
}

pub struct Reservation {
    inner: Arc<RegistryInner>,
    index: usize,
    generation: u32,
    handle: u64,
    session: Arc<Session>,
    published: bool,
}

impl Reservation {
    pub fn handle(&self) -> u64 {
        self.handle
    }

    /// Publish only after caller-side metadata/backend preparation succeeds.
    pub fn publish(mut self) -> Result<u64, RegistryError> {
        let mut slots = lock(&self.inner.slots);
        let slot = slots
            .get_mut(self.index)
            .ok_or(RegistryError::ReservationLost)?;
        if slot.generation != self.generation
            || slot.state != SlotState::Reserved
            || !slot
                .session
                .as_ref()
                .is_some_and(|current| Arc::ptr_eq(current, &self.session))
        {
            return Err(RegistryError::ReservationLost);
        }
        slot.state = SlotState::Active;
        self.published = true;
        Ok(self.handle)
    }
}

impl Drop for Reservation {
    fn drop(&mut self) {
        if self.published {
            return;
        }
        let mut slots = lock(&self.inner.slots);
        if let Some(slot) = slots.get_mut(self.index) {
            if slot.generation == self.generation && slot.state == SlotState::Reserved {
                slot.session = None;
                slot.state = if slot.generation == u32::MAX { SlotState::Retired } else { SlotState::Free };
            }
        }
    }
}

pub struct Lease {
    session: Arc<Session>,
}

impl Lease {
    /// Serialize mutable backend operations for this session by default.
    pub fn lock_operation(&self) -> MutexGuard<'_, ()> {
        lock(&self.session.operation)
    }
}

impl Drop for Lease {
    fn drop(&mut self) {
        let mut count = lock(&self.session.lease_count);
        debug_assert!(*count > 0, "session lease count underflow");
        if *count == 0 {
            return;
        }
        *count -= 1;
        if *count == 0 {
            self.session.drained.notify_all();
        }
    }
}

fn encode_handle(index: usize, generation: u32) -> u64 {
    ((generation as u64) << 32) | (index as u64 + 1)
}

fn decode_handle(handle: u64) -> Result<(usize, u32), RegistryError> {
    let low = handle as u32;
    let generation = (handle >> 32) as u32;
    if low == 0 || generation == 0 {
        return Err(RegistryError::InvalidHandle);
    }
    Ok(((low - 1) as usize, generation))
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::{mpsc, Barrier};
    use std::thread;
    use std::time::Duration;

    #[test]
    fn reservation_drop_rolls_back_and_capacity_is_bounded() {
        let registry = SessionRegistry::new(1);
        let stale;
        {
            let reservation = registry.reserve().unwrap();
            stale = reservation.handle();
            assert_eq!(registry.acquire(stale).err(), Some(RegistryError::InvalidHandle));
        }
        assert_eq!(registry.state_for_test(stale), Some(SlotState::Free));
        let next = registry.reserve().unwrap();
        assert_ne!(stale, next.handle());
        assert_eq!(registry.reserve().err(), Some(RegistryError::CapacityExhausted));
    }

    #[test]
    fn concurrent_reservations_never_exceed_capacity() {
        let registry = SessionRegistry::new(8);
        let barrier = Arc::new(Barrier::new(17));
        let mut workers = Vec::new();
        for _ in 0..16 {
            let registry = registry.clone();
            let barrier = Arc::clone(&barrier);
            workers.push(thread::spawn(move || {
                barrier.wait();
                registry.reserve()
            }));
        }
        barrier.wait();
        let reservations: Vec<_> = workers
            .into_iter()
            .map(|worker| worker.join().unwrap())
            .collect();
        assert_eq!(reservations.iter().filter(|result| result.is_ok()).count(), 8);
        assert_eq!(reservations.iter().filter(|result| result.is_err()).count(), 8);
        drop(reservations);
        assert!(registry.reserve().is_ok());
    }

    #[test]
    fn generation_prevents_stale_handle_reuse() {
        let registry = SessionRegistry::new(1);
        let old = registry.reserve().unwrap().publish().unwrap();
        registry.close_and_drain(old).unwrap();
        let new = registry.reserve().unwrap().publish().unwrap();
        assert_ne!(old, new);
        assert_eq!(registry.acquire(old).err(), Some(RegistryError::InvalidHandle));
        assert!(registry.acquire(new).is_ok());
    }

    #[test]
    fn generation_never_wraps_and_retires_exhausted_slot() {
        let registry = SessionRegistry::new(1);
        {
            let mut slots = lock(&registry.inner.slots);
            slots[0].generation = u32::MAX - 1;
        }
        let last = registry.reserve().unwrap().publish().unwrap();
        registry.close_and_drain(last).unwrap();
        assert_eq!(registry.state_for_test(last), Some(SlotState::Retired));
        assert_eq!(registry.reserve().err(), Some(RegistryError::CapacityExhausted));
    }

    #[test]
    fn close_rejects_new_leases_and_waits_for_existing_lease() {
        let registry = SessionRegistry::new(1);
        let handle = registry.reserve().unwrap().publish().unwrap();
        let lease = registry.acquire(handle).unwrap();
        let closing_registry = registry.clone();
        let (tx, rx) = mpsc::channel();
        let closer = thread::spawn(move || {
            let result = closing_registry.close_and_drain(handle);
            tx.send(result).unwrap();
        });

        // Wait until close has changed the slot to CLOSING.
        for _ in 0..100 {
            if registry.state_for_test(handle) == Some(SlotState::Closing) {
                break;
            }
            thread::sleep(Duration::from_millis(2));
        }
        assert_eq!(registry.acquire(handle).err(), Some(RegistryError::Closing));
        assert!(rx.try_recv().is_err(), "close must wait for the lease");
        drop(lease);
        assert_eq!(rx.recv_timeout(Duration::from_secs(1)).unwrap(), Ok(()));
        closer.join().unwrap();
        assert_eq!(registry.acquire(handle).err(), Some(RegistryError::InvalidHandle));
    }

    #[test]
    fn independent_sessions_do_not_share_operation_lock() {
        let registry = SessionRegistry::new(2);
        let first = registry.reserve().unwrap().publish().unwrap();
        let second = registry.reserve().unwrap().publish().unwrap();
        let first_lease = registry.acquire(first).unwrap();
        let first_guard = first_lease.lock_operation();
        let second_lease = registry.acquire(second).unwrap();
        let barrier = Arc::new(Barrier::new(2));
        let worker_barrier = Arc::clone(&barrier);
        let worker = thread::spawn(move || {
            let _guard = second_lease.lock_operation();
            worker_barrier.wait();
        });
        barrier.wait();
        drop(first_guard);
        worker.join().unwrap();
    }

    #[test]
    fn same_session_operations_are_serialized() {
        let registry = SessionRegistry::new(1);
        let handle = registry.reserve().unwrap().publish().unwrap();
        let first = registry.acquire(handle).unwrap();
        let second = registry.acquire(handle).unwrap();
        let guard = first.lock_operation();
        let (tx, rx) = mpsc::channel();
        let worker = thread::spawn(move || {
            let _guard = second.lock_operation();
            tx.send(()).unwrap();
        });
        assert!(rx.recv_timeout(Duration::from_millis(20)).is_err());
        drop(guard);
        rx.recv_timeout(Duration::from_secs(1)).unwrap();
        worker.join().unwrap();
    }
}
