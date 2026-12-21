import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/stt_audio_files.dart';
import 'package:aqli_edge_example/src/widgets/stt_mode_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('renders audio path controls and dispatches actions', (
    tester,
  ) async {
    final audioPathController = testTextController(text: '/tmp/audio.wav');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SttModeControls(
          audioPathController: audioPathController,
          audioPathState: const SttAudioPathState(
            path: '/tmp/audio.wav',
            status: 'Ready: audio.wav',
            blockReason: null,
          ),
          pickingAudio: false,
          cleaningAudioImports: false,
          canCleanAudioImports: true,
          audioImportCacheStatus: 'STT audio cache: 1 active, 2 old (12 B)',
          onPickAudio: () => events.add('pick'),
          onClearAudio: () => events.add('clear'),
          onCleanAudioImports: () => events.add('clean'),
        ),
      ),
    );

    expect(find.widgetWithText(TextField, 'Audio file'), findsOneWidget);
    expect(find.text('/tmp/audio.wav'), findsOneWidget);
    expect(find.text('Ready: audio.wav'), findsOneWidget);
    expect(
      find.text('STT audio cache: 1 active, 2 old (12 B)'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Choose audio file'));
    await tester.tap(find.byTooltip('Clean old STT audio imports'));
    await tester.tap(find.byTooltip('Clear audio file'));

    expect(events, ['pick', 'clean', 'clear']);
  });

  testWidgets('disables actions while audio import work is busy', (
    tester,
  ) async {
    final audioPathController = testTextController(text: '/tmp/audio.wav');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SttModeControls(
          audioPathController: audioPathController,
          audioPathState: const SttAudioPathState(
            path: '/tmp/audio.wav',
            status: 'Ready: audio.wav',
            blockReason: null,
          ),
          pickingAudio: true,
          cleaningAudioImports: true,
          canCleanAudioImports: true,
          onPickAudio: () => events.add('pick'),
          onClearAudio: () => events.add('clear'),
          onCleanAudioImports: () => events.add('clean'),
        ),
      ),
    );

    expect(
      singleWidget<IconButton>(
        find.ancestor(
          of: find.byTooltip('Choose audio file'),
          matching: find.byType(IconButton),
        ),
      ).onPressed,
      isNull,
    );
    expect(
      singleWidget<IconButton>(
        find.ancestor(
          of: find.byTooltip('Clean old STT audio imports'),
          matching: find.byType(IconButton),
        ),
      ).onPressed,
      isNull,
    );

    await tester.tap(find.byTooltip('Choose audio file'));
    await tester.tap(find.byTooltip('Clean old STT audio imports'));

    expect(events, isEmpty);
  });
}
