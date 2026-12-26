import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_orchestration.dart';

AqliEdgePipelineRequest pipeline({
  List<AqliEdgePipelineStage>? stages,
  List<AqliEdgePipelineEdge>? edges,
  AqliEdgeConsistencyMode consistency = AqliEdgeConsistencyMode.none,
  bool sideEffects = false,
  AqliEdgeContractId? inputContract,
}) {
  final input = inputContract ?? AqliEdgeContractId('audio.pcm.v1');
  return AqliEdgePipelineRequest(
    taskId: AqliEdgeTaskId('task-1'),
    input: AqliEdgePayloadRef(
      id: 'payload-1',
      mediaType: 'audio/pcm',
      byteLength: 1024,
    ),
    inputContract: input,
    entryStage: AqliEdgeStageId('capture'),
    outputStage: AqliEdgeStageId('transcribe'),
    transaction: AqliEdgeTransactionPolicy(consistency: consistency),
    stages: stages ?? [
      AqliEdgePipelineStage(
        id: AqliEdgeStageId('capture'),
        operationId: AqliEdgeOperationId('audio-preprocess'),
        inputContract: input,
        outputContract: AqliEdgeContractId('audio.normalized.v1'),
        hasExternalSideEffects: sideEffects,
      ),
      AqliEdgePipelineStage(
        id: AqliEdgeStageId('transcribe'),
        operationId: AqliEdgeOperationId('speech-to-text'),
        inputContract: AqliEdgeContractId('audio.normalized.v1'),
        outputContract: AqliEdgeContractId('text.transcript.v1'),
      ),
    ],
    edges: edges ?? [
      AqliEdgePipelineEdge(
        fromStage: AqliEdgeStageId('capture'),
        toStage: AqliEdgeStageId('transcribe'),
        outputContract: AqliEdgeContractId('audio.normalized.v1'),
        inputContract: AqliEdgeContractId('audio.normalized.v1'),
      ),
    ],
  );
}

