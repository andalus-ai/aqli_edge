import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/runtime/runtime_diagnostics.dart';

void main() {
  group('runtime diagnostics export', () {
    test('uses redacted copy message', () {
      expect(
        runtimeDiagnosticsCopiedMessage,
        'Redacted runtime diagnostics copied',
      );
    });

    test('formats unavailable native runtime state', () {
      final diagnostics = exportRuntimeDiagnostics(
        platformVersion: 'macOS test',
        profile: const AqliEdgeProfile(
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
        ),
        nativeInfo: null,
        nativeHealth: null,
        delegates: const [],
        generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5),
      );

      expect(diagnostics, contains('Aqli Edge runtime diagnostics'));
      expect(diagnostics, contains('generatedAt: 2026-06-02T03:04:05.000Z'));
      expect(diagnostics, contains('platform: macOS test'));
      expect(diagnostics, contains('profileFormats: litert'));
      expect(diagnostics, contains('profileFeatures: text'));
      expect(diagnostics, contains('native: unavailable'));
      expect(diagnostics, contains('health: unavailable'));
      expect(diagnostics, contains('nativeSmoke: none'));
      expect(diagnostics, contains('delegates: none reported'));
    });

    test('exports native health, format contracts, and delegates', () {
      final info = AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'darwin-arm64',
        buildProfile: 'snapshot',
        libraryPath: '/tmp/libaqli_edge_runtime.dylib',
        headerPath: '/tmp/aqli_edge_runtime.h',
        formats: const {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
        features: const {AqliEdgeFeature.text, AqliEdgeFeature.textToSpeech},
        runtimeExportsVerified: true,
        runtimeExportSymbolCount: 18,
        litertRuntimeLinked: true,
        onnxRuntimeLinked: true,
        onnxTextGenerationRunnable: true,
        androidLiteRtRuntimePackaged: true,
        invalidNativeLibraries: const [
          AqliEdgeInvalidNativeLibrary(
            label: 'LiteRT',
            path: '/tmp/libtensorflowlite_c.dylib',
            kind: 'HTML document text',
          ),
        ],
        ffiModelCache: const AqliEdgeNativeModelCacheInfo(
          hasOpenModel: true,
          format: 'litert',
          modelPath: '/tmp/models/gemma-4-E2B-it.litertlm',
          openCount: 1,
          cacheHitCount: 2,
        ),
      );
      final delegates = [
        const AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: false,
          message: 'linked',
        ),
        const AqliEdgeNativeDelegate(
          name: 'aqli-onnx-native',
          kind: 'onnx',
          format: 'onnx',
          linked: true,
          runnable: true,
          message: 'runnable',
        ),
      ];

      final diagnostics = exportRuntimeDiagnostics(
        platformVersion: 'macOS test',
        profile: AqliEdgeProfile.mobileDefault,
        nativeInfo: info,
        nativeHealth: AqliEdgeNativeRuntimeHealth(
          info: info,
          delegates: delegates,
        ),
        delegates: delegates,
        nativeSmokeDiagnostics:
            'summary: Passed: native runtime and model readiness\n'
            'status: passed\n'
            'target: litert/text memory bridge',
        generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5),
      );

      expect(diagnostics, contains('nativeRuntime: aqli_edge_native 0.1.0'));
      expect(
        diagnostics,
        contains('aqliRelationship: generated-by-aqli-builder'),
      );
      expect(diagnostics, contains('executionMode: native-bridge'));
      expect(diagnostics, contains('usesAqliCli: false'));
      expect(diagnostics, contains('contract: native bridge ready'));
      expect(diagnostics, contains('exports: 18 symbols verified'));
      expect(
        diagnostics,
        contains(
          'runtimeLinks: LiteRT linked, text not runnable; ONNX linked, text runnable',
        ),
      );
      expect(
        diagnostics,
        contains(
          'invalidNativeLibraries: LiteRT libtensorflowlite_c.dylib (HTML document text)',
        ),
      );
      expect(
        diagnostics,
        contains(
          'directFfiCache: open litert gemma-4-E2B-it.litertlm '
          '(opens 1, hits 2, releases 0)',
        ),
      );
      expect(diagnostics, contains('health: Ready: native text runtime'));
      expect(
        diagnostics,
        contains(
          'format.litert: blocked: Replace invalid LiteRT native library libtensorflowlite_c.dylib',
        ),
      );
      expect(
        diagnostics,
        contains(
          'format.onnx: ONNX supported, runtime linked, delegate runnable, native text runnable',
        ),
      );
      expect(
        diagnostics,
        contains(
          'capabilities: 2 ready; 8 blocked; ready=onnx/text,onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,litert/vision,'
          'litert/image-segmentation,onnx/stt,onnx/vision,'
          'onnx/image-segmentation (10 total)',
        ),
      );
      expect(
        diagnostics,
        contains(
          'capabilityNext: litert/text: Replace invalid LiteRT native library '
          'libtensorflowlite_c.dylib, then rerun ./scripts/run-build-mobile.sh',
        ),
      );
      expect(
        diagnostics,
        contains(
          'capability.litert.text: blocked: Replace invalid LiteRT native '
          'library libtensorflowlite_c.dylib',
        ),
      );
      expect(
        diagnostics,
        contains('capability.onnx.tts: ready: ONNX supported'),
      );
      expect(
        diagnostics,
        contains(
          'delegate.litert: aqli-litert-native; format=litert, state=linked/not runnable, message=linked',
        ),
      );
      expect(
        diagnostics,
        contains(
          'nativeSmoke:\n'
          '  summary: Passed: native runtime and model readiness\n'
          '  status: passed\n'
          '  target: litert/text memory bridge',
        ),
      );
      expect(
        diagnostics,
        contains(
          'delegate.onnx: aqli-onnx-native; format=onnx, state=runnable, message=runnable',
        ),
      );
    });
  });
}
