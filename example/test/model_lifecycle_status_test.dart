import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/runtime/model_lifecycle_status.dart';

void main() {
  group('modelLifecycleStatus', () {
    test('summarizes empty and pending path states first', () {
      expect(
        _status(hasModelPath: false).summary,
        'No model: Choose, paste, download, or use a saved model',
      );
      expect(
        _status(
          hasPendingModelPathChange: true,
          hasPendingModelPathClear: true,
        ).summary,
        'Pending clear: Apply clear to remove the selected model',
      );
      expect(
        _status(hasPendingModelPathChange: true).summary,
        'Pending apply: Apply model path changes',
      );
    });

    test('summarizes active native lifecycle work', () {
      expect(
        _status(probingModel: true).summary,
        'Checking: Wait for the native model probe',
      );
      expect(
        _status(warmingModel: true).summary,
        'Warming: Wait for the native model cache',
      );
    });

    test('summarizes sandbox, ready, and failure states', () {
      expect(
        _status(needsSandboxImport: true).summary,
        'Needs sandbox import: Import sandbox to grant native file access',
      );
      expect(
        _status(modelProbeSummary: 'Ready: AQLI_EDGE_OK').summary,
        'Ready: Run the selected mode',
      );
      expect(
        _status(warmModelStatus: 'Warm: model.litertlm').summary,
        'Warm: Run the selected mode',
      );
      expect(
        _status(
          modelProbeSummary: 'Not ready: AQLI_EDGE_DELEGATE_NOT_READY',
          adapterNextStep: 'Use a supported LiteRT container',
        ).summary,
        'Probe failed: Use a supported LiteRT container',
      );
    });

    test('uses path and native next steps for unchecked models', () {
      expect(
        _status(
          modelPathReadiness:
              'Selected path: model.litertlm (litert); remote cache artifact',
        ).summary,
        'Ready to check: Check model or run with the remote cache artifact',
      );
      expect(
        _status(modelPathInAppSandbox: true).summary,
        'Ready to check: Check model or warm cache',
      );
      expect(
        _status(nativeFormatNextStep: 'Probe a model first').summary,
        'Ready to check: Probe a model first',
      );
    });
  });
}

ModelLifecycleStatus _status({
  bool hasModelPath = true,
  bool hasPendingModelPathChange = false,
  bool hasPendingModelPathClear = false,
  bool needsSandboxImport = false,
  bool modelPathInAppSandbox = false,
  bool probingModel = false,
  bool warmingModel = false,
  String modelPathReadiness = 'Selected path: model.litertlm',
  String modelProbeSummary = 'Not checked',
  String warmModelStatus = 'Idle',
  String nativeFormatNextStep = 'Check model diagnostics',
  String adapterNextStep = '',
}) {
  return modelLifecycleStatus(
    hasModelPath: hasModelPath,
    hasPendingModelPathChange: hasPendingModelPathChange,
    hasPendingModelPathClear: hasPendingModelPathClear,
    needsSandboxImport: needsSandboxImport,
    modelPathInAppSandbox: modelPathInAppSandbox,
    probingModel: probingModel,
    warmingModel: warmingModel,
    modelPathReadiness: modelPathReadiness,
    modelProbeSummary: modelProbeSummary,
    warmModelStatus: warmModelStatus,
    nativeFormatNextStep: nativeFormatNextStep,
    adapterNextStep: adapterNextStep,
  );
}
