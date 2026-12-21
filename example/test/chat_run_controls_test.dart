import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/run_readiness.dart';
import 'package:aqli_edge_example/src/widgets/chat_run_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('runs from button and prompt submit when ready', (tester) async {
    final promptController = testTextController(text: 'hello');
    var runCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatRunControls(
          runMode: RunMode.text,
          promptController: promptController,
          runInputSummary: 'Prompt ready: 5 chars',
          runReadiness: _runReadiness('Ready'),
          running: false,
          onRun: () => runCount += 1,
        ),
      ),
    );

    tester
        .widget<TextField>(find.widgetWithText(TextField, 'Prompt'))
        .onSubmitted
        ?.call('hello');
    await tester.tap(find.text('Run Text'));

    expect(runCount, 2);
    expect(find.text('Run input'), findsOneWidget);
    expect(find.text('Prompt ready: 5 chars'), findsOneWidget);
  });

  testWidgets('shows check and run action when readiness will auto-check', (
    tester,
  ) async {
    final promptController = testTextController(text: 'hello');
    var runCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatRunControls(
          runMode: RunMode.text,
          promptController: promptController,
          runInputSummary: 'Prompt ready: 5 chars',
          runReadiness: _runReadiness(
            'Ready: will check model before running',
            willCheckModelBeforeRun: true,
          ),
          running: false,
          onRun: () => runCount += 1,
        ),
      ),
    );

    expect(find.text('Check & Run Text'), findsOneWidget);
    await tester.tap(find.text('Check & Run Text'));

    expect(runCount, 1);
  });

  testWidgets('blocks run actions when not ready', (tester) async {
    final promptController = testTextController(text: 'hello');
    var runCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatRunControls(
          runMode: RunMode.tts,
          promptController: promptController,
          runInputSummary:
              'Prompt ready: 5 chars; voice: en female; output: Play',
          runReadiness: _runReadiness(
            'Wait for the model check to finish',
            blockReason: 'Wait for the model check to finish',
          ),
          running: false,
          onRun: () => runCount += 1,
        ),
      ),
    );

    tester
        .widget<TextField>(find.widgetWithText(TextField, 'Prompt'))
        .onSubmitted
        ?.call('hello');

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Run TTS'),
    );

    expect(button.onPressed, isNull);
    expect(runCount, 0);
    expect(find.text('Wait for the model check to finish'), findsOneWidget);
  });

  testWidgets('blocks duplicate run while running and recovers afterward', (
    tester,
  ) async {
    final promptController = testTextController(text: 'hello');
    var runCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatRunControls(
          runMode: RunMode.text,
          promptController: promptController,
          runInputSummary: 'Prompt ready: 5 chars',
          runReadiness: _runReadiness('Ready'),
          running: true,
          onRun: () => runCount += 1,
        ),
      ),
    );

    expect(find.text('Running'), findsOneWidget);

    tester
        .widget<TextField>(find.widgetWithText(TextField, 'Prompt'))
        .onSubmitted
        ?.call('hello');

    final runningButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Running'),
    );

    expect(runningButton.onPressed, isNull);
    expect(runCount, 0);

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatRunControls(
          runMode: RunMode.text,
          promptController: promptController,
          runInputSummary: 'Prompt ready: 5 chars',
          runReadiness: _runReadiness('Ready'),
          running: false,
          onRun: () => runCount += 1,
        ),
      ),
    );

    expect(find.text('Run Text'), findsOneWidget);
    await tester.tap(find.text('Run Text'));

    expect(runCount, 1);
  });

  testWidgets('runs STT without showing the text prompt editor', (
    tester,
  ) async {
    final promptController = testTextController(text: 'ignored for stt');
    var runCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatRunControls(
          runMode: RunMode.stt,
          promptController: promptController,
          runInputSummary: 'Audio: Ready: audio.wav',
          runReadiness: _runReadiness('Ready'),
          running: false,
          onRun: () => runCount += 1,
        ),
      ),
    );

    expect(find.widgetWithText(TextField, 'Prompt'), findsNothing);
    expect(find.text('Run STT'), findsOneWidget);

    await tester.tap(find.text('Run STT'));

    expect(runCount, 1);
  });

  testWidgets('runs Vision with vision prompt editor', (tester) async {
    final promptController = testTextController(text: 'describe');
    var runCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatRunControls(
          runMode: RunMode.vision,
          promptController: promptController,
          runInputSummary: 'Image: Ready: frame.png; Prompt ready: 8 chars',
          runReadiness: _runReadiness('Ready'),
          running: false,
          onRun: () => runCount += 1,
        ),
      ),
    );

    tester
        .widget<TextField>(find.widgetWithText(TextField, 'Vision prompt'))
        .onSubmitted
        ?.call('describe');
    expect(find.text('Run Vision'), findsOneWidget);

    await tester.tap(find.text('Run Vision'));

    expect(runCount, 2);
  });
}

RunReadinessState _runReadiness(
  String summary, {
  String? blockReason,
  bool willCheckModelBeforeRun = false,
}) {
  return RunReadinessState(
    blockReason: blockReason,
    summary: summary,
    willCheckModelBeforeRun: willCheckModelBeforeRun,
  );
}
