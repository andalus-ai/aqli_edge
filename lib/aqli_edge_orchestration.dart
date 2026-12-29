/// Public, backend-neutral domain contracts for AQLI Edge orchestration.
///
/// This library intentionally exposes no native interpreter/session handles.
/// Runtime execution and durable task acceptance are implemented by later M8
/// layers behind these contracts.
export 'src/orchestration/domain/cancellation_token.dart';
export 'src/orchestration/domain/errors.dart';
export 'src/orchestration/domain/execution.dart';
export 'src/orchestration/domain/identifiers.dart';
export 'src/orchestration/domain/pipeline.dart';
export 'src/orchestration/domain/task.dart';
export 'src/orchestration/domain/task_state_machine.dart';
export 'src/orchestration/validation/pipeline_validator.dart';

export 'src/orchestration/application/outbox_dispatcher.dart';
