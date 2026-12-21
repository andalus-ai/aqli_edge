import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/remote_source_header_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('reports source edits and reset action', (tester) async {
    final sourceController = testTextController(text: 'owner/model');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: RemoteSourceHeaderControls(
          sourceController: sourceController,
          sourceLabel: 'Hugging Face repository',
          resetLabel: 'Reset repository',
          resetTooltip: 'Reset Hugging Face repository',
          onSourceChanged: (value) => events.add('source:$value'),
          onResetSource: () => events.add('reset'),
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Hugging Face repository'),
      'litert-community/model',
    );
    await tester.tap(find.text('Reset repository'));

    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    final resetButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Reset repository'),
    );

    expect(tooltip.message, 'Reset Hugging Face repository');
    expect(resetButton.onPressed, isNotNull);
    expect(events, ['source:litert-community/model', 'reset']);
  });
}
