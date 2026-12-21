import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_dialog_model.dart';

void main() {
  group('SupportBundlePreviewDialogModel', () {
    test('parses document summary and common sections once', () {
      final model = SupportBundlePreviewDialogModel.fromText(
        'Aqli Edge support bundle\n'
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Runtime\n'
        'capabilities: 1 ready; 1 blocked\n'
        '\n'
        '## Triage\n'
        'summary: Triage: 1 action needs attention\n'
        'first: Start with: Fix runtime packaging',
      );

      expect(model.hasSections, isTrue);
      expect(model.sections.map((section) => section.title), [
        'Metadata',
        'Runtime',
        'Triage',
      ]);
      expect(model.summary.generatedAt, '2026-06-02T03:04:05.000Z');
      expect(model.summary.runtimeCapabilitiesSummary, '1 ready; 1 blocked');
      expect(
        model.triageSection?.text,
        '## Triage\n'
        'summary: Triage: 1 action needs attention\n'
        'first: Start with: Fix runtime packaging',
      );
      expect(model.sectionNamed('runtime')?.title, 'Runtime');
      expect(model.sectionNamed('MISSING'), isNull);
    });

    test('handles empty support bundles', () {
      final model = SupportBundlePreviewDialogModel.fromText('');

      expect(model.hasSections, isFalse);
      expect(model.sections, isEmpty);
      expect(model.triageSection, isNull);
      expect(model.summary.generatedAt, 'unknown');
      expect(model.summary.lines, 0);
      expect(model.summary.bytes, 0);
    });
  });
}
