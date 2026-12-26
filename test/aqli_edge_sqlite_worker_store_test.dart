import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:aqli_edge/aqli_edge_orchestration.dart';
import 'package:aqli_edge/aqli_edge_execution_worker.dart';
import 'package:aqli_edge/aqli_edge_sqlite.dart';

final acceptedAt = DateTime.utc(2026, 12, 26, 1);
final queuedAt = DateTime.utc(2026, 12, 26, 1, 1);

AqliEdgeTaskRequest request() => AqliEdgeTaskRequest(
  taskId: AqliEdgeTaskId('worker-task-1'),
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
  taskId: AqliEdgeTaskId('worker-task-1'),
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

Future<void> prepare(Database db) async {
  final transactional = AqliEdgeSqliteTransactionalTaskStore(db);
  await transactional.acceptAtomically(AqliEdgeAcceptCommand(
    request: request(),
    requestFingerprint: List.filled(64, 'a').join(),
    acceptedAt: acceptedAt,
    acceptedEventId: 'accepted-1',
  ));
  await db.insert('capacity_snapshots', {
    'snapshot_id': 'capacity-1',
    'captured_at_us': acceptedAt.microsecondsSinceEpoch,
    'expires_at_us': DateTime.utc(2026, 12, 27).microsecondsSinceEpoch,
    'memory_capacity_bytes': 1024,
    'cpu_capacity_slots': 2,
    'accelerator_capacity': 0,
  });
  await db.insert('capacity_backend_limits', {
    'snapshot_id': 'capacity-1',
    'backend_id': 'litert',
    'session_capacity': 2,
  });
  await transactional.queueAtomically(AqliEdgeQueueCommand(
    taskId: AqliEdgeTaskId('worker-task-1'),
    expectedTaskVersion: 0,
    plan: plan(),
    reservation: AqliEdgeResourceReservationRequest(
      capacitySnapshotId: 'capacity-1',
      memoryBytes: 512,
      cpuSlots: 1,
      backendSessions: const {'litert': 1},
    ),
    queuedAt: queuedAt,
    queuedEventId: 'queued-1',
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late AqliEdgeSqliteWorkerStore store;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await AqliEdgeSqliteDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    store = AqliEdgeSqliteWorkerStore(db);
    await prepare(db);
  });

  tearDown(() async => db.close());

  group('AqliEdgeSqliteWorkerStore', () {
    test('claims queued task and reconstructs immutable execution plan', () async {
      final lease = await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      );

      expect(lease, isNotNull);
      expect(lease!.fencingToken, 1);
      expect(lease.taskVersion, 4);
      expect(lease.plan.stages.single.backendId, 'litert');
      expect(lease.reservationId, isNotEmpty);
      expect((await db.query('tasks')).single['status'], 'running');
    });


    test('concurrent workers cannot claim the same live task', () async {
      final claims = await Future.wait([
        store.claimNext(
          ownerId: 'worker-a',
          now: DateTime.utc(2026, 12, 26, 1, 2),
          leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
        ),
        store.claimNext(
          ownerId: 'worker-b',
          now: DateTime.utc(2026, 12, 26, 1, 2),
          leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
        ),
      ]);

      expect(claims.whereType<AqliEdgeWorkerLease>(), hasLength(1));
      expect(await db.query('worker_leases'), hasLength(1));
    });

    test('reclaims expired lease with a higher fence and rejects stale worker', () async {
      final first = (await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      ))!;
      expect(await store.claimNext(
        ownerId: 'worker-b',
        now: DateTime.utc(2026, 12, 26, 1, 2, 30),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 4),
      ), isNull);

      final second = (await store.claimNext(
        ownerId: 'worker-b',
        now: DateTime.utc(2026, 12, 26, 1, 4),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 5),
      ))!;

      expect(second.fencingToken, 2);
      expect(second.taskVersion, 5);
      expect(await store.renewLease(
        lease: first,
        now: DateTime.utc(2026, 12, 26, 1, 4, 1),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 6),
      ), AqliEdgeLeaseMutation.leaseLost);
      expect(await store.completeAtomically(
        lease: first,
        completion: const AqliEdgeWorkerCompletion(outputRef: 'stale-output'),
        completedAt: DateTime.utc(2026, 12, 26, 1, 2, 59),
        now: DateTime.utc(2026, 12, 26, 1, 4, 1),
      ), AqliEdgeLeaseMutation.leaseLost);
    });


    test('renewal extends durable expiry for the current fenced owner', () async {
      final lease = (await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      ))!;
      expect(await store.renewLease(
        lease: lease,
        now: DateTime.utc(2026, 12, 26, 1, 2, 30),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 4),
      ), AqliEdgeLeaseMutation.applied);

      expect(await store.claimNext(
        ownerId: 'worker-b',
        now: DateTime.utc(2026, 12, 26, 1, 3, 30),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 5),
      ), isNull);
      expect(await store.isCancellationRequested(
        lease,
        now: DateTime.utc(2026, 12, 26, 1, 3, 30),
      ), isFalse);
    });

    test('checkpoint replay is idempotent and conflicting replay is rejected', () async {
      final lease = (await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      ))!;
      final checkpoint = AqliEdgeStageCheckpoint(
        stageId: AqliEdgeStageId('stt'),
        sequence: 1,
        recordedAt: DateTime.utc(2026, 12, 26, 1, 2, 1),
        progress: 0.4,
        checkpointRef: 'checkpoint-1',
      );
      expect(await store.recordCheckpoint(
        lease: lease,
        checkpoint: checkpoint,
        now: DateTime.utc(2026, 12, 26, 1, 2, 1),
      ), AqliEdgeLeaseMutation.applied);
      expect(await store.recordCheckpoint(
        lease: lease,
        now: DateTime.utc(2026, 12, 26, 1, 2, 2),
        checkpoint: AqliEdgeStageCheckpoint(
          stageId: AqliEdgeStageId('stt'),
          sequence: 1,
          recordedAt: DateTime.utc(2026, 12, 26, 1, 2, 2),
          progress: 0.4,
          checkpointRef: 'checkpoint-1',
        ),
      ), AqliEdgeLeaseMutation.applied);
      expect(await store.recordCheckpoint(
        lease: lease,
        now: DateTime.utc(2026, 12, 26, 1, 2, 3),
        checkpoint: AqliEdgeStageCheckpoint(
          stageId: AqliEdgeStageId('stt'),
          sequence: 1,
          recordedAt: DateTime.utc(2026, 12, 26, 1, 2, 3),
          progress: 0.5,
          checkpointRef: 'checkpoint-1',
        ),
      ), AqliEdgeLeaseMutation.checkpointConflict);
      expect(await db.query('stage_checkpoints'), hasLength(1));
    });

    test('terminal completion releases reservation and appends outbox atomically', () async {
      final lease = (await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      ))!;

      expect(await store.completeAtomically(
        lease: lease,
        completion: const AqliEdgeWorkerCompletion(outputRef: 'artifact-output-1'),
        completedAt: DateTime.utc(2026, 12, 26, 1, 2, 30),
        now: DateTime.utc(2026, 12, 26, 1, 2, 30),
      ), AqliEdgeLeaseMutation.applied);

      expect((await db.query('tasks')).single['status'], 'completed');
      expect((await db.query('resource_reservations')).single['state'], 'released');
      expect(await db.query('worker_leases'), isEmpty);
      final outbox = await db.query(
        'outbox_events',
        where: 'event_type = ?',
        whereArgs: ['completed'],
      );
      expect(outbox, hasLength(1));
      expect((await db.query('tasks')).single['output_ref'], 'artifact-output-1');
    });


    test('cancels queued work without waiting for a worker and releases capacity', () async {
      expect(await store.requestCancellation(
        taskId: AqliEdgeTaskId('worker-task-1'),
        requestedAt: DateTime.utc(2026, 12, 26, 1, 2),
      ), isTrue);

      expect((await db.query('tasks')).single['status'], 'cancelled');
      expect((await db.query('resource_reservations')).single['state'], 'released');
      expect(await db.query('worker_leases'), isEmpty);
      expect(await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2, 1),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      ), isNull);
      expect(await db.query(
        'outbox_events',
        where: 'event_type = ?',
        whereArgs: ['cancelled'],
      ), hasLength(1));
    });

    test('cancellation request wins a race with completion', () async {
      final lease = (await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      ))!;
      expect(await store.requestCancellation(
        taskId: lease.taskId,
        requestedAt: DateTime.utc(2026, 12, 26, 1, 2, 10),
      ), isTrue);

      expect(await store.completeAtomically(
        lease: lease,
        completion: const AqliEdgeWorkerCompletion(outputRef: 'must-not-commit'),
        completedAt: DateTime.utc(2026, 12, 26, 1, 2, 11),
        now: DateTime.utc(2026, 12, 26, 1, 2, 11),
      ), AqliEdgeLeaseMutation.taskCancelled);

      expect((await db.query('tasks')).single['status'], 'cancelled');
      expect((await db.query('resource_reservations')).single['state'], 'released');
      expect(await db.query('worker_leases'), isEmpty);
      expect(await db.query(
        'outbox_events',
        where: 'event_type = ?',
        whereArgs: ['cancelled'],
      ), hasLength(1));
    });

    test('expired worker cannot poll cancellation or checkpoint', () async {
      final lease = (await store.claimNext(
        ownerId: 'worker-a',
        now: DateTime.utc(2026, 12, 26, 1, 2),
        leaseExpiresAt: DateTime.utc(2026, 12, 26, 1, 3),
      ))!;
      expect(await store.isCancellationRequested(
        lease,
        now: DateTime.utc(2026, 12, 26, 1, 3),
      ), isTrue);
      expect(await store.recordCheckpoint(
        lease: lease,
        now: DateTime.utc(2026, 12, 26, 1, 3),
        checkpoint: AqliEdgeStageCheckpoint(
          stageId: AqliEdgeStageId('stt'),
          sequence: 1,
          recordedAt: DateTime.utc(2026, 12, 26, 1, 3),
          progress: 0.2,
        ),
      ), AqliEdgeLeaseMutation.leaseLost);
    });
  });
}
