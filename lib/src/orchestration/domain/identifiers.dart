/// Stable identifiers used by the orchestration domain.
///
/// These value objects deliberately avoid backend-specific types and local
/// filesystem paths. Their serialized values are suitable for logs and events.
final class AqliEdgeTaskId {
  AqliEdgeTaskId(String value) : value = _requireToken(value, 'taskId');
  final String value;
  @override
  String toString() => value;
  @override
  bool operator ==(Object other) => other is AqliEdgeTaskId && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

final class AqliEdgeStageId {
  AqliEdgeStageId(String value) : value = _requireToken(value, 'stageId');
  final String value;
  @override
  String toString() => value;
  @override
  bool operator ==(Object other) => other is AqliEdgeStageId && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

final class AqliEdgeOperationId {
  AqliEdgeOperationId(String value) : value = _requireToken(value, 'operationId');
  final String value;
  @override
  String toString() => value;
  @override
  bool operator ==(Object other) => other is AqliEdgeOperationId && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

final class AqliEdgeContractId {
  AqliEdgeContractId(String value) : value = _requireToken(value, 'contractId');
  final String value;
  @override
  String toString() => value;
  @override
  bool operator ==(Object other) => other is AqliEdgeContractId && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

final class AqliEdgeModelId {
  AqliEdgeModelId(String value) : value = _requireToken(value, 'modelId');
  final String value;
  @override
  String toString() => value;
  @override
  bool operator ==(Object other) => other is AqliEdgeModelId && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

String _requireToken(String value, String field) {
  final normalized = value.trim();
  final containsSeparator = normalized.contains('/') ||
      normalized.contains(String.fromCharCode(92)) ||
      RegExp(r'\\s').hasMatch(normalized);
  if (normalized.isEmpty || normalized.length > 160 || containsSeparator) {
    throw ArgumentError.value(
      value,
      field,
      'Must be a non-empty token of at most 160 characters without path separators or whitespace',
    );
  }
  return normalized;
}
