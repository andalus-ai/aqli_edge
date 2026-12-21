import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/models/model_uri.dart';
import 'package:aqli_edge_example/src/runtime/chat_action_state.dart';

void main() {
  group('chatActionState', () {
    test('blocks pending model path changes before native readiness', () {
      final state = _state(
        typedModelPath: '/tmp/next.litertlm',
        selectedModelPath: '/tmp/current.litertlm',
        requestContract: _operationRequestContract('/tmp/current.litertlm'),
      );

      expect(state.blockReason, 'Apply model path changes before running');
      expect(state.runReadiness.canRun, isFalse);
      expect(
        state.runReadiness.summary,
        'Apply model path changes before running',
      );
    });

    test('validates required STT audio before native runtime availability', () {
      final state = _state(runMode: RunMode.stt, sttAudioPath: '');

      expect(state.sttAudioPathState.status, 'No audio file selected');
      expect(state.sttAudioPathState.blockReason, 'Choose an audio file');
      expect(state.blockReason, 'Choose an audio file');
      expect(state.runReadiness.canRun, isFalse);
    });

    test('keeps optional media state out of text runs', () {
      final state = _state(
        typedModelPath: defaultMemoryModelPath,
        selectedModelPath: defaultMemoryModelPath,
        requestContract: _operationRequestContract(defaultMemoryModelPath),
      );

      expect(state.sttAudioPathState.status, 'Not required');
      expect(state.visionImagePathState.status, 'Not required');
      expect(state.runReadiness.canRun, isTrue);
      expect(state.runReadiness.summary, 'Ready: memory bridge smoke model');
      expect(state.runReadiness.willCheckModelBeforeRun, isFalse);
    });

    test('keeps Vision image validation with run readiness', () {
      final state = _state(
        runMode: RunMode.vision,
        visionImagePath: '/tmp/frame.png',
        requestContract: _operationRequestContract(
          '/tmp/model.litertlm',
          mode: 'vision',
          features: const {AqliEdgeFeature.vision},
        ),
        fileExists: (_) => true,
        directoryExists: (_) => false,
        fileLength: (_) => 4096,
      );

      expect(state.visionImagePathState.ready, isTrue);
      expect(state.visionImagePathState.status, 'Ready: frame.png (4.0 KB)');
      expect(state.runReadiness.canRun, isTrue);
      expect(state.runReadiness.willCheckModelBeforeRun, isTrue);
    });
  });
}

ChatActionState _state({
  RunMode runMode = RunMode.text,
  String typedModelPath = '',
  String? selectedModelPath,
  String sttAudioPath = '',
  String? sttAudioImportRootPath,
  String visionImagePath = '',
  String? visionImageImportRootPath,
  bool running = false,
  bool downloading = false,
  bool importingLocalModel = false,
  bool pickingModel = false,
  bool pickingModelDirectory = false,
  bool pickingDownloadDirectory = false,
  bool pickingTokenizer = false,
  bool pickingSttAudio = false,
  bool pickingVisionImage = false,
  bool loadingRuntime = false,
  AqliEdgeNativeOperationRequestContract? requestContract,
  bool probingModel = false,
  AqliEdgeModelProbe? probe,
  bool Function(String path)? fileExists,
  bool Function(String path)? directoryExists,
  int? Function(String path)? fileLength,
}) {
  return chatActionState(
    runMode: runMode,
    typedModelPath: typedModelPath,
    selectedModelPath: selectedModelPath,
    sttAudioPath: sttAudioPath,
    sttAudioImportRootPath: sttAudioImportRootPath,
    visionImagePath: visionImagePath,
    visionImageImportRootPath: visionImageImportRootPath,
    running: running,
    downloading: downloading,
    importingLocalModel: importingLocalModel,
    pickingModel: pickingModel,
    pickingModelDirectory: pickingModelDirectory,
    pickingDownloadDirectory: pickingDownloadDirectory,
    pickingTokenizer: pickingTokenizer,
    pickingSttAudio: pickingSttAudio,
    pickingVisionImage: pickingVisionImage,
    loadingRuntime: loadingRuntime,
    requestContract: requestContract,
    probingModel: probingModel,
    probe: probe,
    fileExists: fileExists,
    directoryExists: directoryExists,
    fileLength: fileLength,
  );
}

AqliEdgeNativeOperationRequestContract _operationRequestContract(
  String modelPath, {
  AqliEdgeModelFormat format = AqliEdgeModelFormat.litert,
  String mode = 'text',
  String prompt = 'hello',
  Set<AqliEdgeFeature> features = const {AqliEdgeFeature.text},
}) {
  final info = AqliEdgeNativeRuntimeInfo(
    runtime: 'aqli_edge_native',
    version: '0.1.0',
    host: 'test',
    buildProfile: 'snapshot',
    libraryPath: '/tmp/libaqli_edge_runtime.dylib',
    headerPath: '/tmp/aqli_edge_runtime.h',
    formats: {format},
    features: features,
    litertRuntimeLinked: format == AqliEdgeModelFormat.litert,
    onnxRuntimeLinked: format == AqliEdgeModelFormat.onnx,
    litertTextGenerationRunnable: format == AqliEdgeModelFormat.litert,
    onnxTextGenerationRunnable: format == AqliEdgeModelFormat.onnx,
  );
  return info.operationRequestContractFor(
    AqliEdgeTextRequest(
      prompt: prompt,
      modelPath: modelPath,
      format: format,
      mode: mode,
    ),
    [
      AqliEdgeNativeDelegate(
        name: format == AqliEdgeModelFormat.litert
            ? 'aqli-litert-native'
            : 'aqli-onnx-native',
        kind: format.value,
        format: format.value,
        linked: true,
        runnable: true,
        message: 'ready',
      ),
    ],
  );
}
