/// SQLite-backed durable orchestration storage.

/// Supply a database opened by [AqliEdgeSqliteDatabase.open]. Domain and
/// application layers remain independent of SQLite-specific types.
export 'src/orchestration/storage/sqlite/sqlite_database.dart';
export 'src/orchestration/storage/sqlite/sqlite_transactional_task_store.dart';
export 'src/orchestration/storage/sqlite/sqlite_worker_store.dart';
export 'src/orchestration/storage/sqlite/sqlite_outbox_store.dart';
