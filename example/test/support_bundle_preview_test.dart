import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';

void main() {
  group('support bundle preview model', () {
    test('extracts metadata and markdown sections', () {
      final document = SupportBundlePreviewDocument.fromText(
        'Aqli Edge support bundle\n'
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        'redacted: true\n'
        '\n'
        '## Runtime\n'
        'runtime ready\n'
        '\n'
        '## Model\n'
        'model ready',
      );

      expect(document.sections.map((section) => section.title), [
        'Metadata',
        'Runtime',
        'Model',
      ]);
      expect(
        document.sections.first.text,
        '## Metadata\n'
        'Aqli Edge support bundle\n'
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        'redacted: true',
      );
      expect(document.sections[1].text, '## Runtime\nruntime ready');
      expect(document.sections[2].text, '## Model\nmodel ready');
    });

    test('keeps section text valid when body is empty', () {
      final document = SupportBundlePreviewDocument.fromText('## Runtime');

      expect(document.sections, hasLength(1));
      expect(document.sections.single.title, 'Runtime');
      expect(document.sections.single.body, isEmpty);
      expect(document.sections.single.text, '## Runtime');
    });

    test('summarizes generated time, lines, and byte size', () {
      final summary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        'redacted: true',
      );

      expect(summary.generatedAt, '2026-06-02T03:04:05.000Z');
      expect(summary.lines, 2);
      expect(summary.bytes, 52);
      expect(
        summary.label,
        'Generated: 2026-06-02T03:04:05.000Z | Lines: 2 | Size: 52 B',
      );
      expect(summary.runtimeCapabilitiesSummary, isNull);
      expect(summary.runtimeCapabilitiesLabel, isNull);
      expect(summary.runtimeCapabilityNextStep, isNull);
      expect(summary.runtimeCapabilityNextStepLabel, isNull);
      expect(summary.runtimeDirectFfiCache, isNull);
      expect(summary.runtimeDirectFfiCacheLabel, isNull);
      expect(summary.readinessSummary, isNull);
      expect(summary.readinessSummaryLabel, isNull);
      expect(summary.readinessItems, isEmpty);
      expect(summary.modelNativeNextStep, isNull);
      expect(summary.modelNativeNextStepLabel, isNull);
      expect(summary.modelAdapterNextStep, isNull);
      expect(summary.modelAdapterNextStepLabel, isNull);
      expect(summary.chatRunMode, isNull);
      expect(summary.chatCanRun, isNull);
      expect(summary.chatRunLabel, isNull);
      expect(summary.chatRunBlockReason, isNull);
      expect(summary.chatRunNextStepLabel, isNull);
      expect(summary.sttAudioBlockReason, isNull);
      expect(summary.sttAudioNextStepLabel, isNull);
      expect(summary.visionImageBlockReason, isNull);
      expect(summary.visionImageNextStepLabel, isNull);
      expect(summary.sttAudioCacheStatus, isNull);
      expect(summary.sttAudioCacheLabel, isNull);
      expect(summary.visionImageCacheStatus, isNull);
      expect(summary.visionImageCacheLabel, isNull);
      expect(summary.ttsPlaybackCacheStatus, isNull);
      expect(summary.ttsPlaybackCacheLabel, isNull);
      expect(summary.mediaCacheItems, isEmpty);
      expect(summary.lastNativeRunInputRecovery, isNull);
      expect(summary.lastNativeRunInputRecoveryLabel, isNull);
      expect(summary.lastNativeRunTokenizer, isNull);
      expect(summary.lastNativeRunTokenizerNextStepLabel, isNull);
      expect(summary.nativeSmokeStatus, isNull);
      expect(summary.nativeSmokeStatusLabel, isNull);
      expect(summary.nativeSmokeLabel, isNull);
      expect(summary.nativeSmokeNextStep, isNull);
      expect(summary.nativeSmokeNextStepLabel, isNull);
      expect(summary.nativeSmokeRuntimeNextStep, isNull);
      expect(summary.nativeSmokeRuntimeNextStepLabel, isNull);
      expect(summary.nativeSmokeReadinessNextStep, isNull);
      expect(summary.nativeSmokeReadinessNextStepLabel, isNull);
      expect(summary.nativeSmokeError, isNull);
      expect(summary.nativeSmokeErrorLabel, isNull);
      expect(summary.actionCount, 0);
      expect(summary.statusCount, 0);
      expect(summary.warningCount, 0);
      expect(summary.noteCount, 0);
      expect(summary.triageLabel, isNull);
      expect(summary.primaryActionItem, isNull);
      expect(summary.primaryWarningItem, isNull);
      expect(summary.primaryTriageItem, isNull);
      expect(summary.primaryActionLabel, isNull);
      expect(summary.primaryTriageLabel, isNull);
      expect(summary.actionItems, isEmpty);
      expect(summary.actionGroups, isEmpty);
    });

    test('uses unknown generated time for plain text', () {
      final summary = SupportBundlePreviewSummary.fromText('redacted: true');

      expect(summary.generatedAt, 'unknown');
      expect(summary.lines, 1);
      expect(summary.label, 'Generated: unknown | Lines: 1 | Size: 14 B');
    });

    test('uses saved triage section when source sections are absent', () {
      final summary = SupportBundlePreviewSummary.fromText(
        '## Triage\n'
        'summary: Triage: 2 actions need attention | 1 warning | '
        '1 status item | 1 note\n'
        'first: Start with: Fix runtime packaging\n'
        'counts: actions=2 warnings=1 status=1 notes=1\n'
        'actions: 2 items\n'
        'actions[1]: Fix runtime packaging\n'
        'actions[2]: Import selected model\n'
        'warnings: 1 item\n'
        'warnings[1]: Capabilities: 1 ready; 2 blocked\n'
        'status: 1 item\n'
        'status[1]: Chat run: Text ready\n'
        'notes: 1 item\n'
        'notes[1]: Native smoke: Passed',
      );

      expect(
        summary.triageLabel,
        'Triage: 2 actions need attention | 1 warning | 1 status item | 1 note',
      );
      expect(
        summary.explicitPrimaryTriageLabel,
        'Start with: Fix runtime packaging',
      );
      expect(summary.primaryActionLabel, 'Start with: Fix runtime packaging');
      expect(summary.primaryTriageLabel, summary.primaryActionLabel);
      expect(summary.actionCount, 2);
      expect(summary.warningCount, 1);
      expect(summary.statusCount, 1);
      expect(summary.noteCount, 1);
      expect(summary.actionGroups.map((group) => group.title), [
        'Next actions',
        'Warnings',
        'Status',
        'Notes',
      ]);
      expect(summary.actionGroups.map((group) => group.countLabel), [
        '2 items',
        '1 item',
        '1 item',
        '1 item',
      ]);
      expect(summary.actionGroups.first.items.map((item) => item.label), [
        'Fix runtime packaging',
        'Import selected model',
      ]);
      expect(
        summary.actionGroups[1].items.single.label,
        'Capabilities: 1 ready; 2 blocked',
      );
      expect(
        summary.actionGroups[2].items.single.label,
        'Chat run: Text ready',
      );
      expect(
        summary.actionGroups[3].items.single.label,
        'Native smoke: Passed',
      );
    });

    test('extracts native smoke summary from section body', () {
      final summary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Native smoke\n'
        'summary: Passed: native runtime and model readiness\n'
        'status: passed\n'
        'next: Run selected model\n'
        'target: litert/text memory bridge',
      );

      expect(summary.nativeSmokeStatus, 'passed');
      expect(summary.nativeSmokeStatusLabel, 'Native smoke status: passed');
      expect(
        summary.nativeSmokeSummary,
        'Passed: native runtime and model readiness',
      );
      expect(
        summary.nativeSmokeLabel,
        'Native smoke: Passed: native runtime and model readiness',
      );
      expect(summary.nativeSmokeNextStep, 'Run selected model');
      expect(
        summary.nativeSmokeNextStepLabel,
        'Native smoke next: Run selected model',
      );
      expect(summary.actionCount, 1);
      expect(summary.statusCount, 1);
      expect(summary.warningCount, 0);
      expect(summary.noteCount, 1);
      expect(
        summary.triageLabel,
        'Triage: 1 action needs attention | 1 status item | 1 note',
      );
      expect(
        summary.primaryActionLabel,
        'Start with: Native smoke next: Run selected model',
      );
      expect(summary.primaryTriageLabel, summary.primaryActionLabel);
      expect(summary.actionGroups.map((group) => group.title), [
        'Next actions',
        'Status',
        'Notes',
      ]);
      expect(summary.actionGroups.map((group) => group.count), [1, 1, 1]);
      expect(summary.actionGroups.map((group) => group.countLabel), [
        '1 item',
        '1 item',
        '1 item',
      ]);
      expect(summary.actionGroups.map((group) => group.titleWithCount), [
        'Next actions (1 item)',
        'Status (1 item)',
        'Notes (1 item)',
      ]);
      expect(summary.actionGroups.map((group) => group.tone), [
        SupportBundlePreviewActionTone.action,
        SupportBundlePreviewActionTone.status,
        SupportBundlePreviewActionTone.neutral,
      ]);
      expect(summary.actionGroups.first.items.map((item) => item.label), [
        'Native smoke next: Run selected model',
      ]);
    });

    test('extracts native smoke runtime, readiness, and error details', () {
      final summary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Native smoke\n'
        'summary: Failed: runtime ready but model blocked\n'
        'status: needs-attention\n'
        'next: Resolve the blocked action, then rerun native smoke test\n'
        'runtimeNext: Run the mobile builder with litert enabled\n'
        'readinessNext: Import selected model into app storage\n'
        'error: LiteRT-LM container scan failed',
      );

      expect(
        summary.nativeSmokeRuntimeNextStep,
        'Run the mobile builder with litert enabled',
      );
      expect(
        summary.nativeSmokeRuntimeNextStepLabel,
        'Native smoke runtime next: Run the mobile builder with litert enabled',
      );
      expect(
        summary.nativeSmokeReadinessNextStep,
        'Import selected model into app storage',
      );
      expect(
        summary.nativeSmokeReadinessNextStepLabel,
        'Native smoke readiness next: Import selected model into app storage',
      );
      expect(summary.nativeSmokeError, 'LiteRT-LM container scan failed');
      expect(
        summary.nativeSmokeErrorLabel,
        'Native smoke error: LiteRT-LM container scan failed',
      );
      expect(summary.actionCount, 4);
      expect(summary.statusCount, 0);
      expect(summary.warningCount, 1);
      expect(summary.noteCount, 1);
      expect(
        summary.triageLabel,
        'Triage: 4 actions need attention | 1 warning | 1 note',
      );
      expect(
        summary.primaryActionLabel,
        'Start with: Native smoke runtime next: Run the mobile builder with litert enabled',
      );
      expect(summary.primaryTriageLabel, summary.primaryActionLabel);
      expect(summary.actionGroups.first.items.map((item) => item.label), [
        'Native smoke next: Resolve the blocked action, then rerun native smoke test',
        'Native smoke runtime next: Run the mobile builder with litert enabled',
        'Native smoke readiness next: Import selected model into app storage',
        'Native smoke error: LiteRT-LM container scan failed',
      ]);
      expect(summary.actionGroups.map((group) => group.title), [
        'Next actions',
        'Warnings',
        'Notes',
      ]);
      expect(summary.actionGroups[1].items.map((item) => item.label), [
        'Native smoke status: needs attention',
      ]);
      expect(
        summary.actionGroups[1].tone,
        SupportBundlePreviewActionTone.warning,
      );
    });

    test('extracts runtime capability summary from runtime section', () {
      final summary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Runtime\n'
        'runtime: ready\n'
        'capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
        'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
        '(6 total)\n'
        'capabilityNext: litert/text: Replace invalid LiteRT native library '
        'libtensorflowlite_c.dylib, then rerun ./scripts/run-build-mobile.sh\n'
        'directFfiCache: open litert gemma-4-E2B-it.litertlm '
        '(opens 1, hits 2, releases 0)',
      );

      expect(
        summary.runtimeCapabilitiesSummary,
        '1 ready; 5 blocked; ready=onnx/tts; '
        'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
        '(6 total)',
      );
      expect(
        summary.runtimeCapabilitiesLabel,
        'Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
        'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
        '(6 total)',
      );
      expect(
        summary.runtimeCapabilityNextStep,
        'litert/text: Replace invalid LiteRT native library '
        'libtensorflowlite_c.dylib, then rerun ./scripts/run-build-mobile.sh',
      );
      expect(
        summary.runtimeCapabilityNextStepLabel,
        'Capability next: litert/text: Replace invalid LiteRT native library '
        'libtensorflowlite_c.dylib, then rerun ./scripts/run-build-mobile.sh',
      );
      expect(
        summary.runtimeDirectFfiCache,
        'open litert gemma-4-E2B-it.litertlm (opens 1, hits 2, releases 0)',
      );
      expect(
        summary.runtimeDirectFfiCacheLabel,
        'Direct FFI cache: open litert gemma-4-E2B-it.litertlm '
        '(opens 1, hits 2, releases 0)',
      );
      expect(summary.actionCount, 1);
      expect(summary.statusCount, 0);
      expect(summary.warningCount, 1);
      expect(summary.noteCount, 1);
      expect(
        summary.triageLabel,
        'Triage: 1 action needs attention | 1 warning | 1 note',
      );
      expect(summary.actionGroups.map((group) => group.title), [
        'Next actions',
        'Warnings',
        'Notes',
      ]);
      expect(summary.actionGroups.first.items.map((item) => item.label), [
        'Capability next: litert/text: Replace invalid LiteRT native library '
            'libtensorflowlite_c.dylib, then rerun ./scripts/run-build-mobile.sh',
      ]);
      expect(summary.actionGroups[1].items.map((item) => item.label), [
        'Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
            'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
            '(6 total)',
      ]);
      expect(summary.primaryTriageLabel, summary.primaryActionLabel);
    });

    test('keeps ready runtime capability summary as status', () {
      final summary = SupportBundlePreviewSummary.fromText(
        '## Runtime\n'
        'capabilities: 2 ready; 0 blocked; ready=litert/text,onnx/tts '
        '(2 total)',
      );

      expect(summary.actionCount, 0);
      expect(summary.statusCount, 1);
      expect(summary.warningCount, 0);
      expect(summary.noteCount, 0);
      expect(summary.primaryWarningItem, isNull);
      expect(summary.primaryTriageItem, isNull);
      expect(summary.primaryTriageLabel, isNull);
      expect(
        summary.triageLabel,
        'Triage: No actions need attention | 1 status item',
      );
      expect(summary.actionGroups.map((group) => group.title), ['Status']);
      expect(summary.actionGroups.single.items.map((item) => item.label), [
        'Capabilities: 2 ready; 0 blocked; ready=litert/text,onnx/tts '
            '(2 total)',
      ]);
    });

    test('summarizes readiness signals without changing triage items', () {
      final summary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Runtime\n'
        'capabilities: 2 ready; 0 blocked; ready=litert/text,onnx/tts '
        '(2 total)\n'
        '\n'
        '## Model\n'
        'nativeNext: Import sandbox to grant native file access\n'
        '\n'
        '## Chat diagnostics\n'
        'runMode: Text\n'
        'runCanRun: false\n'
        '\n'
        '## Media cache diagnostics\n'
        'sttAudioCanClean: true\n'
        'sttAudioCleaning: false',
      );

      expect(
        summary.readinessSummaryLabel,
        'Readiness: runtime ready | model needs work | chat blocked | '
        'media cleanup available',
      );
      expect(summary.readinessItems.map((item) => item.area), [
        'runtime',
        'model',
        'chat',
        'media',
      ]);
      expect(summary.actionCount, 2);
      expect(summary.statusCount, 2);
      expect(summary.warningCount, 0);
      expect(
        summary.triageLabel,
        'Triage: 2 actions need attention | 2 status items',
      );
      expect(
        summary.actionItems.map((item) => item.label),
        isNot(contains(summary.readinessSummaryLabel)),
      );
    });

    test(
      'uses runtime capability warning as primary triage without actions',
      () {
        final summary = SupportBundlePreviewSummary.fromText(
          '## Runtime\n'
          'capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
          '(6 total)',
        );

        expect(summary.actionCount, 0);
        expect(summary.statusCount, 0);
        expect(summary.warningCount, 1);
        expect(summary.noteCount, 0);
        expect(
          summary.triageLabel,
          'Triage: No actions need attention | 1 warning',
        );
        expect(summary.primaryActionItem, isNull);
        expect(
          summary.primaryWarningItem?.label,
          'Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
          '(6 total)',
        );
        expect(
          summary.primaryTriageItem?.tone,
          SupportBundlePreviewActionTone.warning,
        );
        expect(
          summary.primaryTriageItem?.label,
          'Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
          '(6 total)',
        );
        expect(summary.primaryActionLabel, isNull);
        expect(
          summary.primaryTriageLabel,
          'Review first: Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
          '(6 total)',
        );
        expect(summary.actionGroups.map((group) => group.title), ['Warnings']);
      },
    );

    test('extracts chat run state from chat diagnostics section', () {
      final blockedSummary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Chat diagnostics\n'
        'runMode: STT\n'
        'sttAudioBlockReason: Import selected audio into app storage\n'
        'visionImageBlockReason: Select a readable image again\n'
        'runCanRun: false\n'
        'runBlockReason: Apply model path changes before running',
      );

      expect(blockedSummary.chatRunMode, 'STT');
      expect(blockedSummary.chatCanRun, isFalse);
      expect(blockedSummary.chatRunLabel, 'Chat run: STT blocked');
      expect(
        blockedSummary.chatRunBlockReason,
        'Apply model path changes before running',
      );
      expect(
        blockedSummary.chatRunNextStepLabel,
        'Chat next: Apply model path changes before running',
      );
      expect(
        blockedSummary.sttAudioBlockReason,
        'Import selected audio into app storage',
      );
      expect(
        blockedSummary.sttAudioNextStepLabel,
        'STT audio next: Import selected audio into app storage',
      );
      expect(
        blockedSummary.visionImageBlockReason,
        'Select a readable image again',
      );
      expect(
        blockedSummary.visionImageNextStepLabel,
        'Vision image next: Select a readable image again',
      );
      expect(blockedSummary.actionCount, 4);
      expect(blockedSummary.statusCount, 0);
      expect(blockedSummary.warningCount, 0);
      expect(blockedSummary.noteCount, 0);
      expect(blockedSummary.triageLabel, 'Triage: 4 actions need attention');
      expect(
        blockedSummary.primaryActionLabel,
        'Start with: Chat next: Apply model path changes before running',
      );
      expect(
        blockedSummary.primaryTriageLabel,
        blockedSummary.primaryActionLabel,
      );
      expect(blockedSummary.actionItems.map((item) => item.label), [
        'Chat run: STT blocked',
        'Chat next: Apply model path changes before running',
        'STT audio next: Import selected audio into app storage',
        'Vision image next: Select a readable image again',
      ]);
      expect(blockedSummary.actionItems.map((item) => item.tone), [
        SupportBundlePreviewActionTone.action,
        SupportBundlePreviewActionTone.action,
        SupportBundlePreviewActionTone.action,
        SupportBundlePreviewActionTone.action,
      ]);
      expect(blockedSummary.actionGroups.map((group) => group.title), [
        'Next actions',
      ]);
      expect(blockedSummary.actionGroups.single.count, 4);
      expect(blockedSummary.actionGroups.single.countLabel, '4 items');
      expect(
        blockedSummary.actionGroups.single.titleWithCount,
        'Next actions (4 items)',
      );
      expect(
        blockedSummary.actionGroups.single.items.map((item) => item.label),
        [
          'Chat run: STT blocked',
          'Chat next: Apply model path changes before running',
          'STT audio next: Import selected audio into app storage',
          'Vision image next: Select a readable image again',
        ],
      );

      final readySummary = SupportBundlePreviewSummary.fromText(
        '## Chat diagnostics\n'
        'runMode: Text\n'
        'runCanRun: true',
      );

      expect(readySummary.chatRunLabel, 'Chat run: Text ready');
      expect(readySummary.chatRunNextStepLabel, isNull);
      expect(readySummary.sttAudioNextStepLabel, isNull);
      expect(readySummary.visionImageNextStepLabel, isNull);
      expect(readySummary.actionCount, 0);
      expect(readySummary.statusCount, 1);
      expect(readySummary.warningCount, 0);
      expect(readySummary.noteCount, 0);
      expect(
        readySummary.triageLabel,
        'Triage: No actions need attention | 1 status item',
      );
      expect(readySummary.primaryActionItem, isNull);
      expect(readySummary.primaryWarningItem, isNull);
      expect(readySummary.primaryTriageItem, isNull);
      expect(readySummary.primaryActionLabel, isNull);
      expect(readySummary.primaryTriageLabel, isNull);
      expect(readySummary.actionItems.map((item) => item.label), [
        'Chat run: Text ready',
      ]);
      expect(readySummary.actionItems.map((item) => item.tone), [
        SupportBundlePreviewActionTone.status,
      ]);
      expect(readySummary.actionGroups.map((group) => group.title), ['Status']);
      expect(readySummary.actionGroups.single.count, 1);
      expect(
        readySummary.actionGroups.single.titleWithCount,
        'Status (1 item)',
      );
      expect(readySummary.actionGroups.single.items.map((item) => item.label), [
        'Chat run: Text ready',
      ]);
    });

    test('summarizes media cache diagnostics as status items', () {
      final summary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Media cache diagnostics\n'
        'sttAudioCacheStatus: STT audio cache: 1 active, 2 old (12 B)\n'
        'sttAudioCanClean: true\n'
        'sttAudioCleanup: Clean 2 old STT audio entries (8 B)\n'
        'sttAudioCleaning: false\n'
        'visionImageCacheStatus: Vision image cache: 1 active, 0 old (4 B)\n'
        'visionImageCanClean: false\n'
        'visionImageCleanup: No old Vision image imports\n'
        'visionImageCleaning: false\n'
        'ttsPlaybackCacheStatus: TTS playback cache: empty\n'
        'ttsPlaybackCanClean: false\n'
        'ttsPlaybackCleanup: No old TTS playback audio\n'
        'ttsPlaybackCleaning: true',
      );

      expect(
        summary.sttAudioCacheStatus,
        'STT audio cache: 1 active, 2 old (12 B)',
      );
      expect(summary.sttAudioCanClean, isTrue);
      expect(summary.sttAudioCleanup, 'Clean 2 old STT audio entries (8 B)');
      expect(summary.sttAudioCleaning, isFalse);
      expect(
        summary.sttAudioCacheLabel,
        'STT audio cache: 1 active, 2 old (12 B); '
        'cleanup available: Clean 2 old STT audio entries (8 B)',
      );
      expect(
        summary.visionImageCacheLabel,
        'Vision image cache: 1 active, 0 old (4 B); '
        'cleanup idle: No old Vision image imports',
      );
      expect(
        summary.ttsPlaybackCacheLabel,
        'TTS playback cache: empty; cleanup running',
      );
      expect(summary.mediaCacheItems.map((item) => item.title), [
        'STT audio cache',
        'Vision image cache',
        'TTS playback cache',
      ]);
      expect(summary.mediaCacheItems.map((item) => item.canClean), [
        true,
        false,
        false,
      ]);
      expect(summary.mediaCacheItems.last.cleaning, isTrue);
      expect(summary.actionCount, 0);
      expect(summary.statusCount, 3);
      expect(summary.warningCount, 0);
      expect(summary.noteCount, 0);
      expect(
        summary.triageLabel,
        'Triage: No actions need attention | 3 status items',
      );
      expect(summary.primaryActionItem, isNull);
      expect(summary.primaryWarningItem, isNull);
      expect(summary.primaryTriageItem, isNull);
      expect(summary.primaryTriageLabel, isNull);
      expect(summary.actionGroups.map((group) => group.title), ['Status']);
      expect(summary.actionGroups.single.items.map((item) => item.label), [
        'STT audio cache: 1 active, 2 old (12 B); '
            'cleanup available: Clean 2 old STT audio entries (8 B)',
        'Vision image cache: 1 active, 0 old (4 B); '
            'cleanup idle: No old Vision image imports',
        'TTS playback cache: empty; cleanup running',
      ]);
      expect(summary.actionGroups.single.items.map((item) => item.tone), [
        SupportBundlePreviewActionTone.status,
        SupportBundlePreviewActionTone.status,
        SupportBundlePreviewActionTone.status,
      ]);
    });

    test('keeps media cache title for unlabelled custom status text', () {
      final summary = SupportBundlePreviewSummary.fromText(
        '## Media cache diagnostics\n'
        'sttAudioCacheStatus: imported entries available\n'
        'sttAudioCanClean: false\n'
        'sttAudioCleanup: No old STT audio imports\n'
        'sttAudioCleaning: false',
      );

      expect(
        summary.sttAudioCacheLabel,
        'STT audio cache: imported entries available; '
        'cleanup idle: No old STT audio imports',
      );
      expect(summary.statusCount, 1);
    });

    test('extracts last native run recovery and tokenizer triage', () {
      final recoveredSummary = SupportBundlePreviewSummary.fromText(
        '## Last native run\n'
        'inputRecovery: Recovered native input is readable after retry: '
        'image, readable, 4 B\n'
        'tokenizer: ready',
      );

      expect(
        recoveredSummary.lastNativeRunInputRecovery,
        'Recovered native input is readable after retry: image, readable, 4 B',
      );
      expect(
        recoveredSummary.lastNativeRunInputRecoveryLabel,
        'Last native run input recovery: Recovered native input is readable '
        'after retry: image, readable, 4 B',
      );
      expect(recoveredSummary.lastNativeRunTokenizer, 'ready');
      expect(recoveredSummary.lastNativeRunTokenizerNextStepLabel, isNull);
      expect(recoveredSummary.actionCount, 0);
      expect(recoveredSummary.statusCount, 1);
      expect(recoveredSummary.warningCount, 0);
      expect(recoveredSummary.noteCount, 0);
      expect(
        recoveredSummary.triageLabel,
        'Triage: No actions need attention | 1 status item',
      );
      expect(recoveredSummary.primaryActionItem, isNull);
      expect(recoveredSummary.actionGroups.map((group) => group.title), [
        'Status',
      ]);
      expect(
        recoveredSummary.actionGroups.single.items.map((item) => item.label),
        [
          'Last native run input recovery: Recovered native input is readable '
              'after retry: image, readable, 4 B',
        ],
      );

      final blockedSummary = SupportBundlePreviewSummary.fromText(
        '## Last native run\n'
        'inputRecovery: Recovered native input is still not readable: '
        'image, not readable, open failed\n'
        'tokenizer: tokenizer-unresolved; import tokenizer.json beside model',
      );

      expect(
        blockedSummary.lastNativeRunInputRecovery,
        'Recovered native input is still not readable: image, not readable, '
        'open failed',
      );
      expect(
        blockedSummary.lastNativeRunInputRecoveryLabel,
        'Last native run input recovery: Recovered native input is still not '
        'readable: image, not readable, open failed',
      );
      expect(
        blockedSummary.lastNativeRunTokenizer,
        'tokenizer-unresolved; import tokenizer.json beside model',
      );
      expect(
        blockedSummary.lastNativeRunTokenizerNextStepLabel,
        'Last native run tokenizer: tokenizer-unresolved; import tokenizer.json '
        'beside model',
      );
      expect(blockedSummary.actionCount, 2);
      expect(blockedSummary.statusCount, 0);
      expect(blockedSummary.warningCount, 0);
      expect(blockedSummary.noteCount, 0);
      expect(blockedSummary.triageLabel, 'Triage: 2 actions need attention');
      expect(
        blockedSummary.primaryActionLabel,
        'Start with: Last native run input recovery: Recovered native input is '
        'still not readable: image, not readable, open failed',
      );
      expect(
        blockedSummary.actionGroups.single.items.map((item) => item.label),
        [
          'Last native run input recovery: Recovered native input is still not '
              'readable: image, not readable, open failed',
          'Last native run tokenizer: tokenizer-unresolved; import '
              'tokenizer.json beside model',
        ],
      );
    });

    test('extracts model next steps from model section', () {
      final summary = SupportBundlePreviewSummary.fromText(
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Model\n'
        'source: Local\n'
        'nativeNext: Probe a model; adapter diagnostics will show remaining '
        'LiteRT work\n'
        'adapterNext: Import sandbox to grant native file access',
      );

      expect(
        summary.modelNativeNextStep,
        'Probe a model; adapter diagnostics will show remaining LiteRT work',
      );
      expect(
        summary.modelNativeNextStepLabel,
        'Model native next: Probe a model; adapter diagnostics will show '
        'remaining LiteRT work',
      );
      expect(
        summary.modelAdapterNextStep,
        'Import sandbox to grant native file access',
      );
      expect(
        summary.modelAdapterNextStepLabel,
        'Adapter next: Import sandbox to grant native file access',
      );
    });
  });
}
