import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/widgets/run_mode_control.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders all run modes and reports selection changes', (
    tester,
  ) async {
    final selectedModes = <RunMode>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: RunModeControl(
          runMode: RunMode.text,
          onRunModeChanged: selectedModes.add,
        ),
      ),
    );

    expect(runModeIcon(RunMode.text), Icons.chat);
    expect(runModeIcon(RunMode.tts), Icons.volume_up);
    expect(runModeIcon(RunMode.stt), Icons.mic);
    expect(runModeIcon(RunMode.vision), Icons.visibility);
    for (final mode in RunMode.values) {
      expect(find.text(mode.label), findsOneWidget);
    }

    await tester.tap(find.text('Vision'));
    await tester.pump();

    expect(selectedModes, [RunMode.vision]);
  });
}
