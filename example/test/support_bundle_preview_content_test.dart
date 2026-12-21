import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_content.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_dialog_model.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_frame.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_section_scroll_controller.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('composes preview header navigation frame and body actions', (
    tester,
  ) async {
    final model = SupportBundlePreviewDialogModel.fromText(
      'Aqli Edge support bundle\n'
      'generatedAt: 2026-06-02T03:04:05.000Z\n'
      '\n'
      '## Runtime\n'
      'runtime ready\n'
      '\n'
      '## Triage\n'
      'summary: Triage: 1 action needs attention\n'
      'first: Start with: Fix runtime packaging',
    );
    final scrollController = SupportBundleSectionScrollController.forSections(
      model.sections,
    );
    final copiedSections = <String>[];
    final savedSections = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewContent(
          model: model,
          sectionScrollController: scrollController,
          onCopySection: (title, sectionText) {
            copiedSections.add('$title:$sectionText');
          },
          onSaveSection: (title, sectionText) {
            savedSections.add('$title:$sectionText');
          },
        ),
      ),
    );

    expect(
      find.textContaining('Generated: 2026-06-02T03:04:05.000Z'),
      findsOneWidget,
    );
    expect(find.widgetWithText(ActionChip, 'Metadata'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Runtime'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Triage'), findsOneWidget);
    expect(find.byType(SupportBundlePreviewFrame), findsOneWidget);
    expect(find.text('## Runtime'), findsOneWidget);
    expect(find.text('runtime ready'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byTooltip('Copy Runtime section'),
        matching: find.byIcon(Icons.content_copy),
      ),
    );
    await tester.tap(
      find.descendant(
        of: find.byTooltip('Save Triage section').last,
        matching: find.byIcon(Icons.save_alt),
      ),
    );

    expect(copiedSections, ['Runtime:## Runtime\nruntime ready']);
    expect(savedSections.single, startsWith('Triage:## Triage\n'));
  });

  testWidgets('keeps empty previews without section navigation', (
    tester,
  ) async {
    final model = SupportBundlePreviewDialogModel.fromText('');
    final scrollController = SupportBundleSectionScrollController.forSections(
      model.sections,
    );

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewContent(
          model: model,
          sectionScrollController: scrollController,
          onCopySection: null,
          onSaveSection: null,
        ),
      ),
    );

    expect(find.textContaining('Generated: unknown'), findsOneWidget);
    expect(find.byType(ActionChip), findsNothing);
    expect(find.byType(SupportBundlePreviewFrame), findsOneWidget);
  });
}
