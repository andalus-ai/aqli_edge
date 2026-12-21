import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/model_uri.dart';
import 'package:aqli_edge_example/src/runtime/model_preparation.dart';

void main() {
  group('model preparation helpers', () {
    test('formats cache keys and preparing status', () {
      expect(
        modelReadinessCacheKey(
          format: AqliEdgeModelFormat.litert,
          nativeMode: 'text',
          modelPath: '/tmp/mobile_actions.litertlm',
          fileFingerprint: 'model:10:20,tokenizer.json:2:30',
        ),
        'litert|text|/tmp/mobile_actions.litertlm|files:'
        'model:10:20,tokenizer.json:2:30',
      );
      expect(
        shouldApplyModelPreparationUpdate(requestId: 4, currentRequestId: 4),
        isTrue,
      );
      expect(
        shouldApplyModelPreparationUpdate(requestId: 4, currentRequestId: 5),
        isFalse,
      );
      expect(
        staleModelPreparationLogLine('/tmp/mobile_actions.litertlm'),
        'Ignored stale model preparation for mobile_actions.litertlm',
      );
      expect(
        staleRunPreparationLogLine('/tmp/mobile_actions.litertlm'),
        'Run cancelled because model preparation became stale for '
        'mobile_actions.litertlm',
      );
      expect(
        const StaleModelPreparationException(
          '/tmp/mobile_actions.litertlm',
        ).toString(),
        'Ignored stale model preparation for mobile_actions.litertlm',
      );
      expect(
        preparingModelStatus('/tmp/mobile_actions.litertlm'),
        'Preparing mobile_actions.litertlm',
      );
    });

    test('fingerprints model and sidecar files for readiness cache', () async {
      final directory = await Directory.systemTemp.createTemp(
        'aqli_edge_model_cache_',
      );
      try {
        final model = File('${directory.path}/model.litertlm');
        final tokenizer = File('${directory.path}/tokenizer.json');
        await model.writeAsString('abc');
        await tokenizer.writeAsString('{}');

        final first = await modelReadinessFileFingerprint(
          modelPath: model.path,
          sidecarFiles: const ['tokenizer.json', 'generation_config.json'],
        );
        expect(first, contains('model:3:'));
        expect(first, contains('tokenizer.json:2:'));
        expect(first, contains('generation_config.json:missing'));

        await tokenizer.writeAsString('{"changed":true}');
        final second = await modelReadinessFileFingerprint(
          modelPath: model.path,
          sidecarFiles: const ['tokenizer.json', 'generation_config.json'],
        );
        expect(second, isNot(first));
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('maps warm preparation results into UI cache state', () {
      final warmed = warmModelStateForPreparation(
        preparation: _preparation(warmed: true),
        modelPath: '/tmp/model.litertlm',
        cacheKey: 'litert|text|/tmp/model.litertlm',
      );
      final failed = warmModelStateForPreparation(
        preparation: _preparation(warmError: 'delegate failed'),
        modelPath: '/tmp/model.litertlm',
        cacheKey: 'litert|text|/tmp/model.litertlm',
      );
      final skipped = warmModelStateForPreparation(
        preparation: _preparation(warmSkippedReason: 'adapter not ready'),
        modelPath: '/tmp/model.litertlm',
        cacheKey: 'litert|text|/tmp/model.litertlm',
      );
      final unchanged = warmModelStateForPreparation(
        preparation: _preparation(),
        modelPath: '/tmp/model.litertlm',
        cacheKey: 'litert|text|/tmp/model.litertlm',
      );

      expect(warmed?.cacheKey, 'litert|text|/tmp/model.litertlm');
      expect(warmed?.status, 'Warm: model.litertlm');
      expect(failed?.cacheKey, isNull);
      expect(failed?.status, 'Warm failed: delegate failed');
      expect(skipped?.cacheKey, isNull);
      expect(skipped?.status, 'Not warmed: adapter not ready');
      expect(unchanged, isNull);
    });

    test('formats warm model action messages', () {
      final noSelection = warmModelNoSelectionMessage();
      final skipped = warmModelSkippedMessage('delegate missing');

      expect(noSelection.status, 'No model selected');
      expect(noSelection.logLine, 'Warm skipped: no model selected');
      expect(skipped.status, 'Warm skipped: delegate missing');
      expect(skipped.logLine, 'Warm skipped: delegate missing');
      expect(
        warmModelAlreadyWarmLogLine('/tmp/model.litertlm'),
        'Native model cache already warm for model.litertlm',
      );
      expect(releasedWarmModelStatus(), 'Released');
      expect(
        releaseWarmModelFailedStatus('bridge unavailable'),
        'Release failed: bridge unavailable',
      );
      expect(
        cachedModelReadinessLogLine('/tmp/model.litertlm'),
        'Using cached model readiness for model.litertlm',
      );
    });

    test('formats tokenizer status from native probes', () {
      expect(tokenizerImportStatusForProbe(null), isNull);
      expect(tokenizerImportStatusForProbe(_readyProbe()), isNull);
      expect(
        tokenizerImportStatusForProbe(
          _readyProbe(modelTokenizerPath: '/models/gemma/tokenizer.json'),
        ),
        'Ready: tokenizer.json',
      );
    });

    test('restores cached model preparations with warm state', () {
      final probe = _readyProbe();
      final diagnostics = AqliEdgeAdapterDiagnostics.fromProbe(
        probe,
        nextStep: 'Adapter ready',
      );
      final cacheKey = modelReadinessCacheKey(
        format: AqliEdgeModelFormat.litert,
        nativeMode: 'text',
        modelPath: '/tmp/model.litertlm',
      );

      final cached = cachedModelPreparationResult(
        modelPath: '/tmp/model.litertlm',
        cacheKey: cacheKey,
        readinessCacheKey: cacheKey,
        readinessCacheProbe: probe,
        readinessCacheDiagnostics: diagnostics,
        warmModelCacheKey: cacheKey,
        readinessForProbe: _readiness,
      );
      final coldCached = cachedModelPreparationResult(
        modelPath: '/tmp/model.litertlm',
        cacheKey: cacheKey,
        readinessCacheKey: cacheKey,
        readinessCacheProbe: probe,
        readinessCacheDiagnostics: diagnostics,
        warmModelCacheKey: null,
        readinessForProbe: _readiness,
      );

      expect(cached?.probe, probe);
      expect(cached?.diagnostics, diagnostics);
      expect(cached?.preparation.readiness.ready, isTrue);
      expect(cached?.preparation.warmed, isTrue);
      expect(cached?.preparation.actionableWarmSkippedReason, isNull);
      expect(
        cached?.logLine,
        'Using cached model readiness for model.litertlm',
      );
      expect(coldCached?.preparation.warmed, isFalse);
      expect(
        coldCached?.preparation.actionableWarmSkippedReason,
        'cache not warm yet',
      );
    });

    test('skips unusable or unavailable cached model preparations', () {
      final probe = _readyProbe();
      final cacheKey = modelReadinessCacheKey(
        format: AqliEdgeModelFormat.litert,
        nativeMode: 'text',
        modelPath: '/tmp/model.litertlm',
      );

      expect(
        cachedModelPreparationResult(
          modelPath: '/tmp/model.litertlm',
          cacheKey: cacheKey,
          readinessCacheKey: 'other',
          readinessCacheProbe: probe,
          readinessCacheDiagnostics: null,
          warmModelCacheKey: null,
          readinessForProbe: _readiness,
        ),
        isNull,
      );
      expect(
        cachedModelPreparationResult(
          modelPath: '/tmp/model.litertlm',
          cacheKey: cacheKey,
          readinessCacheKey: cacheKey,
          readinessCacheProbe: null,
          readinessCacheDiagnostics: null,
          warmModelCacheKey: null,
          readinessForProbe: _readiness,
        ),
        isNull,
      );
      expect(
        () => cachedModelPreparationResult(
          modelPath: '/tmp/model.litertlm',
          cacheKey: cacheKey,
          readinessCacheKey: cacheKey,
          readinessCacheProbe: probe,
          readinessCacheDiagnostics: null,
          warmModelCacheKey: null,
          readinessForProbe: (_) => null,
        ),
        throwsStateError,
      );
    });

    test('formats summary and follow-up log lines', () {
      final probe = _readyProbe();
      final preparation = _preparation(
        probe: probe,
        diagnostics: AqliEdgeAdapterDiagnostics.fromProbe(
          probe,
          nextStep: 'Adapter ready; run the selected model.',
        ),
        warmed: true,
      );

      expect(
        modelPreparationSummaryLogLines(preparation),
        contains('Model preparation: Ready: native text'),
      );
      expect(
        modelPreparationSummaryLogLines(preparation).last,
        'Model preparation next: Run the selected model',
      );
      expect(
        modelPreparationFollowupLogLines(
          preparation: preparation,
          modelPath: '/tmp/model.litertlm',
        ),
        [
          'Adapter next step: Adapter ready; run the selected model.',
          'Native model cache warmed for model.litertlm',
        ],
      );
    });

    test('packages preparation cache updates and log lines', () {
      final probe = _readyProbe(
        modelTokenizerPath: '/models/gemma/tokenizer.json',
      );
      final diagnostics = AqliEdgeAdapterDiagnostics.fromProbe(
        probe,
        nextStep: 'Adapter ready; run the selected model.',
      );
      final preparation = _preparation(
        probe: probe,
        diagnostics: diagnostics,
        warmed: true,
      );
      final cacheKey = 'litert|text|/tmp/model.litertlm';

      final update = modelPreparationStateUpdate(
        preparation: preparation,
        modelPath: '/tmp/model.litertlm',
        cacheKey: cacheKey,
      );

      expect(update.probe, probe);
      expect(update.diagnostics, diagnostics);
      expect(update.tokenizerImportStatus, 'Ready: tokenizer.json');
      expect(update.readinessCacheKey, cacheKey);
      expect(update.readinessCacheProbe, probe);
      expect(update.readinessCacheDiagnostics, diagnostics);
      expect(update.warmState?.cacheKey, cacheKey);
      expect(update.warmState?.status, 'Warm: model.litertlm');
      expect(
        update.logLines,
        containsAllInOrder([
          'Model preparation: Ready: native text',
          'Model probe: AQLI_EDGE_OK (ready)',
          'Adapter next step: Adapter ready; run the selected model.',
          'Native model cache warmed for model.litertlm',
        ]),
      );
    });

    test('packages preparations without probes without caching readiness', () {
      final preparation = _preparation(warmSkippedReason: 'adapter not ready');

      final update = modelPreparationStateUpdate(
        preparation: preparation,
        modelPath: '/tmp/model.litertlm',
        cacheKey: 'litert|text|/tmp/model.litertlm',
      );

      expect(update.probe, isNull);
      expect(update.readinessCacheKey, isNull);
      expect(update.readinessCacheProbe, isNull);
      expect(update.readinessCacheDiagnostics, isNull);
      expect(update.warmState?.cacheKey, isNull);
      expect(update.warmState?.status, 'Not warmed: adapter not ready');
      expect(
        update.logLines,
        contains('Native model cache not warmed: adapter not ready'),
      );
    });

    test('clears cached readiness after preparation failures', () {
      final update = modelPreparationFailureStateUpdate(
        'AQLI_EDGE_DELEGATE_NOT_READY: delegate failed',
      );

      expect(update.probe, isNull);
      expect(update.diagnostics, isNull);
      expect(update.readinessCacheKey, isNull);
      expect(update.readinessCacheProbe, isNull);
      expect(update.readinessCacheDiagnostics, isNull);
      expect(update.warmModelCacheKey, isNull);
      expect(
        update.warmModelStatus,
        'Warm skipped: AQLI_EDGE_DELEGATE_NOT_READY: delegate failed',
      );
      expect(update.probingModel, isFalse);
      expect(update.warmingModel, isFalse);
    });

    test('reports diagnostics and warm errors in follow-up log lines', () {
      final lines = modelPreparationFollowupLogLines(
        preparation: _preparation(
          diagnosticsError: 'not supported on this host',
          warmError: 'open failed',
        ),
        modelPath: '/tmp/model.litertlm',
      );

      expect(lines, [
        'Adapter diagnostics unavailable: not supported on this host',
        'Native model cache warm failed: open failed',
      ]);
    });

    test('retries native access when preparation diagnostics show permission', () {
      final preparation = _preparation(
        probe: _failedProbe(
          message: 'LiteRT-LM container scan failed: open failed',
          modelInspection:
              'LiteRT-LM container scan failed: open failed: Operation not permitted',
        ),
        warmSkippedReason:
            'AQLI_EDGE_DELEGATE_NOT_READY: Operation not permitted',
      );

      final decision = nativeAccessRetryDecision(
        modelPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
        preparation: preparation,
        isFileAccessPermissionError: _containsPermissionError,
      );

      expect(decision.shouldRetry, isTrue);
      expect(decision.diagnosticsText, contains('Operation not permitted'));
      expect(
        decision.logLine,
        'Native probe could not read the model path; importing and retrying once',
      );
    });

    test(
      'does not retry native access for memory or non-permission failures',
      () {
        final permissionPreparation = _preparation(
          probe: _failedProbe(message: 'Operation not permitted'),
        );
        final graphPreparation = _preparation(
          probe: _failedProbe(message: 'model graph could not be loaded'),
        );

        expect(
          nativeAccessRetryDecision(
            modelPath: defaultMemoryModelPath,
            preparation: permissionPreparation,
            isFileAccessPermissionError: _containsPermissionError,
          ).shouldRetry,
          isFalse,
        );
        expect(
          nativeAccessRetryDecision(
            modelPath: '/tmp/model.litertlm',
            preparation: graphPreparation,
            isFileAccessPermissionError: _containsPermissionError,
          ).shouldRetry,
          isFalse,
        );
      },
    );

    test('builds failed probe details for file-backed probe errors', () {
      final probe = failedModelProbeForProbeError(
        error: StateError('bad model path'),
        modelPath: '/tmp/model.litertlm',
        selectedFormat: AqliEdgeModelFormat.litert,
        nativeMode: 'text',
      );

      expect(probe.ready, isFalse);
      expect(probe.status, 1);
      expect(probe.code, 'AQLI_EDGE_INVALID_ARGUMENT');
      expect(probe.message, contains('bad model path'));
      expect(probe.requiredFeature, 'text');
      expect(probe.bridgeOnly, isFalse);
      expect(probe.delegateName, 'litert-native');
      expect(probe.delegateKind, 'litert');
      expect(probe.delegateLinked, isFalse);
      expect(probe.delegateRunnable, isFalse);
      expect(
        probe.delegateMessage,
        'probe failed before native delegate selection',
      );
    });

    test('builds failed probe details for memory TTS probe errors', () {
      final probe = failedModelProbeForProbeError(
        error: ArgumentError('empty prompt'),
        modelPath: defaultMemoryModelPath,
        selectedFormat: AqliEdgeModelFormat.onnx,
        nativeMode: 'tts',
      );

      expect(probe.requiredFeature, 'tts');
      expect(probe.bridgeOnly, isTrue);
      expect(probe.delegateName, 'aqli-edge-bridge');
      expect(probe.delegateKind, 'bridge');
      expect(probe.delegateLinked, isTrue);
      expect(probe.format, AqliEdgeModelFormat.onnx);
      expect(probe.mode, 'tts');
    });
  });
}

AqliEdgeNativeModelPreparation _preparation({
  AqliEdgeModelProbe? probe,
  AqliEdgeAdapterDiagnostics? diagnostics,
  String? diagnosticsError,
  bool warmed = false,
  String? warmError,
  String? warmSkippedReason,
}) {
  return AqliEdgeNativeModelPreparation(
    readiness: _readiness(probe),
    diagnostics: diagnostics,
    diagnosticsError: diagnosticsError,
    warmed: warmed,
    warmError: warmError,
    warmSkippedReason: warmSkippedReason,
  );
}

AqliEdgeNativeModelReadinessContract _readiness(AqliEdgeModelProbe? probe) {
  final request =
      const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: '/tmp/libaqli_edge_runtime.dylib',
        headerPath: '/tmp/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ).operationRequestContractFor(
        const AqliEdgeTextRequest(
          prompt: 'hello',
          modelPath: '/tmp/model.litertlm',
        ),
        const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: true,
            message: 'delegate runnable',
          ),
        ],
      );
  return request.readinessWithProbe(probe);
}

AqliEdgeModelProbe _readyProbe({String modelTokenizerPath = ''}) {
  return AqliEdgeModelProbe(
    ready: true,
    status: 0,
    code: 'AQLI_EDGE_OK',
    message: 'ready',
    modelPath: '/tmp/model.litertlm',
    format: AqliEdgeModelFormat.litert,
    mode: 'text',
    requiredFeature: 'text',
    backendLinked: true,
    bridgeOnly: false,
    delegateName: 'aqli-litert-native',
    delegateKind: 'litert',
    delegateLinked: true,
    delegateRunnable: true,
    delegateMessage: 'delegate runnable',
    modelTokenizerPath: modelTokenizerPath,
  );
}

AqliEdgeModelProbe _failedProbe({
  required String message,
  String modelInspection = '',
}) {
  return AqliEdgeModelProbe(
    ready: false,
    status: 6,
    code: 'AQLI_EDGE_DELEGATE_NOT_READY',
    message: message,
    modelPath: '/tmp/model.litertlm',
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
    modelInspection: modelInspection,
  );
}

bool _containsPermissionError(Object error) {
  return error.toString().toLowerCase().contains('operation not permitted');
}
