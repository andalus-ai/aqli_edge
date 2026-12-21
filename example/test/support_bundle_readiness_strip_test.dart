import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_readiness.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_readiness_strip.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders readiness items with tone icons and summary tooltip', (
    tester,
  ) async {
    await tester.pumpWidget(
      const WidgetHarness(
        child: SupportBundleReadinessStrip(
          label:
              'Readiness: runtime ready | model blocked | chat unchecked | media cleanup available',
          items: [
            SupportBundleReadinessItem(
              area: 'runtime',
              label: 'runtime ready',
              tone: SupportBundleReadinessTone.ready,
            ),
            SupportBundleReadinessItem(
              area: 'model',
              label: 'model blocked',
              tone: SupportBundleReadinessTone.blocked,
            ),
            SupportBundleReadinessItem(
              area: 'chat',
              label: 'chat unchecked',
              tone: SupportBundleReadinessTone.neutral,
            ),
            SupportBundleReadinessItem(
              area: 'media',
              label: 'media cleanup available',
              tone: SupportBundleReadinessTone.warning,
            ),
          ],
        ),
      ),
    );

    expect(
      find.byTooltip(
        'Readiness: runtime ready | model blocked | chat unchecked | media cleanup available',
      ),
      findsOneWidget,
    );
    expect(find.text('runtime ready'), findsOneWidget);
    expect(find.text('model blocked'), findsOneWidget);
    expect(find.text('chat unchecked'), findsOneWidget);
    expect(find.text('media cleanup available'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.error), findsOneWidget);
    expect(find.byIcon(Icons.info), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });
}
