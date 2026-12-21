/// Summarizes the current model lifecycle stage and the next user action.
class ModelLifecycleStatus {
  const ModelLifecycleStatus({required this.stage, required this.nextStep});

  final String stage;
  final String nextStep;

  String get summary => '$stage: $nextStep';
}

ModelLifecycleStatus modelLifecycleStatus({
  required bool hasModelPath,
  required bool hasPendingModelPathChange,
  required bool hasPendingModelPathClear,
  required bool needsSandboxImport,
  required bool modelPathInAppSandbox,
  required bool probingModel,
  required bool warmingModel,
  required String modelPathReadiness,
  required String modelProbeSummary,
  required String warmModelStatus,
  required String nativeFormatNextStep,
  required String adapterNextStep,
}) {
  if (!hasModelPath) {
    return const ModelLifecycleStatus(
      stage: 'No model',
      nextStep: 'Choose, paste, download, or use a saved model',
    );
  }
  if (hasPendingModelPathClear) {
    return const ModelLifecycleStatus(
      stage: 'Pending clear',
      nextStep: 'Apply clear to remove the selected model',
    );
  }
  if (hasPendingModelPathChange) {
    return const ModelLifecycleStatus(
      stage: 'Pending apply',
      nextStep: 'Apply model path changes',
    );
  }
  if (probingModel) {
    return const ModelLifecycleStatus(
      stage: 'Checking',
      nextStep: 'Wait for the native model probe',
    );
  }
  if (warmingModel) {
    return const ModelLifecycleStatus(
      stage: 'Warming',
      nextStep: 'Wait for the native model cache',
    );
  }
  if (needsSandboxImport) {
    return const ModelLifecycleStatus(
      stage: 'Needs sandbox import',
      nextStep: 'Import sandbox to grant native file access',
    );
  }
  if (modelProbeSummary.startsWith('Ready:')) {
    return const ModelLifecycleStatus(
      stage: 'Ready',
      nextStep: 'Run the selected mode',
    );
  }
  if (modelProbeSummary.startsWith('Not ready:')) {
    return ModelLifecycleStatus(
      stage: 'Probe failed',
      nextStep: _firstNonEmpty(adapterNextStep, nativeFormatNextStep),
    );
  }
  if (warmModelStatus.startsWith('Warm:')) {
    return const ModelLifecycleStatus(
      stage: 'Warm',
      nextStep: 'Run the selected mode',
    );
  }
  if (modelPathInAppSandbox) {
    return const ModelLifecycleStatus(
      stage: 'Ready to check',
      nextStep: 'Check model or warm cache',
    );
  }
  return ModelLifecycleStatus(
    stage: 'Ready to check',
    nextStep: _firstNonEmpty(
      _nextStepFromPathReadiness(modelPathReadiness),
      nativeFormatNextStep,
    ),
  );
}

String _nextStepFromPathReadiness(String readiness) {
  if (readiness.contains('remote cache artifact')) {
    return 'Check model or run with the remote cache artifact';
  }
  return '';
}

String _firstNonEmpty(String preferred, String fallback) {
  final trimmed = preferred.trim();
  if (trimmed.isNotEmpty) {
    return trimmed;
  }
  final fallbackTrimmed = fallback.trim();
  return fallbackTrimmed.isEmpty ? 'Check model diagnostics' : fallbackTrimmed;
}
