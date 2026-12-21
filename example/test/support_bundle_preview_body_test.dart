import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_body.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders sections and dispatches section actions', (
    tester,
  ) async {
    final document = SupportBundlePreviewDocument.fromText(
      'Aqli Edge support bundle\n'
      'generatedAt: 2026-06-02T03:04:05.000Z\n'
      '\n'
      '## Runtime\n'
      'runtime ready\n'
      '\n'
      '## Model',
    );
    final copiedSections = <String>[];
    final savedSections = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewBody(
          document: document,
          sectionKeys: [for (final _ in document.sections) GlobalKey()],
          onCopySection: (title, sectionText) {
            copiedSections.add('$title:$sectionText');
          },
          onSaveSection: (title, sectionText) {
            savedSections.add('$title:$sectionText');
          },
        ),
      ),
    );

    expect(find.text('## Metadata'), findsOneWidget);
    expect(find.text('## Runtime'), findsOneWidget);
    expect(find.text('## Model'), findsOneWidget);
    expect(find.textContaining('Aqli Edge support bundle'), findsOneWidget);
    expect(find.text('runtime ready'), findsOneWidget);
    expect(find.byTooltip('Copy Runtime section'), findsOneWidget);
    expect(find.byTooltip('Save Model section'), findsOneWidget);

    await tester.tap(find.byTooltip('Copy Runtime section'));
    await tester.tap(find.byTooltip('Save Model section'));

    expect(copiedSections, ['Runtime:## Runtime\nruntime ready']);
    expect(savedSections, ['Model:## Model']);
  });
}
