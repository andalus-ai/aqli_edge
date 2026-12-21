import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/runtime/native_smoke.dart';

void main() {
  group('native smoke logs', () {
    test('formats panel summary states', () {
      expect(
        nativeSmokePanelSummary(running: true, smoke: null),
        'Running native smoke test',
      );
      expect(
        nativeSmokePanelSummary(running: false, smoke: null),
        'Not run yet',
      );
      expect(
        nativeSmokePanelSummary(
          running: false,
          smoke: null,
          error: 'Wait for the native runtime to load',
        ),
        'Blocked: Wait for the native runtime to load',
      );
      expect(
        nativeSmokePanelNextStep(
          smoke: null,
          error: 'Wait for the native runtime to load',
        ),
        'Resolve the blocked action, then rerun native smoke test',
      );
      expect(
        nativeSmokeDiagnosticsExportText(running: false, smoke: null),
        'summary: Not run yet\n'
        'status: not-run\n'
        'next: Run native smoke test',
      );
      expect(nativeSmokeStatus(running: false, smoke: null), 'not-run');
      expect(nativeSmokeStatusLabel(running: false, smoke: null), 'not run');
      expect(
        nativeSmokeDiagnosticsExportText(
          running: false,
          smoke: null,
          error: 'Wait for the native runtime to load',
        ),
        'summary: Blocked: Wait for the native runtime to load\n'
        'status: blocked\n'
        'next: Resolve the blocked action, then rerun native smoke test',
      );
      expect(
        nativeSmokeStatus(
          running: false,
          smoke: null,
          error: 'Wait for the native runtime to load',
        ),
        'blocked',
      );
      expect(
        nativeSmokeStatusLabel(
          running: false,
          smoke: null,
          error: 'Wait for the native runtime to load',
        ),
        'blocked',
      );
      expect(nativeSmokeStatus(running: true, smoke: null), 'running');
      expect(nativeSmokeStatusLabel(running: true, smoke: null), 'running');
    });

    test('describes memory bridge smoke target', () {
      final smoke = AqliEdgeNativeSmokeTestResult(
        health: _health(),
        request: const AqliEdgeTextRequest(prompt: 'hello'),
        runRequested: true,
      );

      expect(nativeSmokeStatusMessage(smoke), nativeSmokeNeedsAttentionMessage);
      expect(
        nativeSmokeStatus(running: false, smoke: smoke),
        'needs-attention',
      );
      expect(
        nativeSmokeStatusLabel(running: false, smoke: smoke),
        'needs attention',
      );
      expect(nativeSmokePanelTarget(smoke), 'litert/text memory bridge');
      expect(
        nativeSmokeLogLines(smoke),
        contains('Native smoke target: litert/text memory bridge'),
      );
      expect(nativeSmokeLogLines(smoke), contains('Native smoke run: skipped'));
    });

    test('describes file-backed smoke target and successful run', () {
      const request = AqliEdgeTextRequest(
        prompt: 'hello',
        modelPath: '/tmp/mobile_actions_q8_ekv1024.litertlm',
      );
      final health = _health();
      final readiness = health.info
          .operationRequestContractFor(request, health.delegates)
          .readinessWithProbe(null);
      final smoke = AqliEdgeNativeSmokeTestResult(
        health: health,
        request: request,
        runRequested: true,
        readiness: readiness,
        run: AqliEdgeNativeRunResult(
          result: const AqliEdgeTextResult(rawText: 'pong'),
          readiness: readiness,
        ),
      );

      expect(nativeSmokeStatusMessage(smoke), nativeSmokePassedMessage);
      expect(
        nativeSmokeLogLines(smoke),
        contains(
          'Native smoke target: litert/text mobile_actions_q8_ekv1024.litertlm',
        ),
      );
      expect(nativeSmokeLogLines(smoke), contains('Native smoke run: pong'));
      expect(
        nativeSmokeDiagnosticsExportText(running: false, smoke: smoke),
        contains('target: litert/text mobile_actions_q8_ekv1024.litertlm'),
      );
      expect(
        nativeSmokeDiagnosticsExportText(running: false, smoke: smoke),
        contains('run: pong'),
      );
      expect(
        nativeSmokeDiagnosticsExportText(running: false, smoke: smoke),
        contains('status: passed'),
      );
      expect(nativeSmokeStatusLabel(running: false, smoke: smoke), 'passed');
    });
  });
}

AqliEdgeNativeRuntimeHealth _health() {
  return const AqliEdgeNativeRuntimeHealth(
    info: AqliEdgeNativeRuntimeInfo(
      runtime: 'aqli_edge_native',
      version: '0.1.0',
      host: 'test',
      buildProfile: 'snapshot',
      libraryPath: '/tmp/libaqli_edge_runtime.dylib',
      headerPath: '/tmp/aqli_edge_runtime.h',
      formats: {AqliEdgeModelFormat.litert},
      features: {AqliEdgeFeature.text},
      compiled: true,
      litertRuntimeLinked: true,
      litertTextGenerationRunnable: true,
    ),
    delegates: [
      AqliEdgeNativeDelegate(
        name: 'aqli-litert-native',
        kind: 'litert',
        format: 'litert',
        linked: true,
        runnable: true,
        message: 'ready',
      ),
    ],
  );
}
