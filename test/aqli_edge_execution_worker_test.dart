import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_execution_worker.dart';
import 'package:aqli_edge/aqli_edge_orchestration.dart';

AqliEdgeExecutionPlan plan() => AqliEdgeExecutionPlan(
  taskId: AqliEdgeTaskId('task-1'),
  createdAt: DateTime.utc(2026, 12, 26),
  stages: [
    AqliEdgePlanStage(
      stageId: AqliEdgeStageId('stage-1'),
      operationId: AqliEdgeOperationId('stt'),
      backendId: 'litert',
      modelId: AqliEdgeModelId('model-1'),
      verified: true,
      offline: true,
    ),
  ],
  resources: const AqliEdgeResourceEstimate(
    peakMemoryBytes: 128,
    inputBytes: 32,
    estimatedDuration: Duration(seconds: 1),
  ),
  capabilitySnapshotId: 'cap-1',
);

AqliEdgeWorkerLease lease() => AqliEdgeWorkerLease(
  leaseId: 'lease-1',
  taskId: AqliEdgeTaskId('task-1'),
  ownerId: 'worker-1',
  fencingToken: 7,
  taskVersion: 4,
  expiresAt: DateTime.utc(2026, 12, 26, 1),
  plan: plan(),
  reservationId: 'reservation-1',
);

final class FakeStore implements AqliEdgeWorkerStore {
  AqliEdgeWorkerLease? nextLease;
  AqliEdgeLeaseMutation terminalResult = AqliEdgeLeaseMutation.applied;
  bool cancellationRequested = false;
  int completeCalls = 0;
  int failCalls = 0;
  int cancelCalls = 0;
  int checkpointCalls = 0;
  int renewCalls = 0;

  @override
  Future<AqliEdgeWorkerLease?> claimNext({required String ownerId, required DateTime now, required DateTime leaseExpiresAt}) async => nextLease;

  @override
  Future<AqliEdgeLeaseMutation> renewLease({required AqliEdgeWorkerLease lease, required DateTime now, required DateTime leaseExpiresAt}) async {
    renewCalls++;
    return AqliEdgeLeaseMutation.applied;
  }

  @override
  Future<bool> isCancellationRequested(AqliEdgeWorkerLease lease, {required DateTime now}) async => cancellationRequested;

  @override
  Future<bool> requestCancellation({required AqliEdgeTaskId taskId, required DateTime requestedAt}) async => true;

  @override
  Future<AqliEdgeLeaseMutation> recordCheckpoint({required AqliEdgeWorkerLease lease, required AqliEdgeStageCheckpoint checkpoint, required DateTime now}) async {
    checkpointCalls++;
    return AqliEdgeLeaseMutation.applied;
  }

  @override
  Future<AqliEdgeLeaseMutation> completeAtomically({required AqliEdgeWorkerLease lease, required AqliEdgeWorkerCompletion completion, required DateTime completedAt, required DateTime now}) async {
    completeCalls++;
    return terminalResult;
  }

  @override
  Future<AqliEdgeLeaseMutation> failAtomically({required AqliEdgeWorkerLease lease, required AqliEdgeWorkerFailure failure, required DateTime failedAt, required DateTime now}) async {
    failCalls++;
    return terminalResult;
  }

  @override
  Future<AqliEdgeLeaseMutation> cancelAtomically({required AqliEdgeWorkerLease lease, required DateTime cancelledAt, required DateTime now}) async {
    cancelCalls++;
    return terminalResult;
  }
}

final class FakeRuntime implements AqliEdgeExecutionRuntime {
  FakeRuntime({this.throwError});
  final Object? throwError;
  int calls = 0;

  @override
  Future<AqliEdgeWorkerCompletion> execute(AqliEdgeExecutionPlan plan, AqliEdgeWorkerContext context) async {
    calls++;
    if (throwError != null) throw throwError!;
    return const AqliEdgeWorkerCompletion(outputRef: 'output-1');
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 26, 0, 30);

  group('AqliEdgeExecutionWorker', () {
    test('returns idle when no queued task can be claimed', () async {
      final store = FakeStore();
      final runtime = FakeRuntime();
      final worker = AqliEdgeExecutionWorker(
        store: store,
        runtime: runtime,
        ownerId: 'worker-1',
        leaseDuration: const Duration(seconds: 30),
        clock: () => now,
      );
      expect(await worker.runOnce(), AqliEdgeWorkerDisposition.idle);
      expect(runtime.calls, 0);
    });

    test('executes and commits completion through fenced store operation', () async {
      final store = FakeStore()..nextLease = lease();
      final runtime = FakeRuntime();
      final worker = AqliEdgeExecutionWorker(
        store: store,
        runtime: runtime,
        ownerId: 'worker-1',
        leaseDuration: const Duration(seconds: 30),
        clock: () => now,
      );
      expect(await worker.runOnce(), AqliEdgeWorkerDisposition.completed);
      expect(runtime.calls, 1);
      expect(store.completeCalls, 1);
    });

    test('persists failure through terminal store operation', () async {
      final store = FakeStore()..nextLease = lease();
      final runtime = FakeRuntime(throwError: StateError('runtime failed'));
      final worker = AqliEdgeExecutionWorker(
        store: store,
        runtime: runtime,
        ownerId: 'worker-1',
        leaseDuration: const Duration(seconds: 30),
        clock: () => now,
      );
      expect(await worker.runOnce(), AqliEdgeWorkerDisposition.failed);
      expect(store.failCalls, 1);
    });

    test('observes durable cancellation before starting runtime', () async {
      final store = FakeStore()
        ..nextLease = lease()
        ..cancellationRequested = true;
      final runtime = FakeRuntime();
      final worker = AqliEdgeExecutionWorker(
        store: store,
        runtime: runtime,
        ownerId: 'worker-1',
        leaseDuration: const Duration(seconds: 30),
        clock: () => now,
      );
      expect(await worker.runOnce(), AqliEdgeWorkerDisposition.cancelled);
      expect(runtime.calls, 0);
      expect(store.cancelCalls, 1);
    });

    test('does not report completion if fencing token was rejected', () async {
      final store = FakeStore()
        ..nextLease = lease()
        ..terminalResult = AqliEdgeLeaseMutation.leaseLost;
      final runtime = FakeRuntime();
      final worker = AqliEdgeExecutionWorker(
        store: store,
        runtime: runtime,
        ownerId: 'worker-1',
        leaseDuration: const Duration(seconds: 30),
        clock: () => now,
      );
      expect(await worker.runOnce(), AqliEdgeWorkerDisposition.leaseLost);
    });

    test('validates lease plan identity and expiry timestamp', () {
      expect(() => AqliEdgeWorkerLease(
        leaseId: 'lease-1',
        taskId: AqliEdgeTaskId('task-1'),
        ownerId: 'worker-1',
        fencingToken: 0,
        taskVersion: 1,
        expiresAt: now,
        plan: plan(),
        reservationId: 'reservation-1',
      ), throwsArgumentError);
    });

    test('validates durable checkpoint progress', () {
      expect(() => AqliEdgeStageCheckpoint(
        stageId: AqliEdgeStageId('stage-1'),
        sequence: -1,
        recordedAt: now,
        progress: 0.5,
      ), throwsArgumentError);
    });
  });
}
