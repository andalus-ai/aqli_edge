import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:aqli_edge/aqli_edge_orchestration.dart';
import 'package:aqli_edge/aqli_edge_sqlite.dart';

final now = DateTime.utc(2026, 12, 29, 10);

Future<void> seedEvent(Database db, String id) async {
  await db.insert('tasks', {
    'task_id': 'task-$id',
    'status': 'accepted',
    'version': 0,
    'request_schema_version': 1,
    'request_json': '{}',
    'accepted_at_us': now.microsecondsSinceEpoch,
    'updated_at_us': now.microsecondsSinceEpoch,
    'cancellation_requested': 0,
  });
  await db.insert('outbox_events', {
    'event_id': id,
    'task_id': 'task-$id',
    'event_type': 'accepted',
    'payload_json': '{"eventId":"$id"}',
    'created_at_us': now.microsecondsSinceEpoch,
    'available_at_us': now.microsecondsSinceEpoch,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late AqliEdgeSqliteOutboxStore store;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await AqliEdgeSqliteDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    store = AqliEdgeSqliteOutboxStore(db);
    await seedEvent(db, 'event-1');
  });

  tearDown(() async => db.close());

  group('AqliEdgeSqliteOutboxStore', () {
    test('claims are exclusive across concurrent dispatchers', () async {
      final claims = await Future.wait([
        store.claimAvailable(
          ownerId: 'dispatcher-a',
          now: now,
          leaseExpiresAt: now.add(const Duration(seconds: 30)),
        ),
        store.claimAvailable(
          ownerId: 'dispatcher-b',
          now: now,
          leaseExpiresAt: now.add(const Duration(seconds: 30)),
        ),
      ]);

      expect(claims.fold<int>(0, (sum, batch) => sum + batch.length), 1);
      expect((await db.query('outbox_events')).single['attempts'], 1);
    });

    test('expired delivery lease is reclaimed with a higher fence', () async {
      final first = (await store.claimAvailable(
        ownerId: 'dispatcher-a',
        now: now,
        leaseExpiresAt: now.add(const Duration(seconds: 10)),
      )).single;
      final second = (await store.claimAvailable(
        ownerId: 'dispatcher-b',
        now: now.add(const Duration(seconds: 10)),
        leaseExpiresAt: now.add(const Duration(seconds: 40)),
      )).single;

      expect(second.fencingToken, first.fencingToken + 1);
      expect(second.attempt, first.attempt + 1);
      expect(await store.acknowledge(
        lease: first,
        deliveredAt: now.add(const Duration(seconds: 11)),
        now: now.add(const Duration(seconds: 11)),
      ), AqliEdgeOutboxMutation.leaseLost);
      expect(await store.acknowledge(
        lease: second,
        deliveredAt: now.add(const Duration(seconds: 12)),
        now: now.add(const Duration(seconds: 12)),
      ), AqliEdgeOutboxMutation.applied);
    });

    test('acknowledgement is idempotent and removes pending delivery', () async {
      final lease = (await store.claimAvailable(
        ownerId: 'dispatcher-a',
        now: now,
        leaseExpiresAt: now.add(const Duration(seconds: 30)),
      )).single;

      expect(await store.acknowledge(
        lease: lease,
        deliveredAt: now.add(const Duration(seconds: 1)),
        now: now.add(const Duration(seconds: 1)),
      ), AqliEdgeOutboxMutation.applied);
      expect(await store.acknowledge(
        lease: lease,
        deliveredAt: now.add(const Duration(seconds: 2)),
        now: now.add(const Duration(seconds: 2)),
      ), AqliEdgeOutboxMutation.alreadyDelivered);
      expect(await store.claimAvailable(
        ownerId: 'dispatcher-b',
        now: now.add(const Duration(minutes: 1)),
        leaseExpiresAt: now.add(const Duration(minutes: 2)),
      ), isEmpty);
    });

    test('retry releases claim and makes event available at bounded schedule', () async {
      final lease = (await store.claimAvailable(
        ownerId: 'dispatcher-a',
        now: now,
        leaseExpiresAt: now.add(const Duration(seconds: 30)),
      )).single;
      final retryAt = now.add(const Duration(seconds: 5));

      expect(await store.reschedule(
        lease: lease,
        failedAt: now,
        now: now,
        availableAt: retryAt,
        errorCode: 'publisher_failure',
        maxAttempts: 3,
      ), AqliEdgeOutboxMutation.rescheduled);
      expect(await store.claimAvailable(
        ownerId: 'dispatcher-b',
        now: now.add(const Duration(seconds: 4)),
        leaseExpiresAt: now.add(const Duration(seconds: 40)),
      ), isEmpty);
      final retry = (await store.claimAvailable(
        ownerId: 'dispatcher-b',
        now: retryAt,
        leaseExpiresAt: retryAt.add(const Duration(seconds: 30)),
      )).single;
      expect(retry.attempt, 2);
    });

    test('repeated process crashes exhaust claim budget after lease expiry', () async {
      await store.claimAvailable(
        ownerId: 'dispatcher-a',
        now: now,
        leaseExpiresAt: now.add(const Duration(seconds: 5)),
        maxAttempts: 1,
      );

      expect(await store.claimAvailable(
        ownerId: 'dispatcher-b',
        now: now.add(const Duration(seconds: 5)),
        leaseExpiresAt: now.add(const Duration(seconds: 35)),
        maxAttempts: 1,
      ), isEmpty);
      final row = (await db.query('outbox_events')).single;
      expect(row['dead_lettered_at_us'],
          now.add(const Duration(seconds: 5)).microsecondsSinceEpoch);
      expect(row['last_error_code'], 'attempt_limit_exhausted');
    });

    test('poison event is dead-lettered after configured attempts', () async {
      final first = (await store.claimAvailable(
        ownerId: 'dispatcher-a',
        now: now,
        leaseExpiresAt: now.add(const Duration(seconds: 30)),
      )).single;
      expect(await store.reschedule(
        lease: first,
        failedAt: now,
        now: now,
        availableAt: now.add(const Duration(seconds: 1)),
        errorCode: 'publisher_failure',
        maxAttempts: 1,
      ), AqliEdgeOutboxMutation.deadLettered);

      final row = (await db.query('outbox_events')).single;
      expect(row['dead_lettered_at_us'], now.microsecondsSinceEpoch);
      expect(await store.claimAvailable(
        ownerId: 'dispatcher-b',
        now: now.add(const Duration(days: 1)),
        leaseExpiresAt: now.add(const Duration(days: 1, seconds: 30)),
      ), isEmpty);
    });
  });

  test('publisher completing after lease expiry cannot acknowledge stale claim', () async {
    final dispatcher = AqliEdgeOutboxDispatcher(
      store: store,
      publish: (event) async {},
    );
    final result = await dispatcher.dispatchBatch(
      ownerId: 'dispatcher-a',
      now: now,
      leaseExpiresAt: now.add(const Duration(seconds: 1)),
      clock: () => now.add(const Duration(seconds: 2)),
    );

    expect(result.leaseLost, 1);
    expect((await db.query('outbox_events')).single['delivered_at_us'], isNull);
    final reclaimed = (await store.claimAvailable(
      ownerId: 'dispatcher-b',
      now: now.add(const Duration(seconds: 2)),
      leaseExpiresAt: now.add(const Duration(seconds: 32)),
    )).single;
    expect(reclaimed.fencingToken, 2);
  });

  test('dispatcher publishes outside transaction and records failures safely', () async {
    var publisherCalls = 0;
    final dispatcher = AqliEdgeOutboxDispatcher(
      store: store,
      publish: (event) async {
        // A separate query succeeds while the publisher is running, proving
        // the store did not retain an open transaction around this callback.
        expect(await db.query('outbox_events'), hasLength(1));
        publisherCalls++;
        if (publisherCalls == 1) throw StateError('secret payload must not persist');
      },
      maxAttempts: 2,
    );

    final failed = await dispatcher.dispatchBatch(
      ownerId: 'dispatcher-a',
      now: now,
      leaseExpiresAt: now.add(const Duration(seconds: 30)),
      clock: () => now,
    );
    expect(failed.rescheduled, 1);
    expect((await db.query('outbox_events')).single['last_error_code'],
        'publisher_failure');

    final succeeded = await dispatcher.dispatchBatch(
      ownerId: 'dispatcher-b',
      now: now.add(const Duration(seconds: 1)),
      leaseExpiresAt: now.add(const Duration(seconds: 31)),
      clock: () => now.add(const Duration(seconds: 1)),
    );
    expect(succeeded.delivered, 1);
    expect((await db.query('outbox_events')).single['delivered_at_us'],
        now.add(const Duration(seconds: 1)).microsecondsSinceEpoch);
  });
}
