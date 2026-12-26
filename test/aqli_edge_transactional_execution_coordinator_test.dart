import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_execution_coordinator.dart';
import 'package:aqli_edge/aqli_edge_orchestration.dart';

const fingerprint = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

AqliEdgeTaskRequest taskRequest({
  AqliEdgeConsistencyMode consistency = AqliEdgeConsistencyMode.none,
}) => AqliEdgeTaskRequest(
  taskId: AqliEdgeTaskId('task-1'),
  operationId: AqliEdgeOperationId('speech-to-text'),
  input: AqliEdgePayloadRef(
    id: 'payload-1',
    mediaType: 'audio/pcm',
    byteLength: 128,
  ),
  inputContract: AqliEdgeContractId('audio.pcm.v1'),
  transaction: AqliEdgeTransactionPolicy(
    consistency: consistency,
    idempotencyKey: 'request-1',
    idempotencyScope: 'tenant-1',
    requireDurableAcceptance: true,
  ),
);

AqliEdgeExecutionPlan executionPlan({String taskId = 'task-1'}) =>
    AqliEdgeExecutionPlan(
      taskId: AqliEdgeTaskId(taskId),
      createdAt: DateTime.utc(2026, 12, 26),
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

AqliEdgeResourceReservationRequest reservation({int memory = 512}) =>
    AqliEdgeResourceReservationRequest(
      capacitySnapshotId: 'capacity-v1',
      memoryBytes: memory,
      cpuSlots: 1,
      backendSessions: const {'litert': 1},
    );

final class FakeTransactionalStore implements AqliEdgeTransactionalTaskStore {
  AqliEdgeAcceptanceResult? acceptance;
  AqliEdgeQueueResult? queueResult;
  AqliEdgeAcceptCommand? acceptedCommand;
  AqliEdgeQueueCommand? queuedCommand;
  int acceptCalls = 0;
  int queueCalls = 0;

  @override
  Future<AqliEdgeAcceptanceResult> acceptAtomically(AqliEdgeAcceptCommand command) async {
    acceptCalls++;
    acceptedCommand = command;
    return acceptance ?? AqliEdgeAcceptanceResult(
      disposition: AqliEdgeAcceptanceDisposition.created,
      handle: AqliEdgeTaskHandle(
        taskId: command.request.taskId,
        acceptedAt: command.acceptedAt,
        status: AqliEdgeTaskStatus.accepted,
      ),
      version: 0,
    );
  }

  @override
  Future<AqliEdgeQueueResult> queueAtomically(AqliEdgeQueueCommand command) async {
    queueCalls++;
    queuedCommand = command;
    return queueResult ?? const AqliEdgeQueueResult(
      disposition: AqliEdgeQueueDisposition.queued,
      version: 3,
      reservationId: 'reservation-1',
    );
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 26);

  group('AqliEdgeTransactionalExecutionCoordinator', () {
    test('durably accepts through the atomic store port', () async {
      final store = FakeTransactionalStore();
      final coordinator = AqliEdgeTransactionalExecutionCoordinator(store: store);

      final result = await coordinator.accept(
        request: taskRequest(),
        requestFingerprint: fingerprint,
        acceptedAt: now,
        acceptedEventId: 'event-accepted-1',
      );

      expect(result.disposition, AqliEdgeAcceptanceDisposition.created);
      expect(result.handle.status, AqliEdgeTaskStatus.accepted);
      expect(store.acceptCalls, 1);
      expect(store.acceptedCommand!.requestFingerprint, fingerprint);
      expect(store.acceptedCommand!.request.transaction.idempotencyScope, 'tenant-1');
    });

    test('rejects malformed fingerprints before touching storage', () async {
      final store = FakeTransactionalStore();
      final coordinator = AqliEdgeTransactionalExecutionCoordinator(store: store);

      await expectLater(
        coordinator.accept(
          request: taskRequest(),
          requestFingerprint: 'not-a-sha256',
          acceptedAt: now,
          acceptedEventId: 'event-accepted-1',
        ),
        throwsArgumentError,
      );
      expect(store.acceptCalls, 0);
    });

    test('fails closed for atomic side-effect consistency mode', () async {
      final store = FakeTransactionalStore();
      final coordinator = AqliEdgeTransactionalExecutionCoordinator(store: store);

      await expectLater(
        coordinator.accept(
          request: taskRequest(consistency: AqliEdgeConsistencyMode.atomic),
          requestFingerprint: fingerprint,
          acceptedAt: now,
          acceptedEventId: 'event-accepted-1',
        ),
        throwsA(isA<AqliEdgeOrchestrationException>().having(
          (error) => error.code,
          'code',
          AqliEdgeOrchestrationErrorCode.consistencyNotSupported,
        )),
      );
      expect(store.acceptCalls, 0);
    });

    test('queues only after atomically handing plan and reservation to storage', () async {
      final store = FakeTransactionalStore();
      final coordinator = AqliEdgeTransactionalExecutionCoordinator(store: store);

      final result = await coordinator.queue(
        taskId: AqliEdgeTaskId('task-1'),
        expectedTaskVersion: 0,
        plan: executionPlan(),
        reservation: reservation(),
        queuedAt: now,
        queuedEventId: 'event-queued-1',
      );

      expect(result.disposition, AqliEdgeQueueDisposition.queued);
      expect(result.reservationId, 'reservation-1');
      expect(store.queueCalls, 1);
      expect(store.queuedCommand!.plan.taskId.value, 'task-1');
      expect(store.queuedCommand!.reservation.capacitySnapshotId, 'capacity-v1');
    });

    test('rejects a plan for a different task before storage mutation', () async {
      final store = FakeTransactionalStore();
      final coordinator = AqliEdgeTransactionalExecutionCoordinator(store: store);

      await expectLater(
        coordinator.queue(
          taskId: AqliEdgeTaskId('task-1'),
          expectedTaskVersion: 0,
          plan: executionPlan(taskId: 'task-2'),
          reservation: reservation(),
          queuedAt: now,
          queuedEventId: 'event-queued-1',
        ),
        throwsArgumentError,
      );
      expect(store.queueCalls, 0);
    });

    test('rejects under-reserved memory before storage mutation', () async {
      final store = FakeTransactionalStore();
      final coordinator = AqliEdgeTransactionalExecutionCoordinator(store: store);

      await expectLater(
        coordinator.queue(
          taskId: AqliEdgeTaskId('task-1'),
          expectedTaskVersion: 0,
          plan: executionPlan(),
          reservation: reservation(memory: 128),
          queuedAt: now,
          queuedEventId: 'event-queued-1',
        ),
        throwsArgumentError,
      );
      expect(store.queueCalls, 0);
    });

    test('requires durable reservation identity for successful queue result', () async {
      final store = FakeTransactionalStore()
        ..queueResult = const AqliEdgeQueueResult(
          disposition: AqliEdgeQueueDisposition.queued,
          version: 3,
        );
      final coordinator = AqliEdgeTransactionalExecutionCoordinator(store: store);

      await expectLater(
        coordinator.queue(
          taskId: AqliEdgeTaskId('task-1'),
          expectedTaskVersion: 0,
          plan: executionPlan(),
          reservation: reservation(),
          queuedAt: now,
          queuedEventId: 'event-queued-1',
        ),
        throwsStateError,
      );
    });
  });
}
