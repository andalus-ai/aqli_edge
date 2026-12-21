import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/models/model_uri.dart';
import 'package:aqli_edge_example/src/runtime/run_readiness.dart';

void main() {
  group('runPreflightBlockReason', () {
    test('returns null when no preflight state blocks the run', () {
      expect(_preflightReason(), isNull);
    });

    test('keeps the busy-state priority stable', () {
      expect(
        _preflightReason(running: true, downloading: true),
        'Request is already running',
      );
      expect(
        _preflightReason(downloading: true, importingLocalModel: true),
        'Wait for the model download to finish',
      );
      expect(
        _preflightReason(importingLocalModel: true, pickingModel: true),
        'Wait for the local model import to finish',
      );
      expect(
        _preflightReason(pickingModelDirectory: true, loadingRuntime: true),
        'Finish the open picker first',
      );
      expect(
        _preflightReason(pickingSttAudio: true, loadingRuntime: true),
        'Finish the open picker first',
      );
      expect(
        _preflightReason(pickingVisionImage: true, loadingRuntime: true),
        'Finish the open picker first',
      );
      expect(
        _preflightReason(loadingRuntime: true),
        'Wait for the native runtime to load',
      );
      expect(
        _preflightReason(pendingModelPathChange: true),
        'Apply model path changes before running',
      );
      expect(
        _preflightReason(loadingRuntime: true, pendingModelPathChange: true),
        'Wait for the native runtime to load',
      );
    });
  });

  group('runPreflightStatusSummary', () {
    test('formats blocked states for the status panel', () {
      expect(
        runPreflightStatusSummary(
          const RunReadinessState(
            blockReason: 'Wait for the native runtime to load',
            summary: 'Wait for the native runtime to load',
            willCheckModelBeforeRun: false,
          ),
        ),
        'Blocked: Wait for the native runtime to load',
      );
    });

    test('keeps ready summaries compact', () {
      expect(
        runPreflightStatusSummary(
          const RunReadinessState(
            blockReason: null,
            summary: 'Ready: will check model before running',
            willCheckModelBeforeRun: true,
          ),
        ),
        'Ready: will check model before running',
      );
      expect(
        runPreflightStatusSummary(
          const RunReadinessState(
            blockReason: null,
            summary: 'native bridge smoke request ready',
            willCheckModelBeforeRun: false,
          ),
        ),
        'Ready: native bridge smoke request ready',
      );
      expect(
        runPreflightStatusSummary(
          const RunReadinessState(
            blockReason: null,
            summary: '',
            willCheckModelBeforeRun: false,
          ),
        ),
        'Ready',
      );
    });
  });

  group('runTargetSummary', () {
    test('includes run mode, selected format, and native mode', () {
      expect(
        runTargetSummary(
          runMode: RunMode.text,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
        ),
        'Text on litert (native: text)',
      );
      expect(
        runTargetSummary(
          runMode: RunMode.tts,
          selectedFormat: AqliEdgeModelFormat.onnx,
          nativeMode: 'tts',
        ),
        'TTS on onnx (native: tts)',
      );
    });

    test('omits native mode when the value is empty', () {
      expect(
        runTargetSummary(
          runMode: RunMode.vision,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: '',
        ),
        'Vision on litert',
      );
    });
  });

  group('modelProbeBlockReason', () {
    test('blocks only while model probing is active', () {
      expect(modelProbeBlockReason(probingModel: false), isNull);
      expect(
        modelProbeBlockReason(probingModel: true),
        'Wait for the model check to finish',
      );
    });
  });

  group('runBlockReasonFromContracts', () {
    test('keeps preflight and runtime availability priority stable', () {
      expect(
        runBlockReasonFromContracts(
          preflightBlockReason: 'Wait for the model download to finish',
          requestContract: _operationRequestContract('/tmp/model.litertlm'),
          probingModel: false,
          probe: null,
        ),
        'Wait for the model download to finish',
      );
      expect(
        runBlockReasonFromContracts(
          preflightBlockReason: null,
          requestContract: null,
          probingModel: false,
          probe: null,
        ),
        'Native runtime is unavailable',
      );
    });

    test('accepts memory bridge requests without model readiness checks', () {
      final contract = _operationRequestContract(defaultMemoryModelPath);

      expect(
        runBlockReasonFromContracts(
          preflightBlockReason: null,
          requestContract: contract,
          probingModel: true,
          probe: null,
        ),
        isNull,
      );
    });

    test('blocks file-backed requests while probing or after failed probe', () {
      final contract = _operationRequestContract('/tmp/model.litertlm');

      expect(
        runBlockReasonFromContracts(
          preflightBlockReason: null,
          requestContract: contract,
          probingModel: true,
          probe: null,
        ),
        'Wait for the model check to finish',
      );
      expect(
        runBlockReasonFromContracts(
          preflightBlockReason: null,
          requestContract: contract,
          probingModel: false,
          probe: _failedProbe('/tmp/model.litertlm'),
        ),
        'Model check failed: AQLI_EDGE_DELEGATE_NOT_READY',
      );
    });

    test('blocks unsupported native operation features before probing', () {
      final contract = _operationRequestContract(
        '/tmp/whisper.onnx',
        format: AqliEdgeModelFormat.onnx,
        mode: 'stt',
        prompt: '/tmp/audio.wav',
        features: const {AqliEdgeFeature.text},
        runtimeLinked: true,
      );

      expect(
        runBlockReasonFromContracts(
          preflightBlockReason: null,
          requestContract: contract,
          probingModel: true,
          probe: null,
        ),
        'Feature speech-to-text is not enabled in this mobile runtime profile',
      );
    });
  });

  group('runReadinessSummaryFromContract', () {
    test('prefers block reasons and falls back to readiness summaries', () {
      final contract = _operationRequestContract(defaultMemoryModelPath);

      expect(
        runReadinessSummaryFromContract(
          blockReason: 'Enter a prompt',
          readiness: contract.readinessWithProbe(null),
        ),
        'Enter a prompt',
      );
      expect(
        runReadinessSummaryFromContract(
          blockReason: null,
          readiness: contract.readinessWithProbe(null),
        ),
        'Ready: memory bridge smoke model',
      );
      expect(
        runReadinessSummaryFromContract(blockReason: null, readiness: null),
        'Runtime unavailable',
      );
    });
  });

  group('willCheckModelBeforeRun', () {
    test(
      'detects file-backed runs that still need the automatic model check',
      () {
        final fileContract = _operationRequestContract('/tmp/model.litertlm');
        final memoryContract = _operationRequestContract(
          defaultMemoryModelPath,
        );

        expect(
          willCheckModelBeforeRun(
            blockReason: null,
            readiness: fileContract.readinessWithProbe(null),
          ),
          isTrue,
        );
        expect(
          willCheckModelBeforeRun(
            blockReason: 'Wait for the model check to finish',
            readiness: fileContract.readinessWithProbe(null),
          ),
          isFalse,
        );
        expect(
          willCheckModelBeforeRun(
            blockReason: null,
            readiness: memoryContract.readinessWithProbe(null),
          ),
          isFalse,
        );
        expect(
          willCheckModelBeforeRun(
            blockReason: null,
            readiness: fileContract.readinessWithProbe(
              _failedProbe('/tmp/model.litertlm'),
            ),
          ),
          isFalse,
        );
        expect(
          willCheckModelBeforeRun(blockReason: null, readiness: null),
          isFalse,
        );
      },
    );
  });

  group('runReadinessStateFromContracts', () {
    test('keeps summary, canRun, and automatic check state together', () {
      final fileContract = _operationRequestContract('/tmp/model.litertlm');
      final memoryContract = _operationRequestContract(defaultMemoryModelPath);

      final fileState = runReadinessStateFromContracts(
        preflightBlockReason: null,
        requestContract: fileContract,
        probingModel: false,
        probe: null,
      );
      expect(fileState.blockReason, isNull);
      expect(fileState.canRun, isTrue);
      expect(fileState.summary, 'Ready: will check model before running');
      expect(fileState.willCheckModelBeforeRun, isTrue);

      final blockedState = runReadinessStateFromContracts(
        preflightBlockReason: 'Wait for the native runtime to load',
        requestContract: fileContract,
        probingModel: false,
        probe: null,
      );
      expect(blockedState.canRun, isFalse);
      expect(blockedState.summary, 'Wait for the native runtime to load');
      expect(blockedState.willCheckModelBeforeRun, isFalse);

      final memoryState = runReadinessStateFromContracts(
        preflightBlockReason: null,
        requestContract: memoryContract,
        probingModel: false,
        probe: null,
      );
      expect(memoryState.canRun, isTrue);
      expect(memoryState.summary, 'Ready: memory bridge smoke model');
      expect(memoryState.willCheckModelBeforeRun, isFalse);
    });
  });

  group('runActionButtonLabel', () {
    test('labels automatic checks, direct runs, and active runs', () {
      expect(
        runActionButtonLabel(
          runMode: RunMode.text,
          runReadiness: const RunReadinessState(
            blockReason: null,
            summary: 'Ready',
            willCheckModelBeforeRun: true,
          ),
          running: false,
        ),
        'Check & Run Text',
      );
      expect(
        runActionButtonLabel(
          runMode: RunMode.tts,
          runReadiness: const RunReadinessState(
            blockReason: null,
            summary: 'Ready',
            willCheckModelBeforeRun: false,
          ),
          running: false,
        ),
        'Run TTS',
      );
      expect(
        runActionButtonLabel(
          runMode: RunMode.stt,
          runReadiness: const RunReadinessState(
            blockReason: null,
            summary: 'Ready',
            willCheckModelBeforeRun: false,
          ),
          running: false,
        ),
        'Run STT',
      );
      expect(
        runActionButtonLabel(
          runMode: RunMode.vision,
          runReadiness: const RunReadinessState(
            blockReason: null,
            summary: 'Ready',
            willCheckModelBeforeRun: true,
          ),
          running: false,
        ),
        'Check & Run Vision',
      );
      expect(
        runActionButtonLabel(
          runMode: RunMode.text,
          runReadiness: const RunReadinessState(
            blockReason: null,
            summary: 'Ready',
            willCheckModelBeforeRun: true,
          ),
          running: true,
        ),
        'Running',
      );
    });
  });
}

