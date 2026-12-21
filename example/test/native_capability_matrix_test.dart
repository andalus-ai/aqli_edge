import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/runtime/native_capability_matrix.dart';

void main() {
  group('native capability matrix', () {
    test('builds format and operation rows from runtime contracts', () {
      final entries = nativeCapabilityMatrixEntries(
        const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'darwin-arm64',
          buildProfile: 'snapshot',
          libraryPath: '/tmp/libaqli_edge_runtime.dylib',
          headerPath: '/tmp/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
          features: {
            AqliEdgeFeature.text,
            AqliEdgeFeature.textToSpeech,
            AqliEdgeFeature.vision,
            AqliEdgeFeature.imageSegmentation,
          },
          litertRuntimeLinked: true,
          onnxRuntimeLinked: true,
          onnxTextGenerationRunnable: true,
          androidLiteRtRuntimePackaged: true,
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

      expect(entries, hasLength(10));
      final summary = nativeCapabilityMatrixSummary(entries);
      expect(summary.total, 10);
      expect(summary.ready, 4);
      expect(summary.blocked, 6);
      expect(summary.readyKeys, [
        'onnx/text',
        'onnx/tts',
        'onnx/vision',
        'onnx/image-segmentation',
      ]);
      expect(summary.blockedKeys, [
        'litert/text',
        'litert/tts',
        'litert/stt',
        'litert/vision',
        'litert/image-segmentation',
        'onnx/stt',
      ]);
      expect(
        summary.label,
        '4 ready; 6 blocked; '
        'ready=onnx/text,onnx/tts,onnx/vision,onnx/image-segmentation; '
        'blocked=litert/text,litert/tts,litert/stt,litert/vision,'
        'litert/image-segmentation,onnx/stt (10 total)',
      );
      expect(summary.firstBlockedKey, 'litert/text');
      expect(
        summary.firstBlockedNextStep,
        'Probe a model; adapter diagnostics will show the remaining LiteRT '
        'work',
      );
      expect(
        summary.nextStepLabel,
        'litert/text: Probe a model; adapter diagnostics will show the '
        'remaining LiteRT work',
      );

      final litertText = entries.firstWhere(
        (entry) => entry.key == 'litert/text',
      );
      expect(litertText.status, 'blocked');
      expect(
        litertText.summary,
        'blocked: Native LiteRT text generation is not runnable yet',
      );
      expect(litertText.details, contains('delegate=linked/not runnable'));
      expect(litertText.details, contains('android=packaged'));
      expect(
        litertText.panelValue,
        contains(
          'Probe a model; adapter diagnostics will show the remaining LiteRT '
          'work',
        ),
      );

      final onnxTts = entries.firstWhere((entry) => entry.key == 'onnx/tts');
      expect(onnxTts.status, 'ready');
      expect(onnxTts.summary, contains('ready: ONNX supported'));
      expect(onnxTts.details, contains('feature=ready'));

      final litertVision = entries.firstWhere(
        (entry) => entry.key == 'litert/vision',
      );
      expect(litertVision.status, 'blocked');
      expect(
        litertVision.summary,
        'blocked: Native LiteRT vision adapter is not runnable yet',
      );

      final onnxVision = entries.firstWhere(
        (entry) => entry.key == 'onnx/vision',
      );
      expect(onnxVision.status, 'ready');
      expect(onnxVision.summary, contains('vision feature enabled'));

      final onnxImageSegmentation = entries.firstWhere(
        (entry) => entry.key == 'onnx/image-segmentation',
      );
      expect(onnxImageSegmentation.status, 'ready');
      expect(
        onnxImageSegmentation.summary,
        contains('image segmentation feature enabled'),
      );

      final onnxStt = entries.firstWhere((entry) => entry.key == 'onnx/stt');
      expect(onnxStt.status, 'blocked');
      expect(
        onnxStt.summary,
        'blocked: Feature speech-to-text is not enabled in this mobile '
        'runtime profile',
      );
    });

    test('formats log and diagnostic lines', () {
      const info = AqliEdgeNativeRuntimeInfo(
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
      );
      const delegates = [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'ready',
        ),
      ];

      expect(
        nativeCapabilityMatrixLogLines(info, delegates),
        contains(
          'Native capability summary: 1 ready; 9 blocked; '
          'ready=litert/text; '
          'blocked=litert/tts,litert/stt,litert/vision,'
          'litert/image-segmentation,onnx/text,onnx/tts,onnx/stt,'
          'onnx/vision,onnx/image-segmentation (10 total)',
        ),
      );
      expect(
        nativeCapabilityMatrixLogLines(info, delegates),
        contains(
          'Native capability next: litert/tts: Run the mobile builder with '
          'tts enabled',
        ),
      );
      expect(
        nativeCapabilityMatrixLogLines(info, delegates),
        anyElement(
          startsWith('Native capability litert/text: ready: LiteRT supported'),
        ),
      );
      expect(
        nativeCapabilityMatrixDiagnosticLines(info, delegates),
        contains(
          'capabilities: 1 ready; 9 blocked; ready=litert/text; '
          'blocked=litert/tts,litert/stt,litert/vision,'
          'litert/image-segmentation,onnx/text,onnx/tts,onnx/stt,'
          'onnx/vision,onnx/image-segmentation (10 total)',
        ),
      );
      expect(
        nativeCapabilityMatrixDiagnosticLines(info, delegates),
        contains(
          'capabilityNext: litert/tts: Run the mobile builder with tts enabled',
        ),
      );
      expect(
        nativeCapabilityMatrixDiagnosticLines(info, delegates),
        anyElement(
          startsWith('capability.litert.text: ready: LiteRT supported'),
        ),
      );
    });
  });
}
