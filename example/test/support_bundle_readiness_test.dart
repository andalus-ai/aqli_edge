import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_readiness.dart';

void main() {
  group('support bundle readiness', () {
    test('returns null when no readiness signals are present', () {
      expect(
        summarizeSupportBundleReadiness(const SupportBundleReadinessInput()),
        isNull,
      );
    });

    test('summarizes mixed readiness signals as typed items', () {
      final summary = summarizeSupportBundleReadiness(
        const SupportBundleReadinessInput(
          runtimeCapabilitiesSummary:
              '2 ready; 0 blocked; ready=litert/text,onnx/tts (2 total)',
          modelNativeNextStep: 'Import sandbox to grant native file access',
          chatRunMode: 'Text',
          chatCanRun: false,
          mediaCacheEntries: [
            SupportBundleReadinessMediaCacheEntry(
              canClean: true,
              cleaning: false,
            ),
          ],
        ),
      );

      expect(summary, isNotNull);
      expect(
        summary!.label,
        'Readiness: runtime ready | model needs work | chat blocked | '
        'media cleanup available',
      );
      expect(summary.items.map((item) => item.area), [
        'runtime',
        'model',
        'chat',
        'media',
      ]);
      expect(summary.items.map((item) => item.tone), [
        SupportBundleReadinessTone.ready,
        SupportBundleReadinessTone.warning,
        SupportBundleReadinessTone.blocked,
        SupportBundleReadinessTone.warning,
      ]);
    });

    test('prefers explicit runtime next step over ready-looking summary', () {
      final summary = summarizeSupportBundleReadiness(
        const SupportBundleReadinessInput(
          runtimeCapabilitiesSummary:
              '2 ready; 0 blocked; ready=litert/text,onnx/tts (2 total)',
          runtimeCapabilityNextStep: 'Run mobile builder with LiteRT enabled',
        ),
      );

      expect(summary?.label, 'Readiness: runtime blocked');
      expect(summary?.items.single.tone, SupportBundleReadinessTone.blocked);
    });

    test('maps native smoke status into model readiness', () {
      final readySummary = summarizeSupportBundleReadiness(
        const SupportBundleReadinessInput(nativeSmokeStatus: 'passed'),
      );
      final blockedSummary = summarizeSupportBundleReadiness(
        const SupportBundleReadinessInput(nativeSmokeStatus: 'needs-attention'),
      );
      final uncheckedSummary = summarizeSupportBundleReadiness(
        const SupportBundleReadinessInput(nativeSmokeStatus: 'pending'),
      );

      expect(readySummary?.label, 'Readiness: model ready');
      expect(readySummary?.items.single.tone, SupportBundleReadinessTone.ready);
      expect(blockedSummary?.label, 'Readiness: model blocked');
      expect(
        blockedSummary?.items.single.tone,
        SupportBundleReadinessTone.blocked,
      );
      expect(uncheckedSummary?.label, 'Readiness: model unchecked');
      expect(
        uncheckedSummary?.items.single.tone,
        SupportBundleReadinessTone.neutral,
      );
    });

    test('detects blocked capability summaries conservatively', () {
      expect(
        hasBlockedRuntimeCapabilities('2 ready; 0 blocked (2 total)'),
        isFalse,
      );
      expect(
        hasBlockedRuntimeCapabilities('1 ready; 5 blocked (6 total)'),
        isTrue,
      );
      expect(hasBlockedRuntimeCapabilities('blocked=litert/text'), isFalse);
      expect(hasBlockedRuntimeCapabilities(null), isFalse);
    });
  });
}
