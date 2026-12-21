import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/native_operation_plan_preparation.dart';
import 'package:aqli_edge_example/src/runtime/native_operation_requests.dart';

void main() {
  group('prepareNativeOperationPlan', () {
    test(
      'builds a request plan after preparing mode-specific inputs',
      () async {
        TtsOutputMode? requestedOutputMode;

        final preparation = await prepareNativeOperationPlan(
          snapshot: _snapshot(
            RunMode.tts,
            selectedFormat: AqliEdgeModelFormat.onnx,
            ttsOutputMode: TtsOutputMode.save,
          ),
          modelPath: '/tmp/voice.onnx',
          resolvePrompt: () => 'speak this',
          initialInputPath: null,
          resolveTtsOutputPath: (mode) {
            requestedOutputMode = mode;
            return '/tmp/voice.wav';
          },
          prepareSttInputPath: () => '/tmp/audio.wav',
          prepareVisionInputPath: () => '/tmp/frame.png',
        );

        final request = preparation.operation?.request;

        expect(preparation.ready, isTrue);
        expect(requestedOutputMode, TtsOutputMode.save);
        expect(request?.mode, 'tts');
        expect(request?.format, AqliEdgeModelFormat.onnx);
        expect(request?.prompt, 'speak this');
        expect(request?.modelPath, '/tmp/voice.onnx');
        expect(request?.outputPath, '/tmp/voice.wav');
        expect(request?.inputPath, isNull);
      },
    );

    test(
      'keeps prompt resolution behind cancellable input preparation',
      () async {
        var promptResolved = false;

        final preparation = await prepareNativeOperationPlan(
          snapshot: _snapshot(RunMode.stt),
          modelPath: '/tmp/stt.litertlm',
          resolvePrompt: () {
            promptResolved = true;
            return 'ignored';
          },
          initialInputPath: null,
          resolveTtsOutputPath: (_) => '/tmp/voice.wav',
          prepareSttInputPath: () => null,
          prepareVisionInputPath: () => '/tmp/frame.png',
          sttCancelledLogLine: 'No audio selected',
        );

        expect(preparation.cancelled, isTrue);
        expect(preparation.ready, isFalse);
        expect(preparation.operation, isNull);
        expect(preparation.logLine, 'No audio selected');
        expect(promptResolved, isFalse);
      },
    );

    test('marks stale if the owner changes while prompt resolves', () async {
      var shouldContinue = true;

      final preparation = await prepareNativeOperationPlan(
        snapshot: _snapshot(RunMode.text),
        modelPath: '/tmp/model.litertlm',
        resolvePrompt: () async {
          shouldContinue = false;
          return 'late prompt';
        },
        initialInputPath: null,
        resolveTtsOutputPath: (_) => '/tmp/voice.wav',
        prepareSttInputPath: () => '/tmp/audio.wav',
        prepareVisionInputPath: () => '/tmp/frame.png',
        shouldContinue: () => shouldContinue,
      );

      expect(preparation.stale, isTrue);
      expect(preparation.ready, isFalse);
      expect(preparation.operation, isNull);
    });
  });
}

RunRequestSnapshot _snapshot(
  RunMode runMode, {
  AqliEdgeModelFormat selectedFormat = AqliEdgeModelFormat.litert,
  TtsOutputMode ttsOutputMode = TtsOutputMode.play,
}) {
  return RunRequestSnapshot(
    runMode: runMode,
    selectedFormat: selectedFormat,
    ttsOutputMode: ttsOutputMode,
    voice: 'en female',
    maxGeneratedTokens: 4,
  );
}
