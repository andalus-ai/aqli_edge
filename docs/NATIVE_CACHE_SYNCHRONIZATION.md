# Native Cache Synchronization

## Scope

The native runtime has multiple process-wide caches. They do not share one
lifetime or one lock:

- tokenizer text-file contents and token lookup/index metadata use the
  text-file cache lock;
- model inspection uses a separate snapshot lock;
- model sessions and LiteRT decode contexts remain outside both cache locks.

## Text-file and tokenizer cache

The text-file cache lock is statically initialized per platform: a POSIX mutex
on non-Windows targets and a Windows SRW lock on Windows. It protects cache
metadata, LRU counters, pin counts, and tokenizer lookup/index metadata.

Cached file reads increment a slot reference count before returning a content
pointer. Eviction cannot reuse a pinned slot. Invalidation marks a pinned slot
stale; the last reader release clears it. Owned fallback reads are separately
owned by the read object and released by its owner.

The cache lock must not be held while parsing large tokenizer files, invoking a
backend, or calling user callbacks.

## Model-inspection cache

The inspection cache is a single-entry process-wide snapshot. A separate
statically initialized platform mutex protects publication and snapshot copy.

Writers build a complete candidate outside the lock and publish it as one
assignment. Readers copy the full record under the lock, then compare model
and sidecar file metadata outside the lock. This avoids holding a global lock
across filesystem operations and prevents readers from observing partially
updated cache records.

A cache hit is an optimization only. A miss falls through to normal inspection.
The cache lock does not make model-file contents immutable while inspection is
running; callers that replace model files concurrently must coordinate that
replacement with the application.

## Remaining boundaries

- Neither cache lock protects the open-model slot table.
- Neither cache lock protects backend execution contexts.
- The cache locks do not establish Rust registry integration or public runtime
  thread safety.
- ThreadSanitizer and Android/iOS stress validation remain required before
  advertising concurrent runtime use.
