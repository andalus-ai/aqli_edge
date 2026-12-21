import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/runtime/model_summaries.dart';

void main() {
  group('native format summaries', () {
    test('reports loading and unavailable runtime states', () {
      expect(
        nativeFormatReadinessSummary(
          loadingRuntime: true,
          nativeInfo: null,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          delegates: const [],
        ),
        'Loading runtime',
      );
      expect(
        nativeFormatNextStep(
          loadingRuntime: false,
          nativeInfo: null,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          delegates: const [],
        ),
        'Rebuild or reload the Flutter plugin runtime',
      );
    });

    test('summarizes a linked runnable LiteRT native profile', () {
      const info = AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'macos',
        buildProfile: 'snapshot',
        libraryPath: '/tmp/libaqli_edge.dylib',
        headerPath: '/tmp/aqli_edge.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        compiled: true,
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      );
      const delegates = [
        AqliEdgeNativeDelegate(
          name: 'LiteRT native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'ready',
        ),
      ];

      expect(
        nativeFormatReadinessSummary(
          loadingRuntime: false,
          nativeInfo: info,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          delegates: delegates,
        ),
        'LiteRT supported, runtime linked, delegate runnable, native text runnable',
      );
      expect(
        nativeFormatNextStep(
          loadingRuntime: false,
          nativeInfo: info,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          delegates: delegates,
        ),
        'Probe or run the selected model',
      );
    });

    test('reports unsupported operation features as blocked readiness', () {
      const info = AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'macos',
        buildProfile: 'snapshot',
        libraryPath: '/tmp/libaqli_edge.dylib',
        headerPath: '/tmp/aqli_edge.h',
        formats: {AqliEdgeModelFormat.onnx},
        features: {AqliEdgeFeature.text},
        compiled: true,
        onnxRuntimeLinked: true,
      );
      const delegates = [
        AqliEdgeNativeDelegate(
          name: 'ONNX native',
          kind: 'onnx',
          format: 'onnx',
          linked: true,
          runnable: true,
          message: 'ready',
        ),
      ];

      expect(
        nativeFormatReadinessSummary(
          loadingRuntime: false,
          nativeInfo: info,
          selectedFormat: AqliEdgeModelFormat.onnx,
          nativeMode: 'stt',
          delegates: delegates,
        ),
        'blocked: Feature speech-to-text is not enabled in this mobile runtime profile',
      );
      expect(
        nativeFormatNextStep(
          loadingRuntime: false,
          nativeInfo: info,
          selectedFormat: AqliEdgeModelFormat.onnx,
          nativeMode: 'stt',
          delegates: delegates,
        ),
        'Run the mobile builder with speech-to-text enabled',
      );
    });
  });

  group('model probe summaries', () {
    test('reports active and unchecked probes', () {
      expect(
        modelProbeSummary(
          probingModel: true,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          probe: null,
          readinessCacheProbe: null,
        ),
        'Checking litert text',
      );
      expect(
        modelProbeSummary(
          probingModel: false,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          probe: null,
          readinessCacheProbe: null,
        ),
        'Not checked',
      );
    });

    test('includes delegate, model inspection, and cache state', () {
      final probe = _probe(
        ready: false,
        code: 'AQLI_EDGE_DELEGATE_NOT_READY',
        delegateName: '',
        delegateLinked: true,
        delegateRunnable: false,
        modelFileChecked: true,
        modelFileReadable: true,
        modelContainer: 'litertlm',
        modelRecognized: true,
      );

      expect(
        modelProbeSummary(
          probingModel: false,
          selectedFormat: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          probe: probe,
          readinessCacheProbe: probe,
        ),
        'Not ready: AQLI_EDGE_DELEGATE_NOT_READY '
        '(litert linked/not runnable, feature=text, model=litertlm recognized, cached)',
      );
    });
  });

  group('adapter and segment summaries', () {
    test('summarizes adapter linked/runnable state', () {
      expect(adapterDiagnosticsSummary(null), 'Not checked');
      expect(
        adapterDiagnosticsSummary(
          _diagnostics(
            adapterLinked: true,
            adapterRunnable: false,
            code: 'AQLI_EDGE_DELEGATE_NOT_READY',
          ),
        ),
        'LiteRT adapter linked/not runnable, AQLI_EDGE_DELEGATE_NOT_READY',
      );
    });

    test('summarizes graph segment and decode metadata', () {
      final diagnostics = _diagnostics(
        modelSegmentCount: 2,
        modelLoadableSegmentIndex: 1,
        modelLoadableSegmentBytes: 2048,
        modelSignatures: 'serving_default',
        modelGenerationConfigPath: '/models/generation_config.json',
        modelGenerationStopTokens: '106,1',
        modelGenerationStopSource:
            'generation-config+tokenizer-vocab+tokenizer-specials',
        modelGraphCompiled: true,
        modelGraphFullyAccelerated: true,
        modelGraphLayout: 'decode',
        modelGraphSegments: 'segments decode=1 embedder=0',
        modelGraphAuxiliaryCompiled: 1,
        modelGraphAuxiliaryInvoked: 2,
        modelGraphAuxiliaryOutputBytes: 1024,
        modelGraphDecodeCompiled: 1,
        modelGraphDecodeInvoked: 1,
        modelGraphDecodeLogitsBytes: 4096,
        modelGraphDecodeOutputBytes: 512,
        modelGraphDecodeGreedyTokenId: 7,
        modelGraphDecodeTopTokenTexts: 'hello',
        modelGraphInputCount: 3,
        modelGraphOutputCount: 2,
        modelGraphKvCacheCount: 4,
        modelGraphTokenInputCount: 1,
        modelGraphEmbeddingInputCount: 2,
        modelGraphPerLayerEmbeddingInputCount: 3,
        modelGraphPositionInputCount: 1,
        modelGraphMaskInputCount: 1,
        modelGraphInputBytes: 8192,
        modelGraphOutputBytes: 1024,
      );

      final summary = modelSegmentSummary(
        probe: null,
        diagnostics: diagnostics,
      );

      expect(summary, contains('2 TFL3 segments'));
      expect(summary, contains('segment 1 opens (2.0 KiB)'));
      expect(summary, contains('signatures: serving_default'));
      expect(summary, contains('generation config ready'));
      expect(
        summary,
        contains(
          'stop ids 106,1 '
          '(generation config, tokenizer vocab, tokenizer specials)',
        ),
      );
      expect(summary, contains('compiled accelerated'));
      expect(summary, contains('aux compiled=1 invoked=2 out=1.0 KiB'));
      expect(
        summary,
        contains('decode compiled=1 invoked=1 logits=4.0 KiB out=512 B'),
      );
      expect(summary, contains('greedy token=7 topText=hello'));
      expect(summary, contains('decode io 3/2, kv=4'));
      expect(summary, contains('map token=1 emb=2 perLayer=3 pos=1 mask=1'));
      expect(summary, contains('buffers 8.0 KiB in/1.0 KiB out'));
    });

    test('summarizes decode plan and adapter checks', () {
      expect(
        decodePlanSummary(
          probe: _probe(modelGraphInvocationPlan: 'prefill then decode'),
          diagnostics: null,
        ),
        'prefill then decode',
      );
      expect(
        decodePlanSummary(
          probe: _probe(
            modelGraphDecodeInputs: 'tokens\n positions',
            modelGraphDecodeOutputs: 'logits\n kv',
          ),
          diagnostics: null,
        ),
        'inputs: tokens positions; outputs: logits kv',
      );
      expect(adapterChecksSummary(null), 'No checks');
      expect(
        adapterChecksSummary(
          _diagnostics(checks: const {'runtime': true, 'decode': false}),
        ),
        'runtime=ok, decode=pending',
      );
    });
  });
}

