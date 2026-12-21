import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/run_results.dart';
import 'package:aqli_edge_example/src/services/stt_audio_files.dart';
import 'package:aqli_edge_example/src/services/vision_image_files.dart';
import 'package:aqli_edge_example/src/widgets/chat_mode_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('clamps text generation slider and reports changes', (
    tester,
  ) async {
    final voiceController = testTextController();
    final sttAudioPathController = testTextController();
    final visionImagePathController = testTextController();
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.text,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 99,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          onRunModeChanged: events.add,
          onTtsOutputModeChanged: events.add,
          onMaxGeneratedTokensChanged: (value) => events.add('change:$value'),
          onMaxGeneratedTokensChangeEnd: (value) => events.add('end:$value'),
          onPickSttAudio: () => events.add('pick-stt-audio'),
          onClearSttAudio: () => events.add('clear-stt-audio'),
          onPickVisionImage: () => events.add('pick-vision-image'),
          onClearVisionImage: () => events.add('clear-vision-image'),
          onCleanTtsAudioOutputs: () => events.add('clean-tts-audio-cache'),
        ),
      ),
    );

    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.min, minimumGeneratedTokens.toDouble());
    expect(slider.max, maximumGeneratedTokens.toDouble());
    expect(slider.value, maximumGeneratedTokens.toDouble());

    slider.onChanged?.call(3.2);
    slider.onChangeEnd?.call(4.6);

    expect(events, ['change:3', 'end:5']);
  });

  testWidgets('shows TTS controls and reports mode changes', (tester) async {
    final voiceController = testTextController(text: 'en female');
    final sttAudioPathController = testTextController();
    final visionImagePathController = testTextController();
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.tts,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          ttsPlaybackAudioCacheStatus:
              'TTS playback cache: 1 active, 2 old (12 B)',
          ttsPlaybackAudioCleanupTooltip:
              'Clean 2 old TTS playback files (8 B)',
          onRunModeChanged: events.add,
          onTtsOutputModeChanged: events.add,
          onMaxGeneratedTokensChanged: (value) => events.add(value),
          onMaxGeneratedTokensChangeEnd: (value) => events.add(value),
          onPickSttAudio: () => events.add('pick-stt-audio'),
          onClearSttAudio: () => events.add('clear-stt-audio'),
          onPickVisionImage: () => events.add('pick-vision-image'),
          onClearVisionImage: () => events.add('clear-vision-image'),
          onCleanTtsAudioOutputs: () => events.add('clean-tts-audio-cache'),
        ),
      ),
    );

    expect(find.widgetWithText(TextField, 'Voice'), findsOneWidget);
    expect(find.text('en female'), findsOneWidget);
    expect(
      find.text('TTS playback cache: 1 active, 2 old (12 B)'),
      findsOneWidget,
    );
    expect(find.byType(Slider), findsNothing);

    final cleanButton = singleWidget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Clean 2 old TTS playback files (8 B)'),
        matching: find.byType(IconButton),
      ),
    );
    expect(cleanButton.onPressed, isNotNull);
    cleanButton.onPressed?.call();
    await tester.tap(find.text('Text'));
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(events, ['clean-tts-audio-cache', RunMode.text, TtsOutputMode.save]);
  });

  testWidgets('disables TTS playback cleanup when no old audio is cached', (
    tester,
  ) async {
    final voiceController = testTextController(text: 'en female');
    final sttAudioPathController = testTextController();
    final visionImagePathController = testTextController();
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.tts,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          ttsPlaybackAudioCacheStatus:
              'TTS playback cache: 1 active, 0 old (4 B)',
          canCleanTtsAudioOutputs: false,
          ttsPlaybackAudioCleanupTooltip: 'No old TTS playback audio',
          onRunModeChanged: (_) {},
          onTtsOutputModeChanged: (_) {},
          onMaxGeneratedTokensChanged: (_) {},
          onMaxGeneratedTokensChangeEnd: (_) {},
          onPickSttAudio: () {},
          onClearSttAudio: () {},
          onPickVisionImage: () {},
          onClearVisionImage: () {},
          onCleanTtsAudioOutputs: () => events.add('clean-tts-audio-cache'),
        ),
      ),
    );

    expect(
      find.text('TTS playback cache: 1 active, 0 old (4 B)'),
      findsOneWidget,
    );
    final cleanButton = singleWidget<IconButton>(
      find.ancestor(
        of: find.byTooltip('No old TTS playback audio'),
        matching: find.byType(IconButton),
      ),
    );
    expect(cleanButton.onPressed, isNull);

    await tester.tap(find.byTooltip('No old TTS playback audio'));

    expect(events, isEmpty);
  });

  testWidgets('disables TTS playback cleanup while cleanup is running', (
    tester,
  ) async {
    final voiceController = testTextController(text: 'en female');
    final sttAudioPathController = testTextController();
    final visionImagePathController = testTextController();
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.tts,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          cleaningTtsAudioOutputs: true,
          onRunModeChanged: (_) {},
          onTtsOutputModeChanged: (_) {},
          onMaxGeneratedTokensChanged: (_) {},
          onMaxGeneratedTokensChangeEnd: (_) {},
          onPickSttAudio: () {},
          onClearSttAudio: () {},
          onPickVisionImage: () {},
          onClearVisionImage: () {},
          onCleanTtsAudioOutputs: () => events.add('clean-tts-audio-cache'),
        ),
      ),
    );

    final cleanButton = singleWidget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Clean old TTS playback audio'),
        matching: find.byType(IconButton),
      ),
    );
    expect(cleanButton.onPressed, isNull);

    await tester.tap(find.byTooltip('Clean old TTS playback audio'));

    expect(events, isEmpty);
  });

  testWidgets('shows Vision mode with generation controls', (tester) async {
    final voiceController = testTextController();
    final sttAudioPathController = testTextController();
    final visionImagePathController = testTextController(text: '/tmp/cup.png');
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.vision,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(
            path: '/tmp/cup.png',
            status: 'Ready: cup.png',
          ),
          pickingSttAudio: false,
          pickingVisionImage: false,
          onRunModeChanged: events.add,
          onTtsOutputModeChanged: events.add,
          onMaxGeneratedTokensChanged: events.add,
          onMaxGeneratedTokensChangeEnd: (value) => events.add('end:$value'),
          onPickSttAudio: () => events.add('pick-stt-audio'),
          onClearSttAudio: () => events.add('clear-stt-audio'),
          onCleanSttAudioImports: () => events.add('clean-stt-audio-cache'),
          onPickVisionImage: () => events.add('pick-vision-image'),
          onClearVisionImage: () => events.add('clear-vision-image'),
          onCleanVisionImageImports: () =>
              events.add('clean-vision-image-cache'),
        ),
      ),
    );

    expect(find.text('Vision'), findsOneWidget);
    expect(runModeIcon(RunMode.vision), Icons.visibility);
    expect(find.widgetWithText(TextField, 'Image file'), findsOneWidget);
    expect(find.text('/tmp/cup.png'), findsOneWidget);
    expect(find.text('Ready: cup.png'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Voice'), findsNothing);
    expect(find.widgetWithText(TextField, 'Audio file'), findsNothing);

    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged?.call(8.1);
    slider.onChangeEnd?.call(9.2);
    await tester.tap(find.byTooltip('Choose image file'));
    await tester.tap(find.byTooltip('Clean old Vision image imports'));
    await tester.tap(find.byTooltip('Clear image file'));

    expect(events, [
      8,
      'end:9',
      'pick-vision-image',
      'clean-vision-image-cache',
      'clear-vision-image',
    ]);
  });

  testWidgets('shows STT audio controls and reports audio actions', (
    tester,
  ) async {
    final voiceController = testTextController();
    final sttAudioPathController = testTextController(text: '/tmp/audio.wav');
    final visionImagePathController = testTextController();
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.stt,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(
            path: '/tmp/audio.wav',
            status: 'Ready: audio.wav',
          ),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          onRunModeChanged: events.add,
          onTtsOutputModeChanged: events.add,
          onMaxGeneratedTokensChanged: (value) => events.add(value),
          onMaxGeneratedTokensChangeEnd: (value) => events.add(value),
          onPickSttAudio: () => events.add('pick-stt-audio'),
          onClearSttAudio: () => events.add('clear-stt-audio'),
          onCleanSttAudioImports: () => events.add('clean-stt-audio-cache'),
          onPickVisionImage: () => events.add('pick-vision-image'),
          onClearVisionImage: () => events.add('clear-vision-image'),
          onCleanVisionImageImports: () =>
              events.add('clean-vision-image-cache'),
        ),
      ),
    );

    expect(find.widgetWithText(TextField, 'Audio file'), findsOneWidget);
    expect(find.text('/tmp/audio.wav'), findsOneWidget);
    expect(find.text('Ready: audio.wav'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    expect(find.widgetWithText(TextField, 'Voice'), findsNothing);

    await tester.tap(find.byTooltip('Choose audio file'));
    await tester.tap(find.byTooltip('Clean old STT audio imports'));
    await tester.tap(find.byTooltip('Clear audio file'));
    await tester.tap(find.text('Text'));
    await tester.pump();

    expect(events, [
      'pick-stt-audio',
      'clean-stt-audio-cache',
      'clear-stt-audio',
      RunMode.text,
    ]);
  });

  testWidgets('disables STT cleanup when no old audio imports are cached', (
    tester,
  ) async {
    final voiceController = testTextController();
    final sttAudioPathController = testTextController(text: '/tmp/audio.wav');
    final visionImagePathController = testTextController();
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.stt,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(
            path: '/tmp/audio.wav',
            status: 'Ready: audio.wav',
          ),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          sttAudioImportCacheStatus: 'STT audio cache: 1 active, 0 old (4 B)',
          canCleanSttAudioImports: false,
          sttAudioImportCleanupTooltip: 'No old STT audio imports',
          onRunModeChanged: (_) {},
          onTtsOutputModeChanged: (_) {},
          onMaxGeneratedTokensChanged: (_) {},
          onMaxGeneratedTokensChangeEnd: (_) {},
          onPickSttAudio: () {},
          onClearSttAudio: () {},
          onCleanSttAudioImports: () => events.add('clean-stt-audio-cache'),
          onPickVisionImage: () {},
          onClearVisionImage: () {},
        ),
      ),
    );

    expect(find.text('STT audio cache: 1 active, 0 old (4 B)'), findsOneWidget);
    final cleanButton = singleWidget<IconButton>(
      find.ancestor(
        of: find.byTooltip('No old STT audio imports'),
        matching: find.byType(IconButton),
      ),
    );
    expect(cleanButton.onPressed, isNull);

    await tester.tap(find.byTooltip('No old STT audio imports'));

    expect(events, isEmpty);
  });

  testWidgets('disables Vision cleanup when no old image imports are cached', (
    tester,
  ) async {
    final voiceController = testTextController();
    final sttAudioPathController = testTextController();
    final visionImagePathController = testTextController(text: '/tmp/cup.png');
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.vision,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(
            path: '/tmp/cup.png',
            status: 'Ready: cup.png',
          ),
          pickingSttAudio: false,
          pickingVisionImage: false,
          visionImageImportCacheStatus:
              'Vision image cache: 1 active, 0 old (4 B)',
          canCleanVisionImageImports: false,
          visionImageImportCleanupTooltip: 'No old Vision image imports',
          onRunModeChanged: (_) {},
          onTtsOutputModeChanged: (_) {},
          onMaxGeneratedTokensChanged: (_) {},
          onMaxGeneratedTokensChangeEnd: (_) {},
          onPickSttAudio: () {},
          onClearSttAudio: () {},
          onPickVisionImage: () {},
          onClearVisionImage: () {},
          onCleanVisionImageImports: () =>
              events.add('clean-vision-image-cache'),
        ),
      ),
    );

    expect(
      find.text('Vision image cache: 1 active, 0 old (4 B)'),
      findsOneWidget,
    );
    final cleanButton = singleWidget<IconButton>(
      find.ancestor(
        of: find.byTooltip('No old Vision image imports'),
        matching: find.byType(IconButton),
      ),
    );
    expect(cleanButton.onPressed, isNull);

    await tester.tap(find.byTooltip('No old Vision image imports'));

    expect(events, isEmpty);
  });

  testWidgets('disables media cleanup actions while cleanup is running', (
    tester,
  ) async {
    final voiceController = testTextController();
    final sttAudioPathController = testTextController(text: '/tmp/audio.wav');
    final visionImagePathController = testTextController();
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.stt,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(
            path: '/tmp/audio.wav',
            status: 'Ready: audio.wav',
          ),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          cleaningSttAudioImports: true,
          onRunModeChanged: (_) {},
          onTtsOutputModeChanged: (_) {},
          onMaxGeneratedTokensChanged: (_) {},
          onMaxGeneratedTokensChangeEnd: (_) {},
          onPickSttAudio: () {},
          onClearSttAudio: () {},
          onCleanSttAudioImports: () => events.add('clean-stt-audio-cache'),
          onPickVisionImage: () {},
          onClearVisionImage: () {},
        ),
      ),
    );

    final cleanButton = singleWidget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Clean old STT audio imports'),
        matching: find.byType(IconButton),
      ),
    );
    expect(cleanButton.onPressed, isNull);

    await tester.tap(find.byTooltip('Clean old STT audio imports'));

    expect(events, isEmpty);
  });

  testWidgets('shows STT audio validation state before running', (
    tester,
  ) async {
    final voiceController = testTextController();
    final sttAudioPathController = testTextController(text: '/tmp/audio.txt');
    final visionImagePathController = testTextController();

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatModeControls(
          runMode: RunMode.stt,
          ttsOutputMode: TtsOutputMode.play,
          maxGeneratedTokens: 4,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: _sttAudioState(
            path: '/tmp/audio.txt',
            status: 'Unsupported audio file type',
            blockReason: 'Choose a supported speech audio file',
          ),
          visionImagePathController: visionImagePathController,
          visionImagePathState: _visionImageState(),
          pickingSttAudio: false,
          pickingVisionImage: false,
          onRunModeChanged: (_) {},
          onTtsOutputModeChanged: (_) {},
          onMaxGeneratedTokensChanged: (_) {},
          onMaxGeneratedTokensChangeEnd: (_) {},
          onPickSttAudio: () {},
          onClearSttAudio: () {},
          onPickVisionImage: () {},
          onClearVisionImage: () {},
        ),
      ),
    );

    expect(
      find.text(
        'Unsupported audio file type. Supported: WAV, MP3, M4A, AAC, FLAC, OGG, WEBM, OPUS',
      ),
      findsOneWidget,
    );
  });
}

SttAudioPathState _sttAudioState({
  String path = '',
  String status = 'No audio file selected',
  String? blockReason,
}) {
  return SttAudioPathState(
    path: path,
    status: status,
    blockReason: blockReason,
  );
}

VisionImagePathState _visionImageState({
  String path = '',
  String status = 'No image selected',
  String? blockReason,
}) {
  return VisionImagePathState(
    path: path,
    status: status,
    blockReason: blockReason,
  );
}
