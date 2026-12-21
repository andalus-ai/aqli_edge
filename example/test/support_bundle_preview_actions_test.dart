import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview_actions.dart';

void main() {
  group('support bundle preview actions', () {
    test('formats group counts and titles', () {
      final empty = SupportBundlePreviewActionGroup(
        title: 'Next actions',
        tone: SupportBundlePreviewActionTone.action,
        items: const [],
      );
      final single = SupportBundlePreviewActionGroup(
        title: 'Warnings',
        tone: SupportBundlePreviewActionTone.warning,
        items: const [
          SupportBundlePreviewActionItem(
            label: 'Review runtime packaging',
            tone: SupportBundlePreviewActionTone.warning,
          ),
        ],
      );
      final multiple = SupportBundlePreviewActionGroup(
        title: 'Status',
        tone: SupportBundlePreviewActionTone.status,
        items: const [
          SupportBundlePreviewActionItem(
            label: 'Runtime ready',
            tone: SupportBundlePreviewActionTone.status,
          ),
          SupportBundlePreviewActionItem(
            label: 'Model ready',
            tone: SupportBundlePreviewActionTone.status,
          ),
        ],
      );

      expect(empty.countLabel, '0 items');
      expect(empty.titleWithCount, 'Next actions (0 items)');
      expect(single.countLabel, '1 item');
      expect(single.titleWithCount, 'Warnings (1 item)');
      expect(multiple.countLabel, '2 items');
      expect(multiple.titleWithCount, 'Status (2 items)');
    });

    test('keeps primary candidate metadata on action items', () {
      const item = SupportBundlePreviewActionItem(
        label: 'Native smoke next',
        tone: SupportBundlePreviewActionTone.action,
        primaryCandidate: false,
      );

      expect(item.label, 'Native smoke next');
      expect(item.tone, SupportBundlePreviewActionTone.action);
      expect(item.primaryCandidate, isFalse);
    });
  });
}