AqliEdgeModelProbe _probe({
  bool ready = true,
  String code = 'AQLI_EDGE_OK',
  String delegateName = 'LiteRT adapter',
  bool delegateLinked = true,
  bool delegateRunnable = true,
  bool modelFileChecked = false,
  bool modelFileReadable = false,
  String modelContainer = '',
  bool modelRecognized = false,
  String modelGraphInvocationPlan = '',
  String modelGraphDecodeInputs = '',
  String modelGraphDecodeOutputs = '',
}) {
  return AqliEdgeModelProbe(
    ready: ready,
    status: ready ? 0 : 1,
    code: code,
    message: ready ? 'ready' : 'not ready',
    modelPath: '/models/model.litertlm',
    format: AqliEdgeModelFormat.litert,
    mode: 'text',
    requiredFeature: 'text',
    backendLinked: true,
    bridgeOnly: false,
    delegateName: delegateName,
    delegateKind: 'litert',
    delegateLinked: delegateLinked,
    delegateRunnable: delegateRunnable,
    delegateMessage: ready ? 'ready' : 'not ready',
    modelFileChecked: modelFileChecked,
    modelFileReadable: modelFileReadable,
    modelContainer: modelContainer,
    modelRecognized: modelRecognized,
    modelGraphInvocationPlan: modelGraphInvocationPlan,
    modelGraphDecodeInputs: modelGraphDecodeInputs,
    modelGraphDecodeOutputs: modelGraphDecodeOutputs,
  );
}

