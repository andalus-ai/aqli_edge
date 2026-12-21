import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/widgets/tts_mode_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('renders voice output controls and delegates actions', (
    tester,
  ) async {
    final voiceController = testTextController(text: 'en female');
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: TtsModeControls(
          ttsOutputMode: TtsOutputMode.play,
          voiceController: voiceController,
          cleaningTtsAudioOutputs: false,
          canCleanTtsAudioOutputs: true,
          ttsPlaybackAudioCacheStatus:
              'TTS playback cache: 1 active, 2 old (12 B)',
          ttsPlaybackAudioCleanupTooltip:
              'Clean 2 old TTS playback files (8 B)',
          onTtsOutputModeChanged: events.add,
          onCleanTtsAudioOutputs: () => events.add('clean'),
        ),
      ),
    );

    expect(find.widgetWithText(TextField, 'Voice'), findsOneWidget);
    expect(find.text('en female'), findsOneWidget);
    expect(
      find.text('TTS playback cache: 1 active, 2 old (12 B)'),
      findsOneWidget,
    );
    expect(ttsOutputModeIcon(TtsOutputMode.play), Icons.play_arrow);
    expect(ttsOutputModeIcon(TtsOutputMode.save), Icons.save);

    await tester.tap(find.byTooltip('Clean 2 old TTS playback files (8 B)'));
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(events, ['clean', TtsOutputMode.save]);
  });

  testWidgets('disables cleanup when playback cache is not cleanable', (
    tester,
  ) async {
    final voiceController = testTextController(text: 'en female');
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: TtsModeControls(
          ttsOutputMode: TtsOutputMode.play,
          voiceController: voiceController,
          cleaningTtsAudioOutputs: true,
          canCleanTtsAudioOutputs: true,
          onTtsOutputModeChanged: events.add,
          onCleanTtsAudioOutputs: () => events.add('clean'),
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
}
