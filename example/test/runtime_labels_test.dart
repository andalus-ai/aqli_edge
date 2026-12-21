import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/runtime/runtime_labels.dart';

void main() {
  group('runtime labels', () {
    test('formats startup logs for a linked native runtime', () {
      final lines = runtimeStartupLogLines(
        const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'darwin-arm64',
          buildProfile: 'snapshot',
          libraryPath: '/tmp/libaqli_edge_runtime.dylib',
          headerPath: '/tmp/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
          features: {AqliEdgeFeature.text, AqliEdgeFeature.textToSpeech},
          runtimeExportsVerified: true,
          runtimeExportSymbolCount: 18,
          macosDeploymentTarget: '14.0',
          litertRuntimeLinked: true,
          onnxRuntimeLinked: true,
          invalidNativeLibraries: [
            AqliEdgeInvalidNativeLibrary(
              label: 'LiteRT',
              path: '/tmp/libtensorflowlite_c.dylib',
              kind: 'HTML document text',
            ),
          ],
          optionalInvalidNativeLibraries: [
            AqliEdgeInvalidNativeLibrary(
              label: 'ONNX',
              path: '/tmp/libonnxruntime.dylib',
              kind: 'placeholder',
            ),
          ],
          ffiModelCache: AqliEdgeNativeModelCacheInfo(
            hasOpenModel: true,
            format: 'litert',
            modelPath: '/tmp/models/gemma-4-E2B-it.litertlm',
            openCount: 1,
            cacheHitCount: 2,
          ),
        ),
        const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: false,
            message: 'linked',
          ),
          AqliEdgeNativeDelegate(
            name: 'aqli-onnx-native',
            kind: 'onnx',
            format: 'onnx',
            linked: true,
            runnable: true,
            message: 'runnable',
          ),
        ],
      );

      expect(lines, contains('Runtime loaded: aqli_edge_native 0.1.0'));
      expect(
        lines,
        contains(
          'Runtime origin: aqli-builder-native-c; '
          'relationship=generated-by-aqli-builder; usesCli=false',
        ),
      );
      expect(lines, contains('Runtime exports: 18 symbols verified'));
      expect(lines, contains('macOS native deployment target: 14.0'));
      expect(
        lines,
        contains('Native runtime links: LiteRT linked, ONNX linked'),
      );
      expect(
        lines,
        contains(
          'Native operation features: text enabled, tts enabled, stt missing, '
          'vision missing, image segmentation missing',
        ),
      );
      expect(
        lines,
        contains(
          'Invalid native libraries ignored: '
          'LiteRT libtensorflowlite_c.dylib (HTML document text)',
        ),
      );
      expect(
        lines,
        contains(
          'Optional invalid native libraries ignored: '
          'ONNX libonnxruntime.dylib (placeholder)',
        ),
      );
      expect(
        lines,
        contains(
          'Model sidecars: tokenizer.json, tokenizer_config.json, '
          'special_tokens_map.json, generation_config.json, config.json',
        ),
      );
      expect(
        lines,
        contains(
          'Direct FFI cache: open litert gemma-4-E2B-it.litertlm '
          '(opens 1, hits 2, releases 0)',
        ),
      );
      expect(
        lines,
        contains('Native delegates: litert:linked/not runnable, onnx:runnable'),
      );
      expect(
        lines,
        contains(
          'Native capability summary: 1 ready; 9 blocked; ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,litert/vision,'
          'litert/image-segmentation,onnx/text,onnx/stt,onnx/vision,'
          'onnx/image-segmentation (10 total)',
        ),
      );
      expect(
        lines,
        contains(
          'Native capability next: litert/text: Replace invalid LiteRT '
          'native library libtensorflowlite_c.dylib, then rerun '
          './scripts/run-build-mobile.sh',
        ),
      );
      expect(
        lines,
        anyElement(
          startsWith(
            'Native capability litert/text: blocked: Replace invalid LiteRT '
            'native library libtensorflowlite_c.dylib',
          ),
        ),
      );
      expect(
        lines,
        anyElement(
          startsWith('Native capability onnx/tts: ready: ONNX supported'),
        ),
      );
    });

    test('makes empty delegate reports explicit', () {
      final lines = runtimeStartupLogLines(
        const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'android',
          buildProfile: 'snapshot',
          libraryPath: '',
          headerPath: '',
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
        ),
        const [],
      );

      expect(lines, contains('Native delegates: none reported'));
      expect(
        lines,
        contains('Direct FFI cache: idle (opens 0, hits 0, releases 0)'),
      );
      expect(
        lines,
        contains(
          'Native capability summary: 0 ready; 10 blocked; '
          'blocked=litert/text,litert/tts,litert/stt,litert/vision,'
          'litert/image-segmentation,onnx/text,onnx/tts,onnx/stt,'
          'onnx/vision,onnx/image-segmentation (10 total)',
        ),
      );
      expect(
        lines,
        contains(
          'Native capability next: litert/text: Rebuild mobile runtime; '
          'LiteRT delegate was not reported',
        ),
      );
      expect(
        lines,
        anyElement(
          startsWith(
            'Native capability litert/text: blocked: LiteRT native '
            'delegate was not reported',
          ),
        ),
      );
    });
  });
}
