import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/media_path_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('renders ready media path controls and dispatches actions', (
    tester,
  ) async {
    final controller = testTextController(text: '/tmp/audio.wav');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: MediaPathControls(
          controller: controller,
          ready: true,
          status: 'Ready: audio.wav',
          cacheStatus: 'STT audio cache: 1 active, 2 old (12 B)',
          unsupportedText: 'Supported: WAV, MP3',
          labelText: 'Audio file',
          chooseTooltip: 'Choose audio file',
          clearTooltip: 'Clear audio file',
          cleanTooltip: 'Clean old STT audio imports',
          chooseIcon: Icons.folder_open,
          cleaningImports: false,
          onPick: () => events.add('pick'),
          onCleanImports: () => events.add('clean'),
          onClear: () => events.add('clear'),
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

  testWidgets('shows unsupported media path error and disabled actions', (
    tester,
  ) async {
    final controller = testTextController(text: '/tmp/audio.txt');

    await tester.pumpWidget(
      WidgetHarness(
        child: MediaPathControls(
          controller: controller,
          ready: false,
          status: 'Unsupported audio file type',
          unsupportedText: 'Supported: WAV, MP3',
          labelText: 'Audio file',
          chooseTooltip: 'Choose audio file',
          clearTooltip: 'Clear audio file',
          cleanTooltip: 'Clean old STT audio imports',
          chooseIcon: Icons.hourglass_top,
          cleaningImports: true,
          onPick: null,
          onCleanImports: null,
          onClear: null,
        ),
      ),
    );

    expect(
      find.text('Unsupported audio file type. Supported: WAV, MP3'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.hourglass_top), findsNWidgets(2));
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
  });
}
