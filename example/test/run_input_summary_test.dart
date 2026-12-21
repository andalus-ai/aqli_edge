import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/run_input_summary.dart';
import 'package:aqli_edge_example/src/services/stt_audio_files.dart';
import 'package:aqli_edge_example/src/services/vision_image_files.dart';

void main() {
  group('runInputSummary', () {
    test('summarizes text prompts', () {
      expect(
        _summary(runMode: RunMode.text, prompt: 'hello'),
        'Prompt ready: 5 chars',
      );
      expect(_summary(runMode: RunMode.text, prompt: ' '), 'Prompt empty');
      expect(
        _summary(runMode: RunMode.text, prompt: 'a'),
        'Prompt ready: 1 char',
      );
    });

    test('summarizes TTS prompt, voice, and output mode', () {
      expect(
        _summary(
          runMode: RunMode.tts,
          ttsOutputMode: TtsOutputMode.save,
          prompt: 'speak now',
          voice: 'en female',
        ),
        'Prompt ready: 9 chars; voice: en female; output: Save',
      );
      expect(
        _summary(runMode: RunMode.tts, prompt: 'speak now', voice: ''),
        'Prompt ready: 9 chars; voice: none; output: Play',
      );
    });

    test('summarizes STT audio state', () {
      expect(
        _summary(
          runMode: RunMode.stt,
          sttAudioPathState: const SttAudioPathState(
            path: '/tmp/audio.wav',
            status: 'Ready: audio.wav (4.0 KB)',
            blockReason: null,
          ),
        ),
        'Audio: Ready: audio.wav (4.0 KB)',
      );
      expect(
        _summary(
          runMode: RunMode.stt,
          sttAudioPathState: const SttAudioPathState(
            path: '',
            status: 'No audio file selected',
            blockReason: 'Choose an audio file',
          ),
        ),
        'Audio: No audio file selected; Choose an audio file',
      );
    });

    test('summarizes STT native access state', () {
      expect(
        _summary(
          runMode: RunMode.stt,
          sttAudioPathState: const SttAudioPathState(
            path: '/tmp/external.wav',
            status: 'Ready: external.wav (2 B). Will import before native STT',
            blockReason: null,
            willImportForNative: true,
          ),
        ),
        'Audio: Ready: external.wav (2 B). Will import before native STT; native: will import',
      );
      expect(
        _summary(
          runMode: RunMode.stt,
          sttAudioPathState: const SttAudioPathState(
            path: '/app/stt/clip.wav',
            status: 'Ready in app sandbox: clip.wav (3 B)',
            blockReason: null,
            readyInAppSandbox: true,
          ),
        ),
        'Audio: Ready in app sandbox: clip.wav (3 B); native: sandboxed',
      );
    });

    test('summarizes Vision image state and prompt', () {
      expect(
        _summary(
          runMode: RunMode.vision,
          prompt: 'describe',
          visionImagePathState: const VisionImagePathState(
            path: '/tmp/frame.png',
            status: 'Ready: frame.png (2.0 KB)',
            blockReason: null,
          ),
        ),
        'Image: Ready: frame.png (2.0 KB); Prompt ready: 8 chars',
      );
      expect(
        _summary(
          runMode: RunMode.vision,
          prompt: '',
          visionImagePathState: const VisionImagePathState(
            path: '',
            status: 'No image selected',
            blockReason: 'Choose an image file',
          ),
        ),
        'Image: No image selected; Choose an image file; Prompt empty',
      );
    });

    test('summarizes Vision native access state', () {
      expect(
        _summary(
          runMode: RunMode.vision,
          prompt: 'describe',
          visionImagePathState: const VisionImagePathState(
            path: '/tmp/external.png',
            status:
                'Ready: external.png (2 B). Will import before native Vision',
            blockReason: null,
            willImportForNative: true,
          ),
        ),
        'Image: Ready: external.png (2 B). Will import before native Vision; native: will import; Prompt ready: 8 chars',
      );
      expect(
        _summary(
          runMode: RunMode.vision,
          prompt: 'describe',
          visionImagePathState: const VisionImagePathState(
            path: '/app/vision/frame.png',
            status: 'Ready in app sandbox: frame.png (3 B)',
            blockReason: null,
            readyInAppSandbox: true,
          ),
        ),
        'Image: Ready in app sandbox: frame.png (3 B); native: sandboxed; Prompt ready: 8 chars',
      );
    });
  });
}

String _summary({
  required RunMode runMode,
  TtsOutputMode ttsOutputMode = TtsOutputMode.play,
  String prompt = '',
  String voice = '',
  SttAudioPathState sttAudioPathState = const SttAudioPathState(
    path: '',
    status: 'Not required',
    blockReason: null,
  ),
  VisionImagePathState visionImagePathState = const VisionImagePathState(
    path: '',
    status: 'Not required',
    blockReason: null,
  ),
}) {
  return runInputSummary(
    runMode: runMode,
    ttsOutputMode: ttsOutputMode,
    prompt: prompt,
    voice: voice,
    sttAudioPathState: sttAudioPathState,
    visionImagePathState: visionImagePathState,
  );
}
