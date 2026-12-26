import 'identifiers.dart';
import 'task.dart';

final class AqliEdgePipelineEdge {
  const AqliEdgePipelineEdge({
    required this.fromStage,
    required this.toStage,
    required this.outputContract,
    required this.inputContract,
  });

  final AqliEdgeStageId fromStage;
  final AqliEdgeStageId toStage;
  final AqliEdgeContractId outputContract;
  final AqliEdgeContractId inputContract;
}

final class AqliEdgePipelineStage {
  AqliEdgePipelineStage({
    required this.id,
    required this.operationId,
    required this.inputContract,
    required this.outputContract,
    this.required = true,
    this.streaming = false,
    this.hasExternalSideEffects = false,
    this.compensationOperationId,
    Map<String, Object> configuration = const {},
  }) : configuration = Map.unmodifiable(configuration) {
    for (final entry in configuration.entries) {
      if (entry.key.trim().isEmpty ||
          (entry.value is! String && entry.value is! num && entry.value is! bool)) {
        throw ArgumentError.value(entry, 'configuration', 'Use non-empty keys and scalar values');
      }
    }
    if (compensationOperationId != null &&
        compensationOperationId == operationId) {
      throw ArgumentError('A stage cannot compensate itself using the same operation');
    }
  }

  final AqliEdgeStageId id;
  final AqliEdgeOperationId operationId;
  final AqliEdgeContractId inputContract;
  final AqliEdgeContractId outputContract;
  final bool required;
  final bool streaming;
  final bool hasExternalSideEffects;
  final AqliEdgeOperationId? compensationOperationId;
  final Map<String, Object> configuration;
}

final class AqliEdgePipelineRequest {
  AqliEdgePipelineRequest({
    required this.taskId,
    required List<AqliEdgePipelineStage> stages,
    required List<AqliEdgePipelineEdge> edges,
    required this.input,
    required this.inputContract,
    required this.entryStage,
    required this.outputStage,
    AqliEdgeTaskConstraints? constraints,
    this.transaction = const AqliEdgeTransactionPolicy(),
  }) : constraints = constraints ?? AqliEdgeTaskConstraints(),
       stages = List.unmodifiable(stages),
       edges = List.unmodifiable(edges) {
    this.constraints.validate();
    transaction.validate();
    if (this.stages.isEmpty) throw ArgumentError('A pipeline must contain at least one stage');
    if (this.stages.length > 256) throw ArgumentError('A pipeline cannot exceed 256 stages');
  }

  final AqliEdgeTaskId taskId;
  final List<AqliEdgePipelineStage> stages;
  final List<AqliEdgePipelineEdge> edges;
  final AqliEdgePayloadRef input;
  final AqliEdgeContractId inputContract;
  final AqliEdgeStageId entryStage;
  final AqliEdgeStageId outputStage;
  final AqliEdgeTaskConstraints constraints;
  final AqliEdgeTransactionPolicy transaction;
}
