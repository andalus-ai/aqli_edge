# Module Catalog

Update this index whenever ownership changes. Detailed design belongs in the
owning module's documentation, not duplicated here.

| Area | Location | Owns | Does not own |
|---|---|---|---|
| Public Flutter API | `lib/aqli_edge.dart` | Stable consumer facade | Internal persistence and platform policy |
| Audio | `lib/aqli_edge_audio.dart`, `lib/src/audio/` | Audio contracts and processing | Model lifecycle or generic task persistence |
| Capability | `lib/aqli_edge_capability.dart`, `lib/src/capability/` | Capability manifests, compatibility and readiness evidence | Task lifecycle or worker leases |
| Orchestration domain | `lib/src/orchestration/domain/` | Tasks, plans, events, IDs, errors, state machine | SQL, channels, native pointers |
| Orchestration application | `lib/src/orchestration/application/` | Coordinators, worker lifecycle, outbox dispatch and use cases | Database queries or native interpreters |
| Orchestration storage | `lib/src/orchestration/storage/sqlite/` | SQLite migrations, atomic acceptance/queue admission, fenced worker leases, checkpoints, terminal recovery and fenced outbox delivery | Duplicated domain policy or inference execution |
| Scheduling | `lib/src/scheduling/` | Capacity assessment and scheduling decisions | Durable acceptance or inference |
| Native FFI | `lib/aqli_edge_ffi.dart` and platform native sources | ABI, native ownership, interop | Application task state machine |
| Method channel | `lib/aqli_edge_method_channel.dart` | Flutter platform channel contract | Orchestration or persistence policy |
| Build/verification | `tool/`, `lib/src/*_cli.dart` | Reproducible builds, audits, verification | Runtime business logic |
| Assets/manifests | `assets/` | Versioned profiles and capability declarations | Mutable task state |

The public SQLite entry point is `lib/aqli_edge_sqlite.dart`. Domain and
application code must not import infrastructure. Keep adapters replaceable
and platform support evidence explicit. Avoid catch-all `common` modules.
