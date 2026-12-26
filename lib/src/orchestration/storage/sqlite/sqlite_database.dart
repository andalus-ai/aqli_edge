import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common/sqlite_api.dart';

/// Opens the shared sqflite API with explicit durability and migration policy.
///
/// The caller owns the returned connection and must keep one instance per
/// database path for the lifetime of the store. SQLite is the sole transaction
/// owner for the orchestration ledger.
final class AqliEdgeSqliteDatabase {
  AqliEdgeSqliteDatabase._();

  static const schemaVersion = 1;
  static const migrationAsset =
      'packages/aqli_edge/docs/storage/0001_orchestration.sql';

  static Future<Database> open({
    required DatabaseFactory factory,
    required String path,
  }) async {
    if (path.trim().isEmpty) {
      throw ArgumentError.value(path, 'path', 'Database path is required');
    }
    final database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          await db.execute('PRAGMA busy_timeout = 5000');
          // WAL improves reader/writer coexistence. SQLite may retain MEMORY
          // journal mode for in-memory databases; that is valid for tests.
          await db.execute('PRAGMA journal_mode = WAL');
          await db.execute('PRAGMA synchronous = FULL');
        },
        onCreate: (db, version) => _applyInitialSchema(db),
        onUpgrade: (db, oldVersion, newVersion) async {
          throw StateError(
            'No migration path from schema $oldVersion to $newVersion',
          );
        },
      ),
    );
    try {
      final foreignKeys = await database.rawQuery('PRAGMA foreign_keys');
      if (foreignKeys.isEmpty || foreignKeys.single.values.single != 1) {
        throw StateError('SQLite foreign-key enforcement is not enabled');
      }
      await _verifySchema(database);
      return database;
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  static Future<void> _applyInitialSchema(DatabaseExecutor executor) async {
    final script = await rootBundle.loadString(migrationAsset);
    final digest = sha256.convert(utf8.encode(script)).toString();
    for (final fragment in script.split(';')) {
      final statement = fragment.trim();
      if (statement.isEmpty) continue;
      await executor.execute(statement);
    }
    await executor.insert('schema_migrations', {
      'version': schemaVersion,
      'name': '0001_orchestration',
      'checksum_sha256': digest,
      'applied_at_us': DateTime.now().toUtc().microsecondsSinceEpoch,
    });
  }

  static Future<void> _verifySchema(Database database) async {
    final rows = await database.query(
      'schema_migrations',
      columns: ['version', 'name', 'checksum_sha256'],
      where: 'version = ?',
      whereArgs: [schemaVersion],
      limit: 1,
    );
    if (rows.length != 1 || rows.single['name'] != '0001_orchestration') {
      throw StateError('AQLI Edge SQLite migration history is incomplete');
    }
    final script = await rootBundle.loadString(migrationAsset);
    final expected = sha256.convert(utf8.encode(script)).toString();
    if (rows.single['checksum_sha256'] != expected) {
      throw StateError(
        'AQLI Edge SQLite migration checksum mismatch; refusing to open database',
      );
    }
  }
}
