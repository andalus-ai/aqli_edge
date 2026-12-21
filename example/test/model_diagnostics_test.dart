import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/model_diagnostics.dart';

void main() {
  group('modelProbeLogLines', () {
    test('formats delegate, graph, tokenizer, and decode diagnostics', () {
      const probe = AqliEdgeModelProbe(
        ready: false,
        status: 2,
        code: 'AQLI_EDGE_DELEGATE_NOT_READY',
        message: 'LiteRT delegate is not ready',
        modelPath: '/models/gemma.litertlm',
        format: AqliEdgeModelFormat.litert,
        mode: 'text',
        requiredFeature: 'text',
        backendLinked: true,
        bridgeOnly: false,
        delegateName: 'litert-native',
        delegateKind: 'litert',
        delegateLinked: true,
        delegateRunnable: false,
        delegateMessage: 'delegate linked',
        modelInspection: 'LiteRT-LM container did not expose TFL3',
        modelTokenizerPath: '/models/tokenizer.json',
        modelGenerationConfigPath: '/models/generation_config.json',
        modelGenerationStopTokens: '106,1',
        modelGenerationStopSource: 'generation-config+tokenizer-vocab',
        modelSignatures: 'serving_default',
        modelGraphMessage: 'compiled graph metadata',
        modelGraphLayout: 'decode',
        modelGraphSegments: 'segment 0',
        modelGraphAuxiliaryMessage: 'aux invoked',
        modelGraphDecodeMessage: 'decode invoked',
        modelGraphDecodeGreedyTokenId: 42,
        modelGraphDecodeTopTokenIds: '42,7',
        modelGraphDecodeTopTokenTexts: 'hello,world',
        modelGraphIoSummary: 'inputs=2 outputs=1',
        modelGraphInvocationPlan: 'prefill then decode',
      );

      final lines = modelProbeLogLines(probe);

      expect(
        lines.first,
        'Model probe: AQLI_EDGE_DELEGATE_NOT_READY '
        '(LiteRT-LM container did not expose TFL3)',
      );
      expect(lines, contains('Model delegate: LiteRT delegate is not ready'));
      expect(lines, contains('Model tokenizer: /models/tokenizer.json'));
      expect(
        lines,
        contains('Model generation config: /models/generation_config.json'),
      );
      expect(
        lines,
        contains(
          'Model generation stops: 106,1 '
          '(generation config, tokenizer vocab)',
        ),
      );
      expect(lines, contains('Model graph layout: decode (segment 0)'));
      expect(
        lines,
        contains('Model decode logits: greedy=42, top=42,7, text=hello,world'),
      );
      expect(lines, contains('Model invocation plan: prefill then decode'));
    });

    test('uses graph segments when layout is missing', () {
      const probe = AqliEdgeModelProbe(
        ready: true,
        status: 0,
        code: 'AQLI_EDGE_OK',
        message: 'ready',
        modelPath: '/models/model.onnx',
        format: AqliEdgeModelFormat.onnx,
        mode: 'tts',
        requiredFeature: 'tts',
        backendLinked: true,
        bridgeOnly: false,
        delegateName: 'onnx-native',
        delegateKind: 'onnx',
        delegateLinked: true,
        delegateRunnable: true,
        delegateMessage: 'ready',
        modelGraphSegments: 'segment 1',
      );

      expect(
        modelProbeLogLines(probe),
        contains('Model graph segments: segment 1'),
      );
    });
  });

  group('nativeRunNeedsTokenizer', () {
    test('detects unresolved tokenizer fields', () {
      expect(
        nativeRunNeedsTokenizer(
          const AqliEdgeTextResult(
            rawText: 'diagnostic',
            fields: {'tokenizer': 'unresolved'},
          ),
        ),
        isTrue,
      );
      expect(
        nativeRunNeedsTokenizer(
          const AqliEdgeTextResult(
            rawText: 'diagnostic',
            fields: {'promptTokens': 'unresolved'},
          ),
        ),
        isTrue,
      );
      expect(
        nativeRunNeedsTokenizer(
          const AqliEdgeTextResult(
            rawText: 'diagnostic',
            fields: {'generatedTokenTexts': 'unresolved'},
          ),
        ),
        isTrue,
      );
      expect(
        nativeRunNeedsTokenizer(
          const AqliEdgeTextResult(
            rawText: 'diagnostic',
            fields: {'generatedTextPreview': 'unresolved'},
          ),
        ),
        isTrue,
      );
      expect(
        nativeRunNeedsTokenizer(
          const AqliEdgeTextResult(
            rawText: 'diagnostic',
            fields: {'generatedTextStatus': 'tokenizer-unresolved'},
          ),
        ),
        isTrue,
      );
    });

    test('accepts resolved native diagnostics', () {
      expect(
        nativeRunNeedsTokenizer(
          const AqliEdgeTextResult(
            rawText: 'diagnostic',
            fields: {
              'tokenizer': 'ready',
              'promptTokens': '1,2',
              'generatedTokenTexts': 'hello',
              'generatedTextPreview': 'hello',
            },
          ),
        ),
        isFalse,
      );
    });

    test('does not request tokenizer recovery when native found one', () {
      expect(
        nativeRunNeedsTokenizer(
          const AqliEdgeTextResult(
            rawText: 'diagnostic',
            fields: {
              'tokenizer': '/models/gemma/tokenizer.json',
              'tokenizerStatus': 'ready',
              'generatedTokenTexts': 'unresolved',
              'generatedTextPreview': 'unresolved',
            },
          ),
        ),
        isFalse,
      );
    });
  });

  group('automatic tokenizer recovery attempts', () {
    test('marks attempts once per normalized model path', () {
      final attempted = <String>{};

      expect(
        markAutomaticTokenizerRecoveryAttempt(
          attemptedModelPaths: attempted,
          modelPath: '/tmp/models/../models/gemma.litertlm',
        ),
        isTrue,
      );
      expect(
        markAutomaticTokenizerRecoveryAttempt(
          attemptedModelPaths: attempted,
          modelPath: '/tmp/models/gemma.litertlm',
        ),
        isFalse,
      );

      clearAutomaticTokenizerRecoveryAttempt(
        attemptedModelPaths: attempted,
        modelPath: '/tmp/models/gemma.litertlm',
      );

      expect(
        markAutomaticTokenizerRecoveryAttempt(
          attemptedModelPaths: attempted,
          modelPath: '/tmp/models/gemma.litertlm',
        ),
        isTrue,
      );
    });

    test('formats skipped automatic recovery log line', () {
      expect(
        automaticTokenizerRecoveryAlreadyAttemptedLogLine(
          '/tmp/models/gemma.litertlm',
        ),
        'Tokenizer recovery already attempted for gemma.litertlm; '
        'skipping automatic retry',
      );
    });
  });

  group('model diagnostics export', () {
    test('uses redacted copy message', () {
      expect(
        modelDiagnosticsCopiedMessage,
        'Redacted model diagnostics copied',
      );
    });

    test('formats an empty local model state', () {
      final diagnostics = exportModelDiagnostics(
        modelSource: ModelSource.local,
        selectedFormat: AqliEdgeModelFormat.litert,
        modelLabel: null,
        selectedModelPath: null,
        typedModelPath: '',
        modelLifecycleSummary:
            'No model: Choose, paste, download, or use a saved model',
        modelPathReadiness: 'No model path selected',
        runTargetSummary: 'Text on litert (native: text)',
        runPreflightSummary:
            'Blocked: Choose, paste, download, or use a saved model',
        modelLibraryStatus: 'No saved models',
        currentModelLibraryStatus: 'No current model selected',
        currentModelLibraryCompatibility: null,
        edgeModelDirectoryStatus: 'Not configured',
        edgeModelDirectoryScanStatus: 'Not configured',
        edgeModelDirectoryScanDetails: null,
        edgeModelDirectoryScannedAt: null,
        localImportCacheStatus: 'Local import cache: empty',
        localImportStatus: 'Idle',
        remoteCacheStatus: 'Not checked',
        tokenizerImportStatus: 'Idle',
        downloadStatus: 'Idle',
        nativeFormatReadiness: 'LiteRT supported',
        nativeFormatNextStep: 'Choose a model',
        hasCurrentModelPath: false,
        modelPathInAppSandbox: false,
        hasPendingModelPathChange: false,
        hasPendingModelPathClear: false,
        probingModel: false,
        modelProbeSummary: 'Unchecked',
        warmingModel: false,
        warmModelStatus: 'Idle',
        showAdapterDiagnostics: false,
        adapterSummary: 'No adapter diagnostics',
        modelSegmentSummary: 'No segments',
        decodePlanSummary: 'No decode plan',
        adapterChecksSummary: 'No checks',
        adapterNextStep: '',
        generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5),
      );

      expect(diagnostics, contains('Aqli Edge model diagnostics'));
      expect(diagnostics, contains('generatedAt: 2026-06-02T03:04:05.000Z'));
      expect(diagnostics, contains('source: Local'));
      expect(diagnostics, contains('format: litert'));
      expect(diagnostics, contains('selected: none'));
      expect(diagnostics, contains('selectedModelPath: none'));
      expect(diagnostics, contains('typedModelPath: none'));
      expect(diagnostics, contains('hasCurrentModelPath: false'));
      expect(diagnostics, contains('savedCompatibility: none'));
      expect(diagnostics, contains('edgeDirectory: Not configured'));
      expect(diagnostics, contains('edgeDirectoryScan: Not configured'));
      expect(diagnostics, contains('edgeDirectoryScanDetails: none'));
      expect(diagnostics, contains('edgeDirectoryScannedAt: none'));
      expect(diagnostics, contains('localImportDetails: none'));
      expect(
        diagnostics,
        contains('localImportCache: Local import cache: empty'),
      );
      expect(
        diagnostics,
        contains(
          'lifecycle: No model: Choose, paste, download, or use a saved model',
        ),
      );
      expect(
        diagnostics,
        contains(
          'runPreflight: Blocked: Choose, paste, download, or use a saved model',
        ),
      );
      expect(diagnostics, contains('runTarget: Text on litert (native: text)'));
      expect(diagnostics, contains('adapter: unavailable'));
    });

    test('exports selected model readiness and adapter diagnostics', () {
      final diagnostics = exportModelDiagnostics(
        modelSource: ModelSource.huggingFace,
        selectedFormat: AqliEdgeModelFormat.onnx,
        modelLabel: 'MOSS-TTS-Nano-100M-ONNX',
        selectedModelPath: '/models/moss/model.onnx',
        typedModelPath: '/models/moss/model.onnx',
        modelLifecycleSummary: 'Ready: Run the selected mode',
        modelPathReadiness: 'Selected path: model.onnx (onnx)',
        runTargetSummary: 'TTS on onnx (native: tts)',
        runPreflightSummary: 'Ready: native TTS',
        modelLibraryStatus: '2 saved models',
        currentModelLibraryStatus: 'Saved current: MOSS',
        currentModelLibraryCompatibility: 'onnx | remote cache | probe ready',
        edgeModelDirectoryStatus: 'Configured: /models/edge',
        edgeModelDirectoryScanStatus:
            '2 mobile models (1 litert, 1 onnx); selected mobile.litertlm',
        edgeModelDirectoryScanDetails:
            '2 scan errors: /models/edge/private: Permission denied; 1 more',
        edgeModelDirectoryScannedAt: '2026-06-02T03:00:00.000Z',
        localModelImportDetails: 'Imported from model.onnx, 10 MB',
        localImportCacheStatus:
            'Local import cache: 1 active, 1 orphaned (12 MB)',
        localImportStatus: 'Idle',
        remoteCacheStatus: 'Cached model ready',
        tokenizerImportStatus: 'Tokenizer ready',
        downloadStatus: 'Downloaded',
        nativeFormatReadiness: 'ONNX supported, runtime linked',
        nativeFormatNextStep: 'Run the selected model',
        hasCurrentModelPath: true,
        modelPathInAppSandbox: true,
        hasPendingModelPathChange: false,
        hasPendingModelPathClear: false,
        probingModel: false,
        modelProbeSummary: 'Ready: AQLI_EDGE_OK',
        warmingModel: false,
        warmModelStatus: 'Warm: ready',
        showAdapterDiagnostics: true,
        adapterSummary: 'onnx runnable, AQLI_EDGE_OK',
        modelSegmentSummary: '1 segment',
        decodePlanSummary: 'tts decoder',
        adapterChecksSummary: 'graph ok',
        adapterNextStep: 'Run the selected model',
        generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5),
      );

      expect(diagnostics, contains('source: Hugging Face'));
      expect(diagnostics, contains('format: onnx'));
      expect(diagnostics, contains('selected: MOSS-TTS-Nano-100M-ONNX'));
      expect(
        diagnostics,
        contains('selectedModelPath: /models/moss/model.onnx'),
      );
      expect(diagnostics, contains('modelPathInAppSandbox: true'));
      expect(
        diagnostics,
        contains('savedCompatibility: onnx | remote cache | probe ready'),
      );
      expect(diagnostics, contains('edgeDirectory: Configured: /models/edge'));
      expect(
        diagnostics,
        contains(
          'edgeDirectoryScan: 2 mobile models (1 litert, 1 onnx); selected mobile.litertlm',
        ),
      );
      expect(
        diagnostics,
        contains(
          'edgeDirectoryScanDetails: 2 scan errors: /models/edge/private: Permission denied; 1 more',
        ),
      );
      expect(
        diagnostics,
        contains('edgeDirectoryScannedAt: 2026-06-02T03:00:00.000Z'),
      );
      expect(
        diagnostics,
        contains('localImportDetails: Imported from model.onnx, 10 MB'),
      );
      expect(
        diagnostics,
        contains(
          'localImportCache: Local import cache: 1 active, 1 orphaned (12 MB)',
        ),
      );
      expect(diagnostics, contains('remoteCache: Cached model ready'));
      expect(diagnostics, contains('tokenizer: Tokenizer ready'));
      expect(
        diagnostics,
        contains('nativeOperation: ONNX supported, runtime linked'),
      );
      expect(diagnostics, contains('readiness: Ready: AQLI_EDGE_OK'));
      expect(diagnostics, contains('runTarget: TTS on onnx (native: tts)'));
      expect(diagnostics, contains('runPreflight: Ready: native TTS'));
      expect(diagnostics, contains('adapter: onnx runnable, AQLI_EDGE_OK'));
      expect(diagnostics, contains('segments: 1 segment'));
      expect(diagnostics, contains('decode: tts decoder'));
      expect(diagnostics, contains('adapterNext: Run the selected model'));
    });
  });
}
