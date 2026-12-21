import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_section_jump_chips.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders section chips and dispatches selected index', (
    tester,
  ) async {
    final document = SupportBundlePreviewDocument.fromText(
      'header\n'
      '\n'
      '## Runtime\n'
      'ready\n'
      '\n'
      '## Model\n'
      'blocked',
    );
    final jumpedIndexes = <int>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundleSectionJumpChips(
          sections: document.sections,
          onJumpToSection: jumpedIndexes.add,
        ),
      ),
    );

    expect(find.widgetWithText(ActionChip, 'Metadata'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Runtime'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Model'), findsOneWidget);
    expect(find.byTooltip('Jump to Runtime'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, 'Runtime'));
    await tester.tap(find.widgetWithText(ActionChip, 'Model'));

    expect(jumpedIndexes, [1, 2]);
  });

  testWidgets('renders nothing when there are no sections', (tester) async {
    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundleSectionJumpChips(
          sections: const [],
          onJumpToSection: (_) {},
        ),
      ),
    );

    expect(find.byType(ActionChip), findsNothing);
  });
}
