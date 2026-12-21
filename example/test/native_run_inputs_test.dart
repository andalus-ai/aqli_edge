import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/native_operation_requests.dart';
import 'package:aqli_edge_example/src/runtime/native_run_inputs.dart';

void main() {
  group('prepareNativeRunInputs', () {
    test('keeps text requests ready without media work', () async {
      final inputs = await _prepare(_snapshot(RunMode.text));

      expect(inputs.ready, isTrue);
      expect(inputs.inputPath, isNull);
      expect(inputs.outputPath, isNull);
      expect(inputs.logLine, isNull);
    });

    test('resolves TTS output path using the snapshot output mode', () async {
      TtsOutputMode? requestedMode;

      final inputs = await _prepare(
        _snapshot(RunMode.tts, ttsOutputMode: TtsOutputMode.save),
        resolveTtsOutputPath: (mode) {
          requestedMode = mode;
          return '/tmp/voice.wav';
        },
      );

      expect(requestedMode, TtsOutputMode.save);
      expect(inputs.ready, isTrue);
      expect(inputs.inputPath, isNull);
      expect(inputs.outputPath, '/tmp/voice.wav');
    });

    test('reports TTS cancellation with the configured log line', () async {
      final inputs = await _prepare(
        _snapshot(RunMode.tts),
        resolveTtsOutputPath: (_) => null,
        ttsCancelledLogLine: 'No TTS output',
      );

      expect(inputs.cancelled, isTrue);
      expect(inputs.logLine, 'No TTS output');
    });

    test('prepares STT audio and preserves the stale guard', () async {
      final ready = await _prepare(
        _snapshot(RunMode.stt),
        initialInputPath: '/tmp/original.wav',
        prepareSttInputPath: () => '/tmp/imported.wav',
      );

      expect(ready.ready, isTrue);
      expect(ready.inputPath, '/tmp/imported.wav');

      final stale = await _prepare(
        _snapshot(RunMode.stt),
        prepareSttInputPath: () => '/tmp/imported.wav',
        shouldContinue: () => false,
      );

      expect(stale.stale, isTrue);
      expect(stale.inputPath, isNull);
      expect(stale.logLine, isNull);
    });

    test('prepares Vision images and reports cancellation', () async {
      final ready = await _prepare(
        _snapshot(RunMode.vision),
        prepareVisionInputPath: () => '/tmp/frame.png',
      );

      expect(ready.ready, isTrue);
      expect(ready.inputPath, '/tmp/frame.png');

      final cancelled = await _prepare(
        _snapshot(RunMode.vision),
        prepareVisionInputPath: () => null,
        visionCancelledLogLine: 'No image selected',
      );

      expect(cancelled.cancelled, isTrue);
      expect(cancelled.logLine, 'No image selected');
    });
  });

  group('nativeRunInputFailureMessage', () {
    test('formats mode-specific run input failures', () {
      expect(
        nativeRunInputFailureMessage(
          runMode: RunMode.stt,
          message: 'permission denied',
        ),
        'STT audio is not usable: permission denied',
      );
      expect(
        nativeRunInputFailureMessage(
          runMode: RunMode.vision,
          message: 'permission denied',
        ),
        'Vision image is not usable: permission denied',
      );
      expect(
        nativeRunInputFailureMessage(
          runMode: RunMode.tts,
          message: 'directory missing',
        ),
        'TTS output is not usable: directory missing',
      );
    });
  });
}

Future<NativeRunInputPreparation> _prepare(
  RunRequestSnapshot snapshot, {
  String? initialInputPath,
  String? Function(TtsOutputMode outputMode)? resolveTtsOutputPath,
  String? Function()? prepareSttInputPath,
  String? Function()? prepareVisionInputPath,
  bool Function()? shouldContinue,
  String ttsCancelledLogLine = 'TTS output selection cancelled',
  String sttCancelledLogLine = 'STT audio selection cancelled',
  String visionCancelledLogLine = 'Vision image selection cancelled',
}) {
  return prepareNativeRunInputs(
    snapshot: snapshot,
    initialInputPath: initialInputPath,
    resolveTtsOutputPath: resolveTtsOutputPath ?? (_) => '/tmp/voice.wav',
    prepareSttInputPath: prepareSttInputPath ?? () => '/tmp/audio.wav',
    prepareVisionInputPath: prepareVisionInputPath ?? () => '/tmp/frame.png',
    shouldContinue: shouldContinue,
    ttsCancelledLogLine: ttsCancelledLogLine,
    sttCancelledLogLine: sttCancelledLogLine,
    visionCancelledLogLine: visionCancelledLogLine,
  );
}

RunRequestSnapshot _snapshot(
  RunMode runMode, {
  TtsOutputMode ttsOutputMode = TtsOutputMode.play,
}) {
  return RunRequestSnapshot(
    runMode: runMode,
    selectedFormat: AqliEdgeModelFormat.litert,
    ttsOutputMode: ttsOutputMode,
    voice: 'en female',
    maxGeneratedTokens: 4,
  );
}
