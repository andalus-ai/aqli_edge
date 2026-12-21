import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/native_run_diagnostics.dart';
import 'package:aqli_edge_example/src/runtime/run_readiness.dart';
import 'package:aqli_edge_example/src/services/chat_diagnostics.dart';
import 'package:aqli_edge_example/src/services/stt_audio_files.dart';
import 'package:aqli_edge_example/src/services/vision_image_files.dart';

void main() {
  group('chat diagnostics export', () {
    test('uses redacted copy message', () {
      expect(chatDiagnosticsCopiedMessage, 'Redacted chat diagnostics copied');
    });

    test(
      'formats run controls, readiness, STT state, and native diagnostics',
      () {
        final diagnostics = exportChatDiagnostics(
          runMode: RunMode.stt,
          ttsOutputMode: TtsOutputMode.save,
          maxGeneratedTokens: 16,
          prompt: 'Transcribe this audio',
          voice: 'en female',
          sttAudioPathState: const SttAudioPathState(
            path: '/tmp/audio.wav',
            status: 'Ready',
            blockReason: null,
            fileSizeBytes: 4096,
            readyInAppSandbox: true,
            willImportForNative: false,
          ),
          visionImagePathState: const VisionImagePathState(
            path: '/tmp/cup.png',
            status: 'Ready',
            blockReason: null,
            fileSizeBytes: 2048,
            readyInAppSandbox: true,
            willImportForNative: false,
          ),
          runReadiness: const RunReadinessState(
            blockReason: null,
            summary: 'Ready',
            willCheckModelBeforeRun: true,
          ),
          running: false,
          pickingSttAudio: false,
          pickingVisionImage: false,
          messageCount: 2,
          runDiagnostics: const NativeRunDiagnostics(
            promptSeed: '9/16 tokens',
            inputPath: '/tmp/audio.wav',
            inputPrompt: 'transcribe this',
            inputStatus: 'audio, readable, 4.0 KiB',
            inputRecovery: 'Recovered native input is readable after retry',
            generated: '4/6 tokens',
            candidates: [
              NativeTokenCandidate(
                tokenId: 1018,
                text: 'Indonesia',
                logit: 27.5,
              ),
            ],
            tokenizer: 'ready',
          ),
          generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5),
        );

        expect(diagnostics, contains('Aqli Edge chat diagnostics'));
        expect(diagnostics, contains('generatedAt: 2026-06-02T03:04:05.000Z'));
        expect(diagnostics, contains('runMode: STT'));
        expect(diagnostics, contains('runInput: Audio: Ready'));
        expect(diagnostics, contains('ttsOutputMode: Save'));
        expect(diagnostics, contains('maxGeneratedTokens: 16'));
        expect(diagnostics, contains('promptChars: 21'));
        expect(diagnostics, contains('prompt: Transcribe this audio'));
        expect(diagnostics, contains('voice: en female'));
        expect(diagnostics, contains('sttAudioPath: /tmp/audio.wav'));
        expect(diagnostics, contains('sttAudioBytes: 4096'));
        expect(diagnostics, contains('sttAudioReadyInSandbox: true'));
        expect(diagnostics, contains('visionImagePath: /tmp/cup.png'));
        expect(diagnostics, contains('visionImageBytes: 2048'));
        expect(diagnostics, contains('visionImageReadyInSandbox: true'));
        expect(diagnostics, contains('runCanRun: true'));
        expect(diagnostics, contains('willCheckModelBeforeRun: true'));
        expect(diagnostics, contains('messageCount: 2'));
        expect(diagnostics, contains('lastNativeRun:'));
        expect(diagnostics, contains('  promptSeed: 9/16 tokens'));
        expect(diagnostics, contains('  inputPath: /tmp/audio.wav'));
        expect(diagnostics, contains('  inputPrompt: transcribe this'));
        expect(
          diagnostics,
          contains('  inputStatus: audio, readable, 4.0 KiB'),
        );
        expect(
          diagnostics,
          contains(
            '  inputRecovery: Recovered native input is readable after retry',
          ),
        );
        expect(diagnostics, contains('  nextTokens: 1018 "Indonesia"@27.50'));
        expect(diagnostics, contains('  tokenizer: ready'));
      },
    );

    test('captures blocked run state and missing native diagnostics', () {
      final diagnostics = exportChatDiagnostics(
        runMode: RunMode.text,
        ttsOutputMode: TtsOutputMode.play,
        maxGeneratedTokens: 4,
        prompt: '',
        voice: '',
        sttAudioPathState: const SttAudioPathState(
          path: '',
          status: 'Not required',
          blockReason: null,
        ),
        visionImagePathState: const VisionImagePathState(
          path: '',
          status: 'No image selected',
          blockReason: 'Choose an image file',
        ),
        runReadiness: const RunReadinessState(
          blockReason: 'Apply model path changes before running',
          summary: 'Apply model path changes before running',
          willCheckModelBeforeRun: false,
        ),
        running: true,
        pickingSttAudio: true,
        pickingVisionImage: true,
        messageCount: 0,
        generatedAt: DateTime.utc(2026, 6, 2, 3),
      );

      expect(diagnostics, contains('prompt: none'));
      expect(diagnostics, contains('runInput: Prompt empty'));
      expect(diagnostics, contains('voice: none'));
      expect(diagnostics, contains('running: true'));
      expect(diagnostics, contains('pickingSttAudio: true'));
      expect(diagnostics, contains('pickingVisionImage: true'));
      expect(
        diagnostics,
        contains('visionImageBlockReason: Choose an image file'),
      );
      expect(diagnostics, contains('runCanRun: false'));
      expect(
        diagnostics,
        contains('runBlockReason: Apply model path changes before running'),
      );
      expect(diagnostics, contains('lastNativeRun:\n  none'));
    });
  });
}
