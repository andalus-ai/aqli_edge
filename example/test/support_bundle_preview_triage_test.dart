import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';

void main() {
  group('support bundle preview triage', () {
    test('reuses label and action delegates across getter calls', () {
      final triage = SupportBundlePreviewTriage(
        const SupportBundlePreviewTriageInput(
          runtimeCapabilitiesSummary: '2 ready; 0 blocked',
        ),
      );

      expect(identical(triage.labels, triage.labels), isTrue);
      expect(identical(triage.actions, triage.actions), isTrue);
      expect(identical(triage.actions.labels, triage.labels), isTrue);
    });

    test('uses saved triage when no live signals are available', () {
      final triage = SupportBundlePreviewTriage(
        const SupportBundlePreviewTriageInput(
          explicitTriageLabel: 'Triage: 1 action needs attention',
          explicitPrimaryTriageLabel: 'Start with: Fix runtime packaging',
          explicitActionItems: [
            SupportBundlePreviewActionItem(
              label: 'Fix runtime packaging',
              tone: SupportBundlePreviewActionTone.action,
            ),
          ],
        ),
      );

      expect(triage.triageLabel, 'Triage: 1 action needs attention');
      expect(triage.actionCount, 1);
      expect(triage.statusCount, 0);
      expect(triage.primaryActionLabel, 'Start with: Fix runtime packaging');
      expect(triage.primaryTriageLabel, triage.primaryActionLabel);
      expect(
        triage.actionGroups.single.titleWithCount,
        'Next actions (1 item)',
      );
    });

    test('keeps blocked runtime capabilities as warning-only triage', () {
      final triage = SupportBundlePreviewTriage(
        const SupportBundlePreviewTriageInput(
          runtimeCapabilitiesSummary:
              '1 ready; 2 blocked; blocked=litert/text,onnx/stt',
        ),
      );

      expect(triage.actionCount, 0);
      expect(triage.warningCount, 1);
      expect(
        triage.triageLabel,
        'Triage: No actions need attention | 1 warning',
      );
      expect(triage.primaryActionItem, isNull);
      expect(
        triage.primaryTriageLabel,
        'Review first: Capabilities: 1 ready; 2 blocked; '
        'blocked=litert/text,onnx/stt',
      );
      expect(triage.actionGroups.single.title, 'Warnings');
    });

    test('includes direct FFI cache as a neutral runtime note', () {
      final triage = SupportBundlePreviewTriage(
        const SupportBundlePreviewTriageInput(
          runtimeDirectFfiCache:
              'open litert gemma-4-E2B-it.litertlm (opens 1, hits 2, releases 0)',
        ),
      );

      expect(
        triage.runtimeDirectFfiCacheLabel,
        'Direct FFI cache: open litert gemma-4-E2B-it.litertlm '
        '(opens 1, hits 2, releases 0)',
      );
      expect(triage.actionCount, 0);
      expect(triage.warningCount, 0);
      expect(triage.statusCount, 0);
      expect(triage.noteCount, 1);
      expect(triage.primaryTriageLabel, isNull);
      expect(triage.actionGroups.single.title, 'Notes');
    });

    test('prefers specific native smoke actions over generic next step', () {
      final triage = SupportBundlePreviewTriage(
        const SupportBundlePreviewTriageInput(
          nativeSmokeStatus: 'needs-attention',
          nativeSmokeSummary: 'Runtime linked, model blocked',
          nativeSmokeNextStep: 'Resolve blocked native smoke action',
          nativeSmokeRuntimeNextStep: 'Rebuild mobile runtime',
          nativeSmokeReadinessNextStep: 'Import model into app storage',
          nativeSmokeError: 'LiteRT delegate not ready',
        ),
      );

      expect(triage.actionCount, 4);
      expect(triage.warningCount, 1);
      expect(triage.noteCount, 1);
      expect(
        triage.primaryActionLabel,
        'Start with: Native smoke runtime next: Rebuild mobile runtime',
      );
      expect(triage.actionGroups.map((group) => group.title), [
        'Next actions',
        'Warnings',
        'Notes',
      ]);
      expect(triage.actionGroups.first.items.map((item) => item.label), [
        'Native smoke next: Resolve blocked native smoke action',
        'Native smoke runtime next: Rebuild mobile runtime',
        'Native smoke readiness next: Import model into app storage',
        'Native smoke error: LiteRT delegate not ready',
      ]);
    });

    test('includes media cache labels as status triage', () {
      final triage = SupportBundlePreviewTriage(
        const SupportBundlePreviewTriageInput(
          mediaCacheItems: [
            SupportBundlePreviewMediaCacheItem(
              title: 'STT audio cache',
              status: '1 active, 2 old',
              canClean: true,
              cleanup: 'Clean 2 old entries',
              cleaning: false,
            ),
          ],
        ),
      );

      expect(
        triage.mediaCacheItemLabel('STT audio cache'),
        'STT audio cache: 1 active, 2 old; '
        'cleanup available: Clean 2 old entries',
      );
      expect(triage.actionCount, 0);
      expect(triage.statusCount, 1);
      expect(triage.actionGroups.single.title, 'Status');
    });
  });
}