void main() {
  const validator = AqliEdgePipelineValidator();

  group('AqliEdgePipelineValidator', () {
    test('accepts a well-formed linear pipeline', () {
      expect(validator.validate(pipeline()).isValid, isTrue);
    });

    test('rejects duplicate stage identifiers', () {
      final request = pipeline(stages: [
        AqliEdgePipelineStage(
          id: AqliEdgeStageId('capture'),
          operationId: AqliEdgeOperationId('audio-preprocess'),
          inputContract: AqliEdgeContractId('audio.pcm.v1'),
          outputContract: AqliEdgeContractId('audio.normalized.v1'),
        ),
        AqliEdgePipelineStage(
          id: AqliEdgeStageId('capture'),
          operationId: AqliEdgeOperationId('speech-to-text'),
          inputContract: AqliEdgeContractId('audio.normalized.v1'),
          outputContract: AqliEdgeContractId('text.transcript.v1'),
        ),
      ]);
      expect(validator.validate(request).issues.map((e) => e.code),
          contains('duplicate_stage_id'));
    });

    test('rejects contract mismatch across an edge', () {
      final request = pipeline(edges: [
        AqliEdgePipelineEdge(
          fromStage: AqliEdgeStageId('capture'),
          toStage: AqliEdgeStageId('transcribe'),
          outputContract: AqliEdgeContractId('audio.pcm.v1'),
          inputContract: AqliEdgeContractId('audio.normalized.v1'),
        ),
      ]);
      expect(validator.validate(request).issues.map((e) => e.code),
          contains('contract_mismatch'));
    });

    test('rejects cyclic graphs', () {
      final request = pipeline(
        stages: [
          AqliEdgePipelineStage(
            id: AqliEdgeStageId('capture'),
            operationId: AqliEdgeOperationId('audio-preprocess'),
            inputContract: AqliEdgeContractId('audio.pcm.v1'),
            outputContract: AqliEdgeContractId('audio.normalized.v1'),
          ),
          AqliEdgePipelineStage(
            id: AqliEdgeStageId('transcribe'),
            operationId: AqliEdgeOperationId('speech-to-text'),
            inputContract: AqliEdgeContractId('audio.normalized.v1'),
            outputContract: AqliEdgeContractId('text.transcript.v1'),
          ),
        ],
        edges: [
          AqliEdgePipelineEdge(
            fromStage: AqliEdgeStageId('capture'),
            toStage: AqliEdgeStageId('transcribe'),
            outputContract: AqliEdgeContractId('audio.normalized.v1'),
            inputContract: AqliEdgeContractId('audio.normalized.v1'),
          ),
          AqliEdgePipelineEdge(
            fromStage: AqliEdgeStageId('transcribe'),
            toStage: AqliEdgeStageId('capture'),
            outputContract: AqliEdgeContractId('text.transcript.v1'),
            inputContract: AqliEdgeContractId('audio.pcm.v1'),
          ),
        ],
      );
      expect(validator.validate(request).issues.map((e) => e.code),
          contains('cycle_detected'));
    });

    test('rejects stages that are disconnected from the entry point', () {
      final request = pipeline(
        stages: [
          AqliEdgePipelineStage(
            id: AqliEdgeStageId('capture'),
            operationId: AqliEdgeOperationId('audio-preprocess'),
            inputContract: AqliEdgeContractId('audio.pcm.v1'),
            outputContract: AqliEdgeContractId('audio.normalized.v1'),
          ),
          AqliEdgePipelineStage(
            id: AqliEdgeStageId('transcribe'),
            operationId: AqliEdgeOperationId('speech-to-text'),
            inputContract: AqliEdgeContractId('audio.normalized.v1'),
            outputContract: AqliEdgeContractId('text.transcript.v1'),
          ),
          AqliEdgePipelineStage(
            id: AqliEdgeStageId('orphan'),
            operationId: AqliEdgeOperationId('vision'),
            inputContract: AqliEdgeContractId('image.rgb.v1'),
            outputContract: AqliEdgeContractId('vision.result.v1'),
          ),
        ],
      );
      expect(validator.validate(request).issues.map((e) => e.code),
          contains('unreachable_stage'));
    });

    test('fails closed when atomic transaction semantics are requested', () {
      final result = validator.validate(
          pipeline(consistency: AqliEdgeConsistencyMode.atomic));
      expect(result.issues.map((e) => e.code),
          contains('atomic_boundary_unavailable'));
    });

    test('requires compensation declarations for compensatable pipelines', () {
      final result = validator.validate(
          pipeline(consistency: AqliEdgeConsistencyMode.compensatable, sideEffects: true));
      expect(result.issues.map((e) => e.code),
          contains('missing_compensation'));
    });

    test('validateOrThrow returns a typed orchestration exception', () {
      expect(
        () => validator.validateOrThrow(
            pipeline(consistency: AqliEdgeConsistencyMode.atomic)),
        throwsA(isA<AqliEdgeOrchestrationException>().having(
          (error) => error.code,
          'code',
          AqliEdgeOrchestrationErrorCode.invalidPipeline,
        )),
      );
    });
  });


  group('AqliEdgeTaskStateMachine', () {
    const machine = AqliEdgeTaskStateMachine();

    test('allows the normal task lifecycle', () {
      expect(machine.canTransition(
        AqliEdgeTaskStatus.accepted,
        AqliEdgeTaskStatus.validated,
      ), isTrue);
      expect(machine.canTransition(
        AqliEdgeTaskStatus.running,
        AqliEdgeTaskStatus.completed,
      ), isTrue);
    });

    test('allows compensation only from running and then terminates', () {
      expect(machine.canTransition(
        AqliEdgeTaskStatus.running,
        AqliEdgeTaskStatus.compensating,
      ), isTrue);
      expect(machine.canTransition(
        AqliEdgeTaskStatus.compensating,
        AqliEdgeTaskStatus.compensated,
      ), isTrue);
      expect(machine.isTerminal(AqliEdgeTaskStatus.compensated), isTrue);
    });

    test('rejects illegal transitions and terminal-state reopening', () {
      expect(
        () => machine.validateTransition(
          AqliEdgeTaskStatus.accepted,
          AqliEdgeTaskStatus.completed,
        ),
        throwsA(isA<AqliEdgeOrchestrationException>()),
      );
      expect(machine.isTerminal(AqliEdgeTaskStatus.completed), isTrue);
      expect(machine.canTransition(
        AqliEdgeTaskStatus.completed,
        AqliEdgeTaskStatus.running,
      ), isFalse);
    });
  });
\n  group('domain immutability and lifecycle primitives', () {
    test('task constraints defensively copy mutable sets', () {
      final backends = <String>{'litert'};
      final constraints = AqliEdgeTaskConstraints(allowedBackends: backends);
      backends.add('onnx-runtime');
      expect(constraints.allowedBackends, {'litert'});
      expect(() => constraints.allowedBackends.add('bad'),
          throwsUnsupportedError);
    });

    test('pipeline stages defensively copy configuration', () {
      final configuration = <String, Object>{'language': 'id'};
      final stage = AqliEdgePipelineStage(
        id: AqliEdgeStageId('stt'),
        operationId: AqliEdgeOperationId('speech-to-text'),
        inputContract: AqliEdgeContractId('audio.pcm.v1'),
        outputContract: AqliEdgeContractId('text.v1'),
        configuration: configuration,
      );
      configuration['language'] = 'en';
      expect(stage.configuration['language'], 'id');
      expect(() => stage.configuration['new'] = true,
          throwsUnsupportedError);
    });

    test('cancellation is monotonic and idempotent', () async {
      final token = AqliEdgeCancellationToken();
      expect(token.isCancelled, isFalse);
      expect(token.cancel(), isTrue);
      expect(token.cancel(), isFalse);
      await token.whenCancelled;
      expect(token.isCancelled, isTrue);
      expect(token.throwIfCancelled, throwsStateError);
    });

    test('event validation rejects invalid progress and missing stage', () {
      final event = AqliEdgeTaskEvent(
        taskId: AqliEdgeTaskId('task-1'),
        type: AqliEdgeTaskEventType.stageProgress,
        occurredAt: DateTime.utc(2026),
        progress: 1.5,
      );
      expect(event.validate, throwsArgumentError);
    });

    test('payload references validate content digests', () {
      expect(
        () => AqliEdgePayloadRef(
          id: 'asset',
          mediaType: 'application/octet-stream',
          byteLength: 1,
          sha256: 'not-a-digest',
        ),
        throwsArgumentError,
      );
    });
  });
}
