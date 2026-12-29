import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:aqli_edge/aqli_edge_sqlite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test('upgrades schema v1 to v2 without rewriting the released migration', () async {
    final path = 'aqli-edge-migration-${DateTime.now().microsecondsSinceEpoch}.db';
    final factory = databaseFactoryFfi;
    Database? legacy;
    Database? upgraded;
    try {
      legacy = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            const asset = 'packages/aqli_edge/docs/storage/0001_orchestration.sql';
            final script = await rootBundle.loadString(asset);
            for (final fragment in script.split(';')) {
              final statement = fragment.trim();
              if (statement.isNotEmpty) await db.execute(statement);
            }
            await db.insert('schema_migrations', {
              'version': 1,
              'name': '0001_orchestration',
              'checksum_sha256': sha256.convert(utf8.encode(script)).toString(),
              'applied_at_us': 1,
            });
          },
        ),
      );
      await legacy.close();
      legacy = null;

      upgraded = await AqliEdgeSqliteDatabase.open(
        factory: factory,
        path: path,
      );
      final migrations = await upgraded.query(
        'schema_migrations',
        columns: ['version', 'name'],
        orderBy: 'version ASC',
      );
      expect(migrations.map((row) => row['version']), [1, 2]);
      final columns = await upgraded.rawQuery('PRAGMA table_info(outbox_events)');
      final names = columns.map((row) => row['name']).toSet();
      expect(names, containsAll([
        'delivery_lease_id',
        'delivery_owner_id',
        'delivery_fencing_token',
        'delivery_expires_at_us',
        'dead_lettered_at_us',
      ]));
    } finally {
      await legacy?.close();
      await upgraded?.close();
      await factory.deleteDatabase(path);
    }
  });
}