String? _preflightReason({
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
  bool pendingModelPathChange = false,
}) {
  return runPreflightBlockReason(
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
    pendingModelPathChange: pendingModelPathChange,
  );
}

AqliEdgeNativeOperationRequestContract _operationRequestContract(
  String modelPath, {
  AqliEdgeModelFormat format = AqliEdgeModelFormat.litert,
  String mode = 'text',
  String prompt = 'hello',
  Set<AqliEdgeFeature> features = const {AqliEdgeFeature.text},
  bool runtimeLinked = true,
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
    litertRuntimeLinked: format == AqliEdgeModelFormat.litert && runtimeLinked,
    onnxRuntimeLinked: format == AqliEdgeModelFormat.onnx && runtimeLinked,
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

AqliEdgeModelProbe _failedProbe(String modelPath) {
  return AqliEdgeModelProbe(
    ready: false,
    status: 7,
    code: 'AQLI_EDGE_DELEGATE_NOT_READY',
    message: 'delegate not ready',
    modelPath: modelPath,
    format: AqliEdgeModelFormat.litert,
    mode: 'text',
    requiredFeature: 'text',
    backendLinked: true,
    bridgeOnly: false,
    delegateName: 'aqli-litert-native',
    delegateKind: 'litert',
    delegateLinked: true,
    delegateRunnable: false,
    delegateMessage: 'delegate not ready',
  );
}
