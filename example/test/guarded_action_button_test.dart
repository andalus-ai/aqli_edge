import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/guarded_action_button.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders outlined button with tooltip and action', (
    tester,
  ) async {
    var pressed = false;

    await tester.pumpWidget(
      WidgetHarness(
        child: GuardedActionButton.outlined(
          icon: Icons.sync,
          label: 'Refresh cache',
          tooltip: 'Refresh cache',
          onPressed: () {
            pressed = true;
          },
        ),
      ),
    );

    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Refresh cache'),
    );

    await tester.tap(find.text('Refresh cache'));

    expect(tooltip.message, 'Refresh cache');
    expect(button.onPressed, isNotNull);
    expect(pressed, isTrue);
  });

  testWidgets('renders disabled filled button with guard reason tooltip', (
    tester,
  ) async {
    await tester.pumpWidget(
      WidgetHarness(
        child: GuardedActionButton.filled(
          icon: Icons.download,
          label: 'Downloading',
          tooltip: 'model download is still running',
          onPressed: null,
        ),
      ),
    );

    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Downloading'),
    );

    expect(tooltip.message, 'model download is still running');
    expect(button.onPressed, isNull);
  });
}
