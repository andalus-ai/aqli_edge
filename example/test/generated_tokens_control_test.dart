import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/runtime/run_results.dart';
import 'package:aqli_edge_example/src/widgets/generated_tokens_control.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('clamps displayed value and reports slider changes', (
    tester,
  ) async {
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: GeneratedTokensControl(
          maxGeneratedTokens: maximumGeneratedTokens + 10,
          onMaxGeneratedTokensChanged: (value) => events.add('change:$value'),
          onMaxGeneratedTokensChangeEnd: (value) => events.add('end:$value'),
        ),
      ),
    );

    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.min, minimumGeneratedTokens.toDouble());
    expect(slider.max, maximumGeneratedTokens.toDouble());
    expect(slider.value, maximumGeneratedTokens.toDouble());
    expect(find.text('$maximumGeneratedTokens'), findsOneWidget);

    slider.onChanged?.call(3.2);
    slider.onChangeEnd?.call(4.6);

    expect(events, ['change:3', 'end:5']);
  });
}
