import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/model_action_state.dart';

void main() {
  group('modelActionState', () {
    test('summarizes no selected model', () {
      final state = _state(typedPath: '', selectedModelPath: null);

      expect(state.hasCurrentModelPath, isFalse);
      expect(state.hasModelPath, isFalse);
      expect(state.hasPendingModelPathChange, isFalse);
      expect(state.hasPendingModelPathClear, isFalse);
      expect(
        state.modelPathReadiness,
        'Choose, paste, download, or use a saved model',
      );
      expect(
        state.lifecycleSummary,
        'No model: Choose, paste, download, or use a saved model',
      );
    });

    test('prioritizes pending clear over sandbox import work', () {
      final state = _state(
        typedPath: '',
        selectedModelPath: '/Users/example/gemma.litertlm',
        source: ModelSource.local,
      );

      expect(state.hasCurrentModelPath, isTrue);
      expect(state.hasModelPath, isTrue);
      expect(state.needsSandboxImport, isTrue);
      expect(state.hasPendingModelPathClear, isTrue);
      expect(
        state.modelPathReadiness,
        'Typed path pending clear: gemma.litertlm will be cleared',
      );
      expect(
        state.lifecycleSummary,
        'Pending clear: Apply clear to remove the selected model',
      );
    });

    test('marks external local models as needing sandbox import', () {
      final state = _state(
        typedPath: '/Users/example/gemma.litertlm',
        selectedModelPath: '/Users/example/gemma.litertlm',
        source: ModelSource.local,
        localImportRootPath: '/tmp/aqli-imports',
      );

      expect(state.hasModelPath, isTrue);
      expect(state.modelPathInAppSandbox, isFalse);
      expect(state.needsSandboxImport, isTrue);
      expect(
        state.lifecycleSummary,
        'Needs sandbox import: Import sandbox to grant native file access',
      );
    });

    test('uses ready probe state for sandboxed models', () {
      final state = _state(
        typedPath: '/tmp/aqli-imports/gemma.litertlm',
        selectedModelPath: '/tmp/aqli-imports/gemma.litertlm',
        localImportRootPath: '/tmp/aqli-imports',
        modelProbeSummary: 'Ready: AQLI_EDGE_OK',
      );

      expect(state.hasCurrentModelPath, isTrue);
      expect(state.hasModelPath, isTrue);
      expect(state.modelPathInAppSandbox, isTrue);
      expect(state.needsSandboxImport, isFalse);
      expect(
        state.modelPathReadiness,
        'Selected path: gemma.litertlm (litert); ready in app sandbox',
      );
      expect(state.lifecycleSummary, 'Ready: Run the selected mode');
    });
  });
}

ModelActionState _state({
  required String typedPath,
  required String? selectedModelPath,
  ModelSource source = ModelSource.local,
  String? localImportRootPath,
  bool probingModel = false,
  bool warmingModel = false,
  String modelProbeSummary = 'Not checked',
  String warmModelStatus = 'Idle',
  String nativeFormatNextStep = 'Probe a model',
  String adapterNextStep = '',
}) {
  return modelActionState(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
    source: source,
    localImportRootPath: localImportRootPath,
    probingModel: probingModel,
    warmingModel: warmingModel,
    modelProbeSummary: modelProbeSummary,
    warmModelStatus: warmModelStatus,
    nativeFormatNextStep: nativeFormatNextStep,
    adapterNextStep: adapterNextStep,
  );
}
