import '../domain/errors.dart';
import '../domain/pipeline.dart';

final class AqliEdgePipelineValidationIssue {
  const AqliEdgePipelineValidationIssue({
    required this.code,
    required this.message,
    this.stageId,
  });

  final String code;
  final String message;
  final String? stageId;
}

final class AqliEdgePipelineValidationResult {
  AqliEdgePipelineValidationResult(Iterable<AqliEdgePipelineValidationIssue> issues)
      : issues = List.unmodifiable(issues);

  final List<AqliEdgePipelineValidationIssue> issues;
  bool get isValid => issues.isEmpty;
}

/// Pure, deterministic DAG and contract validator. It performs no I/O and
/// never probes models or native runtimes.
final class AqliEdgePipelineValidator {
  const AqliEdgePipelineValidator();

  AqliEdgePipelineValidationResult validate(AqliEdgePipelineRequest request) {
    final issues = <AqliEdgePipelineValidationIssue>[];
    final stages = <String, AqliEdgePipelineStage>{};
    for (final stage in request.stages) {
      if (stages.containsKey(stage.id.value)) {
        issues.add(AqliEdgePipelineValidationIssue(
          code: 'duplicate_stage_id',
          message: 'Duplicate stage id "${stage.id.value}"',
          stageId: stage.id.value,
        ));
      } else {
        stages[stage.id.value] = stage;
      }
    }

    if (!stages.containsKey(request.entryStage.value)) {
      issues.add(const AqliEdgePipelineValidationIssue(
        code: 'missing_entry_stage', message: 'Entry stage does not exist'));
    }
    if (!stages.containsKey(request.outputStage.value)) {
      issues.add(const AqliEdgePipelineValidationIssue(
        code: 'missing_output_stage', message: 'Output stage does not exist'));
    }

    final adjacency = <String, List<String>>{
      for (final id in stages.keys) id: <String>[],
    };
    final indegree = <String, int>{for (final id in stages.keys) id: 0};
    final edgeKeys = <String>{};

    for (final edge in request.edges) {
      final from = stages[edge.fromStage.value];
      final to = stages[edge.toStage.value];
      if (from == null || to == null) {
        issues.add(AqliEdgePipelineValidationIssue(
          code: 'dangling_edge',
          message: 'Edge references a stage that does not exist',
          stageId: edge.toStage.value,
        ));
        continue;
      }
      final key = '${edge.fromStage.value}->${edge.toStage.value}';
      if (!edgeKeys.add(key)) {
        issues.add(AqliEdgePipelineValidationIssue(
          code: 'duplicate_edge', message: 'Duplicate edge "$key"',
          stageId: edge.toStage.value));
        continue;
      }
      if (from.outputContract != edge.outputContract ||
          to.inputContract != edge.inputContract ||
          edge.outputContract != edge.inputContract) {
        issues.add(AqliEdgePipelineValidationIssue(
          code: 'contract_mismatch',
          message: 'Edge contracts do not match adjacent stage contracts',
          stageId: edge.toStage.value,
        ));
      }
      adjacency[edge.fromStage.value]!.add(edge.toStage.value);
      indegree[edge.toStage.value] = indegree[edge.toStage.value]! + 1;
    }

    final queue = <String>[
      for (final entry in indegree.entries)
        if (entry.value == 0) entry.key,
    ];
    var visited = 0;
    for (var index = 0; index < queue.length; index++) {
      final current = queue[index];
      visited++;
      for (final next in adjacency[current]!) {
        indegree[next] = indegree[next]! - 1;
        if (indegree[next] == 0) queue.add(next);
      }
    }
    if (visited != stages.length) {
      issues.add(const AqliEdgePipelineValidationIssue(
        code: 'cycle_detected', message: 'Pipeline graph must be acyclic'));
    }

    final entry = stages[request.entryStage.value];
    if (entry != null && entry.inputContract != request.inputContract) {
      issues.add(AqliEdgePipelineValidationIssue(
        code: 'entry_input_contract_mismatch',
        message: 'Pipeline input contract does not match the entry stage input contract',
        stageId: entry.id.value,
      ));
    }

    // Every declared stage must participate in the graph reachable from the
    // entry point. This prevents silently ignored required work or orphaned
    // optional branches from entering an execution plan.
    if (stages.containsKey(request.entryStage.value)) {
      final reachable = <String>{};
      final pending = <String>[request.entryStage.value];
      for (var index = 0; index < pending.length; index++) {
        final current = pending[index];
        if (!reachable.add(current)) continue;
        pending.addAll(adjacency[current]!.where((id) => !reachable.contains(id)));
      }
      for (final stageId in stages.keys.where((id) => !reachable.contains(id))) {
        issues.add(AqliEdgePipelineValidationIssue(
          code: 'unreachable_stage',
          message: 'Stage "$stageId" is not reachable from the pipeline entry',
          stageId: stageId,
        ));
      }
      if (!reachable.contains(request.outputStage.value)) {
        issues.add(const AqliEdgePipelineValidationIssue(
          code: 'unreachable_output',
          message: 'Output stage is not reachable from the pipeline entry'));
      }
    }

    if (stages.containsKey(request.entryStage.value)) {
      final incoming = request.edges.where((e) => e.toStage == request.entryStage);
      if (incoming.isNotEmpty) {
        issues.add(const AqliEdgePipelineValidationIssue(
          code: 'entry_has_predecessor', message: 'Entry stage cannot have incoming edges'));
      }
    }
    if (stages.containsKey(request.outputStage.value)) {
      final outgoing = request.edges.where((e) => e.fromStage == request.outputStage);
      if (outgoing.isNotEmpty) {
        issues.add(const AqliEdgePipelineValidationIssue(
          code: 'output_has_successor', message: 'Output stage cannot have outgoing edges'));
      }
    }

    if (request.transaction.consistency == AqliEdgeConsistencyMode.compensatable) {
      for (final stage in request.stages) {
        if (!stage.required || !stage.hasExternalSideEffects) continue;
        if (stage.compensationOperationId == null) {
          issues.add(AqliEdgePipelineValidationIssue(
            code: 'missing_compensation',
            message: 'Required side-effecting stage needs a compensation operation',
            stageId: stage.id.value,
          ));
        }
        if (request.transaction.idempotencyKey == null ||
            request.transaction.idempotencyScope == null) {
          issues.add(AqliEdgePipelineValidationIssue(
            code: 'missing_idempotency',
            message: 'Compensatable side effects require a scoped idempotency key',
            stageId: stage.id.value,
          ));
        }
      }
    }
    if (request.transaction.consistency == AqliEdgeConsistencyMode.atomic) {
      issues.add(const AqliEdgePipelineValidationIssue(
        code: 'atomic_boundary_unavailable',
        message: 'Atomic execution is not yet supported by the M8.1 domain layer'));
    }

    return AqliEdgePipelineValidationResult(issues);
  }

  void validateOrThrow(AqliEdgePipelineRequest request) {
    final result = validate(request);
    if (!result.isValid) {
      throw AqliEdgeOrchestrationException(
        code: AqliEdgeOrchestrationErrorCode.invalidPipeline,
        message: result.issues.map((issue) => issue.message).join('; '),
      );
    }
  }
}
