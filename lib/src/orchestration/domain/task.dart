import 'identifiers.dart';

/// Data is referenced by an opaque, app-managed handle rather than copied into
/// JSON or exposed as a host-specific path.
final class AqliEdgePayloadRef {
  AqliEdgePayloadRef({
    required this.id,
    required this.mediaType,
    required this.byteLength,
    this.sha256,
  }) {
    if (id.trim().isEmpty) throw ArgumentError.value(id, 'id');
    if (mediaType.trim().isEmpty) throw ArgumentError.value(mediaType, 'mediaType');
    if (byteLength < 0) throw ArgumentError.value(byteLength, 'byteLength');
    if (sha256 != null && !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(sha256!)) {
      throw ArgumentError.value(sha256, 'sha256', 'Expected a 64-character SHA-256 digest');
    }
  }

  final String id;
  final String mediaType;
  final int byteLength;
  final String? sha256;
}

/// Declares the required consistency boundary for a task or pipeline.
///
/// ACID is not automatically provided by inference. [atomic] means the
/// coordinator must reject the plan unless all required stages can execute
/// inside a supported atomic boundary. [compensatable] requires explicit
/// compensation contracts for externally visible effects. Inference-only
/// tasks should normally use [none].
enum AqliEdgeConsistencyMode {
  none,
  atomic,
  compensatable,
}

/// Idempotency is an application-visible contract, not a promise that a model
/// is deterministic. A durable idempotency store is supplied by the runtime
/// integration in a later milestone.
final class AqliEdgeTransactionPolicy {
  const AqliEdgeTransactionPolicy({
    this.consistency = AqliEdgeConsistencyMode.none,
    this.idempotencyKey,
    this.idempotencyScope,
    this.requireDurableAcceptance = false,
  });

  final AqliEdgeConsistencyMode consistency;
  final String? idempotencyKey;
  final String? idempotencyScope;
  final bool requireDurableAcceptance;

  void validate() {
    final key = idempotencyKey;
    final scope = idempotencyScope;
    if (key != null && (key.trim().isEmpty || key.length > 200)) {
      throw ArgumentError.value(key, 'idempotencyKey');
    }
    if ((key == null) != (scope == null) ||
        (scope != null && (scope.trim().isEmpty || scope.length > 160))) {
      throw ArgumentError('idempotencyKey and idempotencyScope must be provided together');
    }
    if (requireDurableAcceptance && key == null) {
      throw ArgumentError('Durable acceptance requires an idempotency key and scope');
    }
  }
}

final class AqliEdgeTaskConstraints {
  AqliEdgeTaskConstraints({
    this.offlineRequired = true,
    this.verifiedOnly = true,
    this.streamingRequired = false,
    this.maxMemoryBytes,
    this.maxInputBytes,
    this.priority = AqliEdgeTaskPriority.normal,
    this.deadline,
    Set<String> allowedBackends = const {},
    Set<AqliEdgeModelId> allowedModelIds = const {},
  }) : allowedBackends = Set.unmodifiable(allowedBackends),
       allowedModelIds = Set.unmodifiable(allowedModelIds);

  final bool offlineRequired;
  final bool verifiedOnly;
  final bool streamingRequired;
  final int? maxMemoryBytes;
  final int? maxInputBytes;
  final AqliEdgeTaskPriority priority;
  final DateTime? deadline;
  final Set<String> allowedBackends;
  final Set<AqliEdgeModelId> allowedModelIds;

  void validate() {
    if (maxMemoryBytes != null && maxMemoryBytes! <= 0) {
      throw ArgumentError.value(maxMemoryBytes, 'maxMemoryBytes');
    }
    if (maxInputBytes != null && maxInputBytes! < 0) {
      throw ArgumentError.value(maxInputBytes, 'maxInputBytes');
    }
    if (deadline != null && !deadline!.isUtc) {
      throw ArgumentError.value(deadline, 'deadline', 'Must be UTC');
    }
  }
}

enum AqliEdgeTaskPriority { background, low, normal, high, critical }

final class AqliEdgeTaskRequest {
  AqliEdgeTaskRequest({
    required this.taskId,
    required this.operationId,
    required this.input,
    required this.inputContract,
    AqliEdgeTaskConstraints? constraints,
    this.transaction = const AqliEdgeTransactionPolicy(),
    Map<String, Object> metadata = const {},
  }) : constraints = constraints ?? AqliEdgeTaskConstraints(),
       metadata = Map.unmodifiable(metadata) {
    this.constraints.validate();
    transaction.validate();
    metadata.forEach((key, value) {
      if (key.trim().isEmpty) throw ArgumentError.value(key, 'metadata');
      if (value is! String && value is! num && value is! bool) {
        throw ArgumentError.value(value, 'metadata', 'Only scalar values are allowed');
      }
    });
  }

  final AqliEdgeTaskId taskId;
  final AqliEdgeOperationId operationId;
  final AqliEdgePayloadRef input;
  final AqliEdgeContractId inputContract;
  final AqliEdgeTaskConstraints constraints;
  final AqliEdgeTransactionPolicy transaction;
  final Map<String, Object> metadata;

  Map<String, Object?> toMap() => {
    'taskId': taskId.value,
    'operationId': operationId.value,
    'input': {
      'id': input.id,
      'mediaType': input.mediaType,
      'byteLength': input.byteLength,
      if (input.sha256 != null) 'sha256': input.sha256,
    },
    'inputContract': inputContract.value,
    'constraints': {
      'offlineRequired': constraints.offlineRequired,
      'verifiedOnly': constraints.verifiedOnly,
      'streamingRequired': constraints.streamingRequired,
      if (constraints.maxMemoryBytes != null) 'maxMemoryBytes': constraints.maxMemoryBytes,
      if (constraints.maxInputBytes != null) 'maxInputBytes': constraints.maxInputBytes,
      'priority': constraints.priority.name,
      'allowedBackends': constraints.allowedBackends.toList()..sort(),
      'allowedModelIds': constraints.allowedModelIds.map((id) => id.value).toList()..sort(),
      if (constraints.deadline != null) 'deadline': constraints.deadline!.toIso8601String(),
    },
    'transaction': {
      'consistency': transaction.consistency.name,
      if (transaction.idempotencyKey != null) 'idempotencyKey': transaction.idempotencyKey,
      if (transaction.idempotencyScope != null) 'idempotencyScope': transaction.idempotencyScope,
      'requireDurableAcceptance': transaction.requireDurableAcceptance,
    },
    'metadata': Map<String, Object>.unmodifiable(metadata),
  };
}
