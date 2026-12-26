import '../domain/errors.dart';
import '../domain/execution.dart';
import '../domain/identifiers.dart';
import '../domain/task.dart';
import '../domain/task_state_machine.dart';

enum AqliEdgeAcceptanceDisposition { created, replayed, conflict }

final class AqliEdgeAcceptanceResult {
  const AqliEdgeAcceptanceResult({
    required this.disposition,
    required this.handle,
    required this.version,
  });
  final AqliEdgeAcceptanceDisposition disposition;
  final AqliEdgeTaskHandle handle;
  final int version;
}

/// The fingerprint is a SHA-256 digest of the canonical, complete request.
final class AqliEdgeAcceptCommand {
  AqliEdgeAcceptCommand({
    required this.request,
    required this.requestFingerprint,
    required this.acceptedAt,
    required this.acceptedEventId,
  }) {
    _requireSha256(requestFingerprint, 'requestFingerprint');
    _requireToken(acceptedEventId, 'acceptedEventId');
    if (!acceptedAt.isUtc) {
      throw ArgumentError.value(acceptedAt, 'acceptedAt', 'Must be UTC');
    }
    if (request.transaction.idempotencyKey == null ||
        request.transaction.idempotencyScope == null) {
      throw ArgumentError('Durable acceptance requires a scoped idempotency key');
    }
  }
  final AqliEdgeTaskRequest request;
  final String requestFingerprint;
  final DateTime acceptedAt;
  final String acceptedEventId;
}

final class AqliEdgeResourceReservationRequest {
  AqliEdgeResourceReservationRequest({
    required this.capacitySnapshotId,
    required this.memoryBytes,
    required this.cpuSlots,
    required Map<String, int> backendSessions,
    this.accelerator,
  }) : backendSessions = Map.unmodifiable(backendSessions) {
    _requireToken(capacitySnapshotId, 'capacitySnapshotId');
    _nonNegative(memoryBytes, 'memoryBytes');
    _nonNegative(cpuSlots, 'cpuSlots');
    if (this.backendSessions.isEmpty) {
      throw ArgumentError('At least one backend session must be reserved');
    }
    for (final entry in this.backendSessions.entries) {
      _requireToken(entry.key, 'backendSessions.backendId');
      if (entry.value <= 0) {
        throw ArgumentError.value(entry.value, 'backendSessions.${entry.key}');
      }
    }
    if (accelerator != null) _requireToken(accelerator!, 'accelerator');
  }
  final String capacitySnapshotId;
  final int memoryBytes;
  final int cpuSlots;
  final Map<String, int> backendSessions;
  final String? accelerator;
}

enum AqliEdgeQueueDisposition {
  queued,
  alreadyQueued,
  taskNotFound,
  taskStateConflict,
  capacitySnapshotStale,
  resourcesUnavailable,
}

final class AqliEdgeQueueResult {
  const AqliEdgeQueueResult({
    required this.disposition,
    required this.version,
    this.reservationId,
  });
  final AqliEdgeQueueDisposition disposition;
  final int version;
  final String? reservationId;
}

final class AqliEdgeQueueCommand {
  AqliEdgeQueueCommand({
    required this.taskId,
    required this.expectedTaskVersion,
    required this.plan,
    required this.reservation,
    required this.queuedAt,
    required this.queuedEventId,
  }) {
    _nonNegative(expectedTaskVersion, 'expectedTaskVersion');
    if (!queuedAt.isUtc) throw ArgumentError.value(queuedAt, 'queuedAt', 'Must be UTC');
    _requireToken(queuedEventId, 'queuedEventId');
    if (plan.taskId != taskId) {
      throw ArgumentError('Execution plan taskId does not match queue command');
    }
    if (reservation.memoryBytes < plan.resources.peakMemoryBytes) {
      throw ArgumentError('Reservation memory is below the execution plan peak');
    }
    final requiredBackends = plan.stages.map((stage) => stage.backendId).toSet();
    if (!reservation.backendSessions.keys.toSet().containsAll(requiredBackends)) {
      throw ArgumentError('Reservation is missing a backend used by the execution plan');
    }
    if (plan.resources.requiresAccelerator && reservation.accelerator == null) {
      throw ArgumentError('An accelerator reservation is required by the execution plan');
    }
  }
  final AqliEdgeTaskId taskId;
  final int expectedTaskVersion;
  final AqliEdgeExecutionPlan plan;
  final AqliEdgeResourceReservationRequest reservation;
  final DateTime queuedAt;
  final String queuedEventId;
}

