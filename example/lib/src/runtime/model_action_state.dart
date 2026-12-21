import '../models/example_models.dart';
import '../services/model_paths.dart';
import 'model_lifecycle_status.dart';

/// Captures model path and lifecycle state for the model action controls.
class ModelActionState {
  const ModelActionState({
    required this.hasCurrentModelPath,
    required this.modelPathInAppSandbox,
    required this.needsSandboxImport,
    required this.hasPendingModelPathChange,
    required this.hasPendingModelPathClear,
    required this.hasModelPath,
    required this.modelPathReadiness,
    required this.lifecycleSummary,
  });

  final bool hasCurrentModelPath;
  final bool modelPathInAppSandbox;
  final bool needsSandboxImport;
  final bool hasPendingModelPathChange;
  final bool hasPendingModelPathClear;
  final bool hasModelPath;
  final String modelPathReadiness;
  final String lifecycleSummary;
}

ModelActionState modelActionState({
  required String typedPath,
  required String? selectedModelPath,
  required ModelSource source,
  required String? localImportRootPath,
  required bool probingModel,
  required bool warmingModel,
  required String modelProbeSummary,
  required String warmModelStatus,
  required String nativeFormatNextStep,
  required String adapterNextStep,
}) {
  final hasCurrentModelPath = normalizedModelPath(selectedModelPath) != null;
  final modelPathInAppSandbox = selectedModelPathInAppSandbox(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
    localImportRootPath: localImportRootPath,
  );
  final needsSandboxImport = selectedModelPathNeedsSandboxImport(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
    source: source,
    localImportRootPath: localImportRootPath,
  );
  final hasPendingChange = hasPendingModelPathChange(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  );
  final hasPendingClear = hasPendingModelPathClear(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  );
  final hasModelPath = hasSelectedModelPathForAction(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  );
  final readiness = modelPathReadinessSummary(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
    source: source,
    localImportRootPath: localImportRootPath,
    emptyTypedPathClearsSelected: true,
  );
  final lifecycle = modelLifecycleStatus(
    hasModelPath: hasModelPath,
    hasPendingModelPathChange: hasPendingChange,
    hasPendingModelPathClear: hasPendingClear,
    needsSandboxImport: needsSandboxImport,
    modelPathInAppSandbox: modelPathInAppSandbox,
    probingModel: probingModel,
    warmingModel: warmingModel,
    modelPathReadiness: readiness,
    modelProbeSummary: modelProbeSummary,
    warmModelStatus: warmModelStatus,
    nativeFormatNextStep: nativeFormatNextStep,
    adapterNextStep: adapterNextStep,
  );
  return ModelActionState(
    hasCurrentModelPath: hasCurrentModelPath,
    modelPathInAppSandbox: modelPathInAppSandbox,
    needsSandboxImport: needsSandboxImport,
    hasPendingModelPathChange: hasPendingChange,
    hasPendingModelPathClear: hasPendingClear,
    hasModelPath: hasModelPath,
    modelPathReadiness: readiness,
    lifecycleSummary: lifecycle.summary,
  );
}
