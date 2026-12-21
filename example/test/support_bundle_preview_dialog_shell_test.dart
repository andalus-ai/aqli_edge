import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_dialog_model.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_dialog_shell.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_section_scroll_controller.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders preview dialog chrome and delegates actions', (
    tester,
  ) async {
    final model = SupportBundlePreviewDialogModel.fromText(
      'Aqli Edge support bundle\n'
      'generatedAt: 2026-06-02T03:04:05.000Z\n'
      '\n'
      '## Runtime\n'
      'runtime ready',
    );
    final scrollController = SupportBundleSectionScrollController.forSections(
      model.sections,
    );
    var copyCount = 0;
    var saveCount = 0;
    final copiedSections = <String>[];
    final savedSections = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewDialogShell(
          model: model,
          sectionScrollController: scrollController,
          onCopy: () {
            copyCount += 1;
          },
          onCopySection: (title, sectionText) {
            copiedSections.add('$title:$sectionText');
          },
          onSave: () {
            saveCount += 1;
          },
          onSaveSection: (title, sectionText) {
            savedSections.add('$title:$sectionText');
          },
        ),
      ),
    );

    expect(find.text('Redacted support bundle'), findsOneWidget);
    expect(
      find.textContaining('Generated: 2026-06-02T03:04:05.000Z'),
      findsOneWidget,
    );
    expect(find.widgetWithText(ActionChip, 'Runtime'), findsOneWidget);
    expect(find.text('## Runtime'), findsOneWidget);
    expect(find.text('Copy redacted'), findsOneWidget);
    expect(find.text('Save redacted'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);

    await tester.tap(find.text('Copy redacted'));
    await tester.tap(find.text('Save redacted'));
    await tester.tap(find.byTooltip('Copy Runtime section'));
    await tester.tap(find.byTooltip('Save Runtime section'));

    expect(copyCount, 1);
    expect(saveCount, 1);
    expect(copiedSections, ['Runtime:## Runtime\nruntime ready']);
    expect(savedSections, copiedSections);
  });
}
