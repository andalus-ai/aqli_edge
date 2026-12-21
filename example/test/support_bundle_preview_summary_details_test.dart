import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_summary_details.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders triage groups and section actions', (tester) async {
    const bundleText =
        '## Triage\n'
        'summary: Triage: 1 action needs attention | 1 warning\n'
        'first: Start with: Fix runtime packaging\n'
        'counts: actions=1 warnings=1 status=0 notes=0\n'
        'actions: 1 item\n'
        'actions[1]: Fix runtime packaging\n'
        'warnings: 1 item\n'
        'warnings[1]: Capabilities: 1 ready; 2 blocked';
    final summary = SupportBundlePreviewSummary.fromText(bundleText);
    final triageSection = SupportBundlePreviewDocument.fromText(
      bundleText,
    ).sections.single;
    final copiedSections = <String>[];
    final savedSections = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewSummaryDetails(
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
      find.text('Triage: 1 action needs attention | 1 warning'),
      findsOneWidget,
    );
    expect(find.text('Start with: Fix runtime packaging'), findsOneWidget);
    expect(find.text('Next actions (1 item)'), findsOneWidget);
    expect(find.text('Warnings (1 item)'), findsOneWidget);
    expect(find.text('Fix runtime packaging'), findsOneWidget);
    expect(find.text('Capabilities: 1 ready; 2 blocked'), findsOneWidget);
    expect(find.text('Copy triage'), findsOneWidget);
    expect(find.text('Save triage'), findsOneWidget);

    await tester.tap(find.text('Copy triage'));
    await tester.tap(find.text('Save triage'));

    expect(copiedSections, ['Triage:$bundleText']);
    expect(savedSections, copiedSections);
  });

  test('detects when a summary has visible details', () {
    expect(
      hasSupportBundlePreviewSummaryDetails(
        SupportBundlePreviewSummary.fromText('redacted: true'),
      ),
      isFalse,
    );
    expect(
      hasSupportBundlePreviewSummaryDetails(
        SupportBundlePreviewSummary.fromText(
          '## Chat diagnostics\n'
          'runMode: Text\n'
          'runCanRun: true',
        ),
      ),
      isTrue,
    );
  });
}
