import 'identifiers.dart';

enum AqliEdgeTaskStatus {
  accepted,
  validated,
  planned,
  queued,
  running,
  compensating,
  compensated,
  completed,
  failed,
  cancelled,
  rejected,
}

enum AqliEdgeTaskEventType {
  accepted,
  validated,
  planned,
  queued,
  stageStarted,
  stageProgress,
  stageCompleted,
  compensationStarted,
  completed,
  failed,
  cancelled,
}

final class AqliEdgeResourceEstimate {
  const AqliEdgeResourceEstimate({
    required this.peakMemoryBytes,
    required this.inputBytes,
    required this.estimatedDuration,
    this.persistentStorageBytes = 0,
    this.requiresAccelerator = false,
  });

  final int peakMemoryBytes;
  final int inputBytes;
  final Duration estimatedDuration;
  final int persistentStorageBytes;
  final bool requiresAccelerator;

  void validate() {
    if (peakMemoryBytes < 0 || inputBytes < 0 || persistentStorageBytes < 0 ||
        estimatedDuration.isNegative) {
      throw ArgumentError('Resource estimates cannot be negative');
    }
  }
}

final class AqliEdgePlanStage {
  const AqliEdgePlanStage({
    required this.stageId,
    required this.operationId,
    required this.backendId,
    required this.modelId,
    required this.verified,
    required this.offline,
  });

  final AqliEdgeStageId stageId;
  final AqliEdgeOperationId operationId;
  final String backendId;
  final AqliEdgeModelId modelId;
  final bool verified;
  final bool offline;
}

/// Immutable, explainable output of a side-effect-free planning phase.
final class AqliEdgeExecutionPlan {
  AqliEdgeExecutionPlan({
    required this.taskId,
    required this.createdAt,
    required List<AqliEdgePlanStage> stages,
    required this.resources,
    required this.capabilitySnapshotId,
    this.explanations = const [],
  }) : stages = List.unmodifiable(stages),
       explanations = List.unmodifiable(explanations) {
    if (!createdAt.isUtc) throw ArgumentError.value(createdAt, 'createdAt', 'Must be UTC');
    if (this.stages.isEmpty) throw ArgumentError('An executable plan needs at least one stage');
    if (capabilitySnapshotId.trim().isEmpty) {
      throw ArgumentError.value(capabilitySnapshotId, 'capabilitySnapshotId');
    }
    resources.validate();
  }

  final AqliEdgeTaskId taskId;
  final DateTime createdAt;
  final List<AqliEdgePlanStage> stages;
  final AqliEdgeResourceEstimate resources;
  final String capabilitySnapshotId;
  final List<String> explanations;
}

final class AqliEdgeTaskHandle {
  const AqliEdgeTaskHandle({
    required this.taskId,
    required this.acceptedAt,
    required this.status,
  });

  final AqliEdgeTaskId taskId;
  final DateTime acceptedAt;
  final AqliEdgeTaskStatus status;
}

final class AqliEdgeTaskEvent {
  const AqliEdgeTaskEvent({
    required this.taskId,
    required this.type,
    required this.occurredAt,
    this.stageId,
    this.sequence,
    this.progress,
    this.code,
    this.message,
    this.correlationId,
  });

  final AqliEdgeTaskId taskId;
  final AqliEdgeTaskEventType type;
  final DateTime occurredAt;
  final AqliEdgeStageId? stageId;
  final int? sequence;
  final double? progress;
  final String? code;
  final String? message;
  final String? correlationId;

  void validate() {
    if (!occurredAt.isUtc) throw ArgumentError.value(occurredAt, 'occurredAt', 'Must be UTC');
    if (sequence != null && sequence! < 0) throw ArgumentError.value(sequence, 'sequence');
    if (progress != null && (progress!.isNaN || progress! < 0 || progress! > 1)) {
      throw ArgumentError.value(progress, 'progress', 'Must be between 0 and 1');
    }
    const stageEvents = {
      AqliEdgeTaskEventType.stageStarted,
      AqliEdgeTaskEventType.stageProgress,
      AqliEdgeTaskEventType.stageCompleted,
      AqliEdgeTaskEventType.compensationStarted,
    };
    if (stageEvents.contains(type) && stageId == null) {
      throw ArgumentError('Stage lifecycle events require a stageId');
    }
  }
}
