import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:aqli_edge/aqli_edge_orchestration.dart';
import 'package:aqli_edge/aqli_edge_sqlite.dart';

const fingerprint = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
final acceptedAt = DateTime.utc(2026, 12, 26, 1);
final queuedAt = DateTime.utc(2026, 12, 26, 1, 1);

AqliEdgeTaskRequest request() => AqliEdgeTaskRequest(
  taskId: AqliEdgeTaskId('task-1'),
  operationId: AqliEdgeOperationId('speech-to-text'),
  input: AqliEdgePayloadRef(
    id: 'payload-1',
    mediaType: 'audio/pcm',
    byteLength: 128,
  ),
  inputContract: AqliEdgeContractId('audio.pcm.v1'),
  transaction: const AqliEdgeTransactionPolicy(
    idempotencyKey: 'request-1',
    idempotencyScope: 'tenant-1',
    requireDurableAcceptance: true,
  ),
);

AqliEdgeExecutionPlan plan() => AqliEdgeExecutionPlan(
  taskId: AqliEdgeTaskId('task-1'),
  createdAt: acceptedAt,
  stages: [
    AqliEdgePlanStage(
      stageId: AqliEdgeStageId('stt'),
      operationId: AqliEdgeOperationId('speech-to-text'),
      backendId: 'litert',
      modelId: AqliEdgeModelId('whisper-small'),
      verified: true,
      offline: true,
    ),
  ],
  resources: const AqliEdgeResourceEstimate(
    peakMemoryBytes: 512,
    inputBytes: 128,
    estimatedDuration: Duration(seconds: 2),
  ),
  capabilitySnapshotId: 'capability-v1',
);

AqliEdgeAcceptCommand acceptCommand({String eventId = 'accepted-1'}) =>
    AqliEdgeAcceptCommand(
      request: request(),
      requestFingerprint: fingerprint,
      acceptedAt: acceptedAt,
      acceptedEventId: eventId,
    );

AqliEdgeQueueCommand queueCommand({int memory = 512}) =>
    AqliEdgeQueueCommand(
      taskId: AqliEdgeTaskId('task-1'),
      expectedTaskVersion: 0,
      plan: plan(),
      reservation: AqliEdgeResourceReservationRequest(
        capacitySnapshotId: 'capacity-1',
        memoryBytes: memory,
        cpuSlots: 1,
        backendSessions: const {'litert': 1},
      ),
      queuedAt: queuedAt,
      queuedEventId: 'queued-1',
    );

Future<void> seedCapacity(Database db, {int memory = 1024}) async {
  await db.insert('capacity_snapshots', {
    'snapshot_id': 'capacity-1',
    'captured_at_us': acceptedAt.microsecondsSinceEpoch,
    'expires_at_us': DateTime.utc(2026, 12, 27).microsecondsSinceEpoch,
    'memory_capacity_bytes': memory,
    'cpu_capacity_slots': 2,
    'accelerator_capacity': 0,
  });
  await db.insert('capacity_backend_limits', {
    'snapshot_id': 'capacity-1',
    'backend_id': 'litert',
    'session_capacity': 2,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late AqliEdgeSqliteTransactionalTaskStore store;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await AqliEdgeSqliteDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    store = AqliEdgeSqliteTransactionalTaskStore(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('AqliEdgeSqliteTransactionalTaskStore', () {
    test('commits task, idempotency, task event and outbox together', () async {
      final result = await store.acceptAtomically(acceptCommand());

      expect(result.disposition, AqliEdgeAcceptanceDisposition.created);
      expect(result.handle.status, AqliEdgeTaskStatus.accepted);
      expect(await db.rawQuery('SELECT * FROM tasks'), hasLength(1));
      expect(await db.rawQuery('SELECT * FROM idempotency_records'), hasLength(1));
      expect(await db.rawQuery('SELECT * FROM task_events'), hasLength(1));
      expect(await db.rawQuery('SELECT * FROM outbox_events'), hasLength(1));
    });

    test('replays same scoped key and fingerprint without duplicate writes', () async {
      await store.acceptAtomically(acceptCommand());
      final replay = await store.acceptAtomically(acceptCommand(eventId: 'ignored-event'));

      expect(replay.disposition, AqliEdgeAcceptanceDisposition.replayed);
      expect(await db.rawQuery('SELECT * FROM tasks'), hasLength(1));
      expect(await db.rawQuery('SELECT * FROM outbox_events'), hasLength(1));
    });

    test('rejects a reused idempotency key with a different fingerprint', () async {
      await store.acceptAtomically(acceptCommand());
      final conflict = await store.acceptAtomically(AqliEdgeAcceptCommand(
        request: request(),
        requestFingerprint: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        acceptedAt: acceptedAt,
        acceptedEventId: 'accepted-2',
      ));

      expect(conflict.disposition, AqliEdgeAcceptanceDisposition.conflict);
      expect(await db.rawQuery('SELECT * FROM tasks'), hasLength(1));
    });

    test('queues plan, capacity reservations, lifecycle events and outbox atomically', () async {
      await store.acceptAtomically(acceptCommand());
      await seedCapacity(db);

      final result = await store.queueAtomically(queueCommand());

      expect(result.disposition, AqliEdgeQueueDisposition.queued);
      expect(result.reservationId, isNotNull);
      final task = (await db.query('tasks')).single;
      expect(task['status'], AqliEdgeTaskStatus.queued.name);
      expect(task['version'], 3);
      expect(await db.query('execution_plans'), hasLength(1));
      expect(await db.query('resource_reservations'), hasLength(1));
      expect(await db.query('reservation_backend_claims'), hasLength(1));
      expect(await db.query('task_events'), hasLength(4));
      expect(await db.query('outbox_events'), hasLength(2));
    });

    test('does not partially queue when capacity is insufficient', () async {
      await store.acceptAtomically(acceptCommand());
      await seedCapacity(db, memory: 256);

      final result = await store.queueAtomically(queueCommand());

      expect(result.disposition, AqliEdgeQueueDisposition.resourcesUnavailable);
      expect((await db.query('tasks')).single['status'], 'accepted');
      expect(await db.query('execution_plans'), isEmpty);
      expect(await db.query('resource_reservations'), isEmpty);
    });
  });
}