/// Implementations MUST make each method a single local ACID transaction.
/// Acceptance commits task + unique scoped idempotency record + accepted
/// outbox event together. Queueing commits plan + capacity-checked resource
/// reservation + legal task transitions + queued outbox event together.
/// If those writes cannot share one transaction, the adapter must reject;
/// a sequence of compensating writes is not equivalent.
abstract interface class AqliEdgeTransactionalTaskStore {
  Future<AqliEdgeAcceptanceResult> acceptAtomically(AqliEdgeAcceptCommand command);
  Future<AqliEdgeQueueResult> queueAtomically(AqliEdgeQueueCommand command);
}

/// Durable acceptance and resource-backed queue admission only. It does not
/// load models, open native sessions or execute inference.
final class AqliEdgeTransactionalExecutionCoordinator {
  const AqliEdgeTransactionalExecutionCoordinator({
    required AqliEdgeTransactionalTaskStore store,
    AqliEdgeTaskStateMachine stateMachine = const AqliEdgeTaskStateMachine(),
  }) : _store = store, _stateMachine = stateMachine;

  final AqliEdgeTransactionalTaskStore _store;
  final AqliEdgeTaskStateMachine _stateMachine;

  Future<AqliEdgeAcceptanceResult> accept({
    required AqliEdgeTaskRequest request,
    required String requestFingerprint,
    required DateTime acceptedAt,
    required String acceptedEventId,
  }) async {
    if (request.transaction.consistency == AqliEdgeConsistencyMode.atomic) {
      throw const AqliEdgeOrchestrationException(
        code: AqliEdgeOrchestrationErrorCode.consistencyNotSupported,
        message: 'Atomic multi-stage side-effect execution is not implemented',
      );
    }
    final result = await _store.acceptAtomically(AqliEdgeAcceptCommand(
      request: request,
      requestFingerprint: requestFingerprint,
      acceptedAt: acceptedAt,
      acceptedEventId: acceptedEventId,
    ));
    if (result.version < 0 ||
        result.handle.taskId != request.taskId ||
        result.handle.status != AqliEdgeTaskStatus.accepted) {
      throw StateError('Storage adapter returned an invalid acceptance result');
    }
    return result;
  }

  Future<AqliEdgeQueueResult> queue({
    required AqliEdgeTaskId taskId,
    required int expectedTaskVersion,
    required AqliEdgeExecutionPlan plan,
    required AqliEdgeResourceReservationRequest reservation,
    required DateTime queuedAt,
    required String queuedEventId,
  }) async {
    _stateMachine.validateTransition(AqliEdgeTaskStatus.accepted, AqliEdgeTaskStatus.validated);
    _stateMachine.validateTransition(AqliEdgeTaskStatus.validated, AqliEdgeTaskStatus.planned);
    _stateMachine.validateTransition(AqliEdgeTaskStatus.planned, AqliEdgeTaskStatus.queued);

    final result = await _store.queueAtomically(AqliEdgeQueueCommand(
      taskId: taskId,
      expectedTaskVersion: expectedTaskVersion,
      plan: plan,
      reservation: reservation,
      queuedAt: queuedAt,
      queuedEventId: queuedEventId,
    ));
    if (result.version < expectedTaskVersion) {
      throw StateError('Storage adapter returned a regressed task version');
    }
    if (result.disposition == AqliEdgeQueueDisposition.queued &&
        (result.reservationId == null || result.reservationId!.trim().isEmpty)) {
      throw StateError('A queued task must have a durable reservation identifier');
    }
    return result;
  }
}

void _requireToken(String value, String field) {
  if (value.trim().isEmpty || value.length > 200 ||
      value.contains('/') || value.contains(String.fromCharCode(92)) ||
      RegExp(r'\s').hasMatch(value)) {
    throw ArgumentError.value(value, field, 'Must be a non-empty opaque token');
  }
}

void _requireSha256(String value, String field) {
  if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(value)) {
    throw ArgumentError.value(value, field, 'Expected a 64-character SHA-256 digest');
  }
}

void _nonNegative(int value, String field) {
  if (value < 0) throw ArgumentError.value(value, field);
}
