enum AqliEdgeOrchestrationErrorCode {
  invalidTask,
  invalidPipeline,
  unsupportedOperation,
  capabilityUnavailable,
  modelMissing,
  modelIncompatible,
  resourceExhausted,
  backendInitializationFailed,
  executionFailed,
  stageFailed,
  cancelled,
  deadlineExceeded,
  idempotencyConflict,
  persistenceUnavailable,
  consistencyNotSupported,
}

final class AqliEdgeOrchestrationException implements Exception {
  const AqliEdgeOrchestrationException({
    required this.code,
    required this.message,
    this.taskId,
    this.stageId,
    this.retryable = false,
    this.cause,
  });

  final AqliEdgeOrchestrationErrorCode code;
  final String message;
  final String? taskId;
  final String? stageId;
  final bool retryable;
  final Object? cause;

  @override
  String toString() => 'AqliEdgeOrchestrationException(${code.name}): $message';
}
