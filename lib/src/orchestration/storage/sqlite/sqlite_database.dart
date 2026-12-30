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

  static const schemaVersion = 2;
  static const _migration1 =
      'packages/aqli_edge/docs/storage/0001_orchestration.sql';
  static const _migration2 =
      'packages/aqli_edge/docs/storage/0002_outbox_delivery.sql';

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
          await db.execute('PRAGMA journal_mode = WAL');
          await db.execute('PRAGMA synchronous = FULL');
        },
        onCreate: (db, version) async {
          await _applyMigration(db, version: 1, name: '0001_orchestration',
              asset: _migration1);
          await _applyMigration(db, version: 2, name: '0002_outbox_delivery',
              asset: _migration2);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 1) {
            await _applyMigration(db, version: 1,
                name: '0001_orchestration', asset: _migration1);
          }
          if (oldVersion < 2 && newVersion >= 2) {
            await _applyMigration(db, version: 2,
                name: '0002_outbox_delivery', asset: _migration2);
          }
          if (newVersion != schemaVersion) {
            throw StateError('No complete migration path to schema $newVersion');
          }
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

  static Future<void> _applyMigration(
    DatabaseExecutor executor, {
    required int version,
    required String name,
    required String asset,
  }) async {
    final script = await rootBundle.loadString(asset);
    final digest = sha256.convert(utf8.encode(script)).toString();
    for (final fragment in script.split(';')) {
      final statement = fragment.trim();
      if (statement.isEmpty) continue;
      await executor.execute(statement);
    }
    await executor.insert('schema_migrations', {
      'version': version,
      'name': name,
      'checksum_sha256': digest,
      'applied_at_us': DateTime.now().toUtc().microsecondsSinceEpoch,
    });
  }

  static Future<void> _verifySchema(Database database) async {
    const migrations = [
      (version: 1, name: '0001_orchestration', asset: _migration1),
      (version: 2, name: '0002_outbox_delivery', asset: _migration2),
    ];
    for (final migration in migrations) {
      final rows = await database.query(
        'schema_migrations',
        columns: ['version', 'name', 'checksum_sha256'],
        where: 'version = ?',
        whereArgs: [migration.version],
        limit: 1,
      );
      if (rows.length != 1 || rows.single['name'] != migration.name) {
        throw StateError('SQLite migration history is incomplete: ${migration.name}');
      }
      final script = await rootBundle.loadString(migration.asset);
      final expected = sha256.convert(utf8.encode(script)).toString();
      if (rows.single['checksum_sha256'] != expected) {
        throw StateError(
          'SQLite migration checksum mismatch for ${migration.name}; refusing to open database',
        );
      }
    }
  }
}
