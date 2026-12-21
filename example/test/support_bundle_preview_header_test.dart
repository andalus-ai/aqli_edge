import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_header.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders summary label details and triage actions', (
    tester,
  ) async {
    const bundleText =
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Triage\n'
        'summary: Triage: 1 action needs attention | 1 warning\n'
        'first: Start with: Fix runtime packaging\n'
        'counts: actions=1 warnings=1 status=0 notes=0\n'
        'actions: 1 item\n'
        'actions[1]: Fix runtime packaging\n'
        'warnings: 1 item\n'
        'warnings[1]: Capabilities: 1 ready; 2 blocked';
    final document = SupportBundlePreviewDocument.fromText(bundleText);
    final summary = SupportBundlePreviewSummary.fromText(bundleText);
    final triageSection = document.sections.firstWhere(
      (section) => section.title == 'Triage',
    );
    final copiedSections = <String>[];
    final savedSections = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewHeader(
          summary: summary,
          triageSection: triageSection,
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
    expect(
      find.text('Triage: 1 action needs attention | 1 warning'),
      findsOneWidget,
    );
    expect(find.text('Start with: Fix runtime packaging'), findsOneWidget);
    expect(find.text('Copy triage'), findsOneWidget);
    expect(find.text('Save triage'), findsOneWidget);

    await tester.tap(find.text('Copy triage'));
    await tester.tap(find.text('Save triage'));

    expect(copiedSections, ['Triage:${triageSection.text}']);
    expect(savedSections, copiedSections);
  });

  testWidgets('renders only the summary label when there are no details', (
    tester,
  ) async {
    final summary = SupportBundlePreviewSummary.fromText('redacted: true');

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewHeader(
          summary: summary,
          triageSection: null,
          onCopySection: null,
          onSaveSection: null,
        ),
      ),
    );

    expect(find.textContaining('Generated: unknown'), findsOneWidget);
    expect(find.textContaining('Lines: 1'), findsOneWidget);
    expect(find.text('Copy triage'), findsNothing);
    expect(find.text('Save triage'), findsNothing);
  });
}
