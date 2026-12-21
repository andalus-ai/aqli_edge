import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';

void main() {
  group('support bundle preview triage actions', () {
    test('reuses computed action collections across getter calls', () {
      const input = SupportBundlePreviewTriageInput(
        runtimeCapabilityNextStep: 'Rebuild mobile runtime',
      );
      final actions = SupportBundlePreviewTriageActions(
        input: input,
        labels: SupportBundlePreviewTriageLabels(input),
      );

      expect(
        identical(actions.computedActionItems, actions.computedActionItems),
        isTrue,
      );
      expect(identical(actions.actionItems, actions.actionItems), isTrue);
      expect(identical(actions.actionGroups, actions.actionGroups), isTrue);
    });

    test('falls back to explicit action items when no live labels exist', () {
      const input = SupportBundlePreviewTriageInput(
        explicitActionItems: [
          SupportBundlePreviewActionItem(
            label: 'Fix runtime packaging',
            tone: SupportBundlePreviewActionTone.action,
          ),
          SupportBundlePreviewActionItem(
            label: 'Native smoke passed',
            tone: SupportBundlePreviewActionTone.neutral,
          ),
        ],
      );
      final actions = SupportBundlePreviewTriageActions(
        input: input,
        labels: SupportBundlePreviewTriageLabels(input),
      );

      expect(actions.computedActionItems, isEmpty);
      expect(actions.actionItems.map((item) => item.label), [
        'Fix runtime packaging',
        'Native smoke passed',
      ]);
      expect(actions.actionGroups.map((group) => group.title), [
        'Next actions',
        'Notes',
      ]);
      expect(actions.primaryActionItem?.label, 'Fix runtime packaging');
    });

    test('prefers live computed actions over saved explicit actions', () {
      const input = SupportBundlePreviewTriageInput(
        runtimeCapabilityNextStep: 'Rebuild mobile runtime',
        explicitActionItems: [
          SupportBundlePreviewActionItem(
            label: 'Stale saved action',
            tone: SupportBundlePreviewActionTone.action,
          ),
        ],
      );
      final actions = SupportBundlePreviewTriageActions(
        input: input,
        labels: SupportBundlePreviewTriageLabels(input),
      );

      expect(actions.computedActionItems, hasLength(1));
      expect(actions.actionItems.map((item) => item.label), [
        'Capability next: Rebuild mobile runtime',
      ]);
      expect(
        actions.primaryActionItem?.label,
        actions.actionItems.single.label,
      );
    });

    test(
      'uses primary candidate metadata for native smoke action priority',
      () {
        const input = SupportBundlePreviewTriageInput(
          nativeSmokeNextStep: 'Resolve blocked native smoke action',
          nativeSmokeRuntimeNextStep: 'Rebuild mobile runtime',
          nativeSmokeReadinessNextStep: 'Import model into app storage',
        );
        final actions = SupportBundlePreviewTriageActions(
          input: input,
          labels: SupportBundlePreviewTriageLabels(input),
        );

        expect(
          actions.actionItemCount(SupportBundlePreviewActionTone.action),
          3,
        );
        expect(
          actions.actionGroups.single.titleWithCount,
          'Next actions (3 items)',
        );
        expect(actions.actionGroups.single.items.map((item) => item.label), [
          'Native smoke next: Resolve blocked native smoke action',
          'Native smoke runtime next: Rebuild mobile runtime',
          'Native smoke readiness next: Import model into app storage',
        ]);
        expect(
          actions.primaryActionItem?.label,
          'Native smoke runtime next: Rebuild mobile runtime',
        );
      },
    );

    test('classifies runtime and input recovery tones', () {
      const input = SupportBundlePreviewTriageInput(
        runtimeCapabilitiesSummary: '1 ready; 2 blocked',
        lastNativeRunInputRecovery: 'Recovered input is still not readable',
      );
      final actions = SupportBundlePreviewTriageActions(
        input: input,
        labels: SupportBundlePreviewTriageLabels(input),
      );

      expect(actions.actionItemCount(SupportBundlePreviewActionTone.action), 1);
      expect(
        actions.actionItemCount(SupportBundlePreviewActionTone.warning),
        1,
      );
      expect(actions.actionGroups.map((group) => group.title), [
        'Next actions',
        'Warnings',
      ]);
      expect(
        actions.primaryActionItem?.label,
        'Last native run input recovery: Recovered input is still not readable',
      );
      expect(
        actions.primaryWarningItem?.label,
        'Capabilities: 1 ready; 2 blocked',
      );
    });
  });
}