AqliEdgeAdapterDiagnostics _diagnostics({
  bool adapterLinked = true,
  bool adapterRunnable = true,
  String code = 'AQLI_EDGE_OK',
  int modelSegmentCount = 0,
  int modelLoadableSegmentIndex = -1,
  int modelLoadableSegmentBytes = 0,
  String modelSignatures = '',
  String modelGenerationConfigPath = '',
  String modelGenerationStopTokens = '',
  String modelGenerationStopSource = '',
  bool modelGraphCompiled = false,
  bool modelGraphFullyAccelerated = false,
  String modelGraphLayout = '',
  String modelGraphSegments = '',
  int modelGraphAuxiliaryCompiled = 0,
  int modelGraphAuxiliaryInvoked = 0,
  int modelGraphAuxiliaryOutputBytes = 0,
  int modelGraphDecodeCompiled = 0,
  int modelGraphDecodeInvoked = 0,
  int modelGraphDecodeLogitsBytes = 0,
  int modelGraphDecodeOutputBytes = 0,
  int modelGraphDecodeGreedyTokenId = -1,
  String modelGraphDecodeTopTokenTexts = '',
  int modelGraphInputCount = 0,
  int modelGraphOutputCount = 0,
  int modelGraphKvCacheCount = 0,
  int modelGraphTokenInputCount = 0,
  int modelGraphEmbeddingInputCount = 0,
  int modelGraphPerLayerEmbeddingInputCount = 0,
  int modelGraphPositionInputCount = 0,
  int modelGraphMaskInputCount = 0,
  int modelGraphInputBytes = 0,
  int modelGraphOutputBytes = 0,
  Map<String, bool> checks = const {},
}) {
  return AqliEdgeAdapterDiagnostics(
    ready: adapterRunnable,
    status: adapterRunnable ? 0 : 1,
    code: code,
    message: adapterRunnable ? 'ready' : 'not ready',
    modelPath: '/models/model.litertlm',
    format: AqliEdgeModelFormat.litert,
    mode: 'text',
    requiredFeature: 'text',
    adapterName: 'LiteRT adapter',
    adapterKind: 'litert',
    adapterLinked: adapterLinked,
    adapterRunnable: adapterRunnable,
    adapterMessage: adapterRunnable ? 'ready' : 'not ready',
    nextStep: adapterRunnable ? 'Run model' : 'Probe a model',
    modelSegmentCount: modelSegmentCount,
    modelLoadableSegmentIndex: modelLoadableSegmentIndex,
    modelLoadableSegmentBytes: modelLoadableSegmentBytes,
    modelSignatures: modelSignatures,
    modelGenerationConfigPath: modelGenerationConfigPath,
    modelGenerationStopTokens: modelGenerationStopTokens,
    modelGenerationStopSource: modelGenerationStopSource,
    modelGraphCompiled: modelGraphCompiled,
    modelGraphFullyAccelerated: modelGraphFullyAccelerated,
    modelGraphLayout: modelGraphLayout,
    modelGraphSegments: modelGraphSegments,
    modelGraphAuxiliaryCompiled: modelGraphAuxiliaryCompiled,
    modelGraphAuxiliaryInvoked: modelGraphAuxiliaryInvoked,
    modelGraphAuxiliaryOutputBytes: modelGraphAuxiliaryOutputBytes,
    modelGraphDecodeCompiled: modelGraphDecodeCompiled,
    modelGraphDecodeInvoked: modelGraphDecodeInvoked,
    modelGraphDecodeLogitsBytes: modelGraphDecodeLogitsBytes,
    modelGraphDecodeOutputBytes: modelGraphDecodeOutputBytes,
    modelGraphDecodeGreedyTokenId: modelGraphDecodeGreedyTokenId,
    modelGraphDecodeTopTokenTexts: modelGraphDecodeTopTokenTexts,
    modelGraphInputCount: modelGraphInputCount,
    modelGraphOutputCount: modelGraphOutputCount,
    modelGraphKvCacheCount: modelGraphKvCacheCount,
    modelGraphTokenInputCount: modelGraphTokenInputCount,
    modelGraphEmbeddingInputCount: modelGraphEmbeddingInputCount,
    modelGraphPerLayerEmbeddingInputCount:
        modelGraphPerLayerEmbeddingInputCount,
    modelGraphPositionInputCount: modelGraphPositionInputCount,
    modelGraphMaskInputCount: modelGraphMaskInputCount,
    modelGraphInputBytes: modelGraphInputBytes,
    modelGraphOutputBytes: modelGraphOutputBytes,
    checks: checks,
  );
}
