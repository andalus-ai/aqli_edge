import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/media_cache_diagnostics.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview_actions.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview_document.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview_extractors.dart';

void main() {
  group('support bundle preview extractors', () {
    test('extracts generated time and section field values', () {
      final document = SupportBundlePreviewDocument.fromText(
        'generatedAt: 2026-06-07T01:02:03.000Z\n'
        '\n'
        '## Runtime\n'
        'capabilities: 2 ready; 1 blocked\n'
        'capabilityNext: Rebuild native runtime\n'
        'empty: \n'
        'noneValue: none\n'
        '\n'
        '## Model\n'
        'nativeNext: Import model into app storage\n',
      );

      expect(
        supportBundlePreviewGeneratedAt(
          'generatedAt: 2026-06-07T01:02:03.000Z',
        ),
        '2026-06-07T01:02:03.000Z',
      );
      expect(
        supportBundlePreviewSectionValue(
          document,
          sectionTitle: 'runtime',
          field: 'capabilities',
        ),
        '2 ready; 1 blocked',
      );
      expect(
        supportBundlePreviewSectionValue(
          document,
          sectionTitle: 'runtime',
          field: 'empty',
        ),
        isNull,
      );
      expect(
        supportBundlePreviewSectionValue(
          document,
          sectionTitle: 'runtime',
          field: 'noneValue',
        ),
        isNull,
      );
      expect(
        supportBundlePreviewModelValue(document, 'nativeNext'),
        'Import model into app storage',
      );
    });

    test('extracts native smoke chat media and last-run values', () {
      final document = SupportBundlePreviewDocument.fromText(
        '## Native smoke\n'
        'summary: Failed: model blocked\n'
        'status: needs-attention\n'
        '\n'
        '## Chat diagnostics\n'
        'runMode: Text\n'
        'runCanRun: false\n'
        'runBlockReason: Model not ready\n'
        '\n'
        '## Media cache diagnostics\n'
        'sttAudioCacheStatus: STT audio cache: 1 active, 2 old (12 B)\n'
        'sttAudioCanClean: true\n'
        'sttAudioCleanup: Clean 2 old STT audio entries (8 B)\n'
        'sttAudioCleaning: false\n'
        '\n'
        '## Last native run\n'
        'tokenizer: import tokenizer.json',
      );

      expect(
        supportBundlePreviewNativeSmokeSummary(document),
        'Failed: model blocked',
      );
      expect(
        supportBundlePreviewNativeSmokeValue(document, 'status'),
        'needs-attention',
      );
      expect(
        supportBundlePreviewChatDiagnosticsValue(document, 'runMode'),
        'Text',
      );
      expect(
        supportBundlePreviewBool(
          supportBundlePreviewChatDiagnosticsValue(document, 'runCanRun'),
        ),
        isFalse,
      );
      expect(
        supportBundlePreviewLastNativeRunValue(document, 'tokenizer'),
        'import tokenizer.json',
      );

      final media = supportBundlePreviewMediaCacheItemFromDiagnostics(
        document,
        sttAudioMediaCacheFields,
      );
      expect(media.status, 'STT audio cache: 1 active, 2 old (12 B)');
      expect(media.canClean, isTrue);
      expect(media.cleaning, isFalse);
      expect(
        media.label,
        'STT audio cache: 1 active, 2 old (12 B); '
        'cleanup available: Clean 2 old STT audio entries (8 B)',
      );
    });

    test('extracts saved triage action items by tone', () {
      final document = SupportBundlePreviewDocument.fromText(
        '## Triage\n'
        'summary: Triage: 1 action needs attention | 1 warning\n'
        'first: Start with: Fix runtime packaging\n'
        'actions[1]: Fix runtime packaging\n'
        'warnings[1]: Review native capabilities\n'
        'status[1]: Chat run ready\n'
        'notes[1]: Native smoke skipped\n',
      );

      expect(
        supportBundlePreviewTriageValue(document, 'summary'),
        'Triage: 1 action needs attention | 1 warning',
      );
      expect(
        supportBundlePreviewTriageValue(document, 'first'),
        'Start with: Fix runtime packaging',
      );

      final items = supportBundlePreviewTriageActionItems(document);
      expect(items.map((item) => item.label), [
        'Fix runtime packaging',
        'Review native capabilities',
        'Chat run ready',
        'Native smoke skipped',
      ]);
      expect(items.map((item) => item.tone), [
        SupportBundlePreviewActionTone.action,
        SupportBundlePreviewActionTone.warning,
        SupportBundlePreviewActionTone.status,
        SupportBundlePreviewActionTone.neutral,
      ]);
      expect(
        supportBundlePreviewTriageActionToneForKey('unknown'),
        SupportBundlePreviewActionTone.neutral,
      );
    });
  });
}
