import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_frame.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders bordered scrollable preview content', (tester) async {
    await tester.pumpWidget(
      const WidgetHarness(
        child: SupportBundlePreviewFrame(
          minHeight: 180,
          padding: EdgeInsets.all(16),
          child: Text('Preview content'),
        ),
      ),
    );

    expect(find.text('Preview content'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    final frameConstrainedBox = find.descendant(
      of: find.byType(SupportBundlePreviewFrame),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ConstrainedBox && widget.constraints.minHeight == 180,
      ),
    );
    expect(frameConstrainedBox, findsOneWidget);

    final frame = tester.widget<DecoratedBox>(find.byType(DecoratedBox));
    final decoration = frame.decoration as BoxDecoration;
    expect(decoration.border, isNotNull);
    expect(decoration.borderRadius, isA<BorderRadius>());

    final scrollView = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    expect(scrollView.padding, const EdgeInsets.all(16));

    final constrainedBox = tester.widget<ConstrainedBox>(frameConstrainedBox);
    expect(constrainedBox.constraints.minHeight, 180);
  });
}
