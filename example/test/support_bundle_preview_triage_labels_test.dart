import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';

void main() {
  group('support bundle preview triage labels', () {
    test('formats prefixed labels only when source text is present', () {
      expect(
        supportBundlePreviewPrefixedLabel('Capability next', ' rebuild '),
        'Capability next: rebuild',
      );
      expect(supportBundlePreviewPrefixedLabel('Capability next', ''), isNull);
      expect(
        supportBundlePreviewPrefixedLabel('Capability next', null),
        isNull,
      );
    });

    test('formats chat run labels for unchecked ready and blocked states', () {
      expect(
        SupportBundlePreviewTriageLabels(
          const SupportBundlePreviewTriageInput(chatRunMode: 'Text'),
        ).chatRunLabel,
        'Chat run: Text',
      );
      expect(
        SupportBundlePreviewTriageLabels(
          const SupportBundlePreviewTriageInput(
            chatRunMode: 'STT',
            chatCanRun: false,
          ),
        ).chatRunLabel,
        'Chat run: STT blocked',
      );
      expect(
        SupportBundlePreviewTriageLabels(
          const SupportBundlePreviewTriageInput(
            chatRunMode: 'Vision',
            chatCanRun: true,
          ),
        ).chatRunLabel,
        'Chat run: Vision ready',
      );
    });

    test('formats native smoke and status labels', () {
      final labels = SupportBundlePreviewTriageLabels(
        const SupportBundlePreviewTriageInput(
          nativeSmokeStatus: 'needs-attention',
          nativeSmokeSummary: 'Runtime linked, model blocked',
          nativeSmokeRuntimeNextStep: 'Rebuild mobile runtime',
          nativeSmokeReadinessNextStep: 'Import model into app storage',
          nativeSmokeError: 'LiteRT delegate not ready',
        ),
      );

      expect(
        labels.nativeSmokeLabel,
        'Native smoke: Runtime linked, model blocked',
      );
      expect(
        labels.nativeSmokeStatusLabel,
        'Native smoke status: needs attention',
      );
      expect(
        labels.nativeSmokeRuntimeNextStepLabel,
        'Native smoke runtime next: Rebuild mobile runtime',
      );
      expect(
        labels.nativeSmokeReadinessNextStepLabel,
        'Native smoke readiness next: Import model into app storage',
      );
      expect(
        labels.nativeSmokeErrorLabel,
        'Native smoke error: LiteRT delegate not ready',
      );
    });

    test('formats tokenizer and media cache labels', () {
      final readyLabels = SupportBundlePreviewTriageLabels(
        const SupportBundlePreviewTriageInput(lastNativeRunTokenizer: 'ready'),
      );
      expect(readyLabels.lastNativeRunTokenizerNextStepLabel, isNull);
      expect(
        supportBundlePreviewLastNativeRunTokenizerNeedsAttention('ready'),
        isFalse,
      );

      final blockedLabels = SupportBundlePreviewTriageLabels(
        const SupportBundlePreviewTriageInput(
          lastNativeRunTokenizer: 'tokenizer-unresolved',
          mediaCacheItems: [
            SupportBundlePreviewMediaCacheItem(
              title: 'Vision image cache',
              status: 'imported image available',
              canClean: false,
              cleanup: 'No old imports',
              cleaning: false,
            ),
          ],
        ),
      );

      expect(
        supportBundlePreviewLastNativeRunTokenizerNeedsAttention(
          'tokenizer-unresolved',
        ),
        isTrue,
      );
      expect(
        blockedLabels.lastNativeRunTokenizerNextStepLabel,
        'Last native run tokenizer: tokenizer-unresolved',
      );
      expect(
        blockedLabels.mediaCacheItemLabel('Vision image cache'),
        'Vision image cache: imported image available; '
        'cleanup idle: No old imports',
      );
      expect(blockedLabels.mediaCacheItemLabel('STT audio cache'), isNull);
    });

    test('reuses resolved labels and keeps first media cache title match', () {
      final labels = SupportBundlePreviewTriageLabels(
        const SupportBundlePreviewTriageInput(
          runtimeCapabilityNextStep: 'Rebuild mobile runtime',
          mediaCacheItems: [
            SupportBundlePreviewMediaCacheItem(
              title: 'STT audio cache',
              canClean: false,
            ),
            SupportBundlePreviewMediaCacheItem(
              title: 'STT audio cache',
              status: 'second match should stay ignored',
              canClean: true,
            ),
          ],
        ),
      );

      expect(
        identical(
          labels.runtimeCapabilityNextStepLabel,
          labels.runtimeCapabilityNextStepLabel,
        ),
        isTrue,
      );
      expect(
        labels.mediaCacheItemLabel('STT audio cache'),
        'STT audio cache: unknown; cleanup idle',
      );
    });
  });
}
