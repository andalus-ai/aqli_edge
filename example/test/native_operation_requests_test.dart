import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/native_operation_requests.dart';

void main() {
  group('NativeOperationRequestPlan', () {
    test('builds text operation requests from the snapshot', () {
      final snapshot = _snapshot(RunMode.text, maxGeneratedTokens: 99);
      final plan = NativeOperationRequestPlan(
        snapshot: snapshot,
        prompt: 'hello',
        modelPath: '/tmp/model.litertlm',
      );

      final request = plan.request;

      expect(request, isA<AqliEdgeOperationRequest>());
      expect(request, isNot(isA<AqliEdgeTextRequest>()));
      expect(request.prompt, 'hello');
      expect(request.modelPath, '/tmp/model.litertlm');
      expect(request.mode, 'text');
      expect(request.inputPath, isNull);
      expect(request.outputPath, isNull);
      expect(request.maxGeneratedTokens, maximumGeneratedTokens);
      expect(
        plan.requestLogLine,
        'Running text request format=litert model=/tmp/model.litertlm',
      );
      expect(
        plan.bridgeInvocationLog,
        'Using Aqli Edge native bridge through Flutter plugin (maxTokens=32)',
      );
    });

    test('preserves output path and swaps retry input path only', () {
      final snapshot = _snapshot(RunMode.vision, maxGeneratedTokens: 4);
      final plan = NativeOperationRequestPlan(
        snapshot: snapshot,
        prompt: 'describe',
        modelPath: '/tmp/vision.litertlm',
        inputPath: '/tmp/original.png',
        outputPath: '/tmp/unused.out',
      );

      final retryPlan = plan.withInputPath('/tmp/imported.png');

      expect(plan.inputPath, '/tmp/original.png');
      expect(retryPlan.prompt, plan.prompt);
      expect(retryPlan.modelPath, plan.modelPath);
      expect(retryPlan.outputPath, '/tmp/unused.out');
      expect(retryPlan.inputPath, '/tmp/imported.png');
      expect(retryPlan.request.inputPath, '/tmp/imported.png');
      expect(
        retryPlan.request.nativePrompt,
        'image: /tmp/imported.png\nprompt: describe',
      );
      expect(retryPlan.request.maxGeneratedTokens, 4);
    });

    test('keeps TTS voice and output path in operation request', () {
      final plan = NativeOperationRequestPlan(
        snapshot: _snapshot(
          RunMode.tts,
          selectedFormat: AqliEdgeModelFormat.onnx,
        ),
        prompt: 'speak',
        modelPath: '/tmp/tts.onnx',
        outputPath: '/tmp/voice.wav',
      );

      final request = plan.request;

      expect(request.mode, 'tts');
      expect(request.voice, 'en female');
      expect(request.outputPath, '/tmp/voice.wav');
      expect(request.maxGeneratedTokens, isNull);
      expect(
        plan.bridgeInvocationLog,
        'Using Aqli Edge native bridge through Flutter plugin (maxTokens=0)',
      );
    });
  });
}

RunRequestSnapshot _snapshot(
  RunMode runMode, {
  AqliEdgeModelFormat selectedFormat = AqliEdgeModelFormat.litert,
  int maxGeneratedTokens = 4,
}) {
  return RunRequestSnapshot(
    runMode: runMode,
    selectedFormat: selectedFormat,
    ttsOutputMode: TtsOutputMode.play,
    voice: ' en female ',
    maxGeneratedTokens: maxGeneratedTokens,
  );
}
