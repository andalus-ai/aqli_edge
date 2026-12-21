import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/native_run_diagnostics.dart';
import 'package:aqli_edge_example/src/services/support_bundle.dart';

void main() {
  group('support bundle export', () {
    test('formats save messages and timestamped filenames', () {
      expect(supportBundleCopiedMessage, 'Redacted support bundle copied');
      expect(supportBundleCopyFailedMessage, 'Could not copy support bundle');
      expect(
        supportBundleSectionCopiedMessage,
        'Redacted support bundle section copied',
      );
      expect(
        supportBundleSectionCopyFailedMessage,
        'Could not copy support bundle section',
      );
      expect(supportBundleSavedMessage, 'Redacted support bundle saved');
      expect(
        supportBundleSaveCancelledMessage,
        'Support bundle save cancelled',
      );
      expect(supportBundleSaveFailedMessage, 'Could not save support bundle');
      expect(
        supportBundleSectionSavedMessage,
        'Redacted support bundle section saved',
      );
      expect(
        supportBundleSectionSaveCancelledMessage,
        'Support bundle section save cancelled',
      );
      expect(
        supportBundleSectionSaveFailedMessage,
        'Could not save support bundle section',
      );
      expect(
        supportBundleSuggestedFileName(
          generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5, 678),
        ),
        'aqli-edge-support-2026-06-02T030405-678Z.txt',
      );
      expect(
        supportBundleSectionSuggestedFileName(
          'Chat diagnostics',
          generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5, 678),
        ),
        'aqli-edge-support-chat-diagnostics-2026-06-02T030405-678Z.txt',
      );
      expect(
        supportBundleSectionSuggestedFileName(
          'Metadata',
          generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5, 678),
        ),
        'aqli-edge-support-metadata-2026-06-02T030405-678Z.txt',
      );
      expect(
        supportBundleSectionSuggestedFileName(
          '   ',
          generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5, 678),
        ),
        'aqli-edge-support-section-2026-06-02T030405-678Z.txt',
      );
    });

    test('combines runtime, model, chat, run diagnostics, and recent logs', () {
      final bundle = exportSupportBundle(
        runtimeDiagnostics: 'runtime: ready',
        nativeSmokeDiagnostics:
            'summary: Passed: native runtime and model readiness\n'
            'status: passed\n'
            'target: litert/text memory bridge',
        modelDiagnostics: 'model: ready',
        mediaCacheDiagnostics:
            'Aqli Edge media cache diagnostics\n'
            'sttAudioCacheStatus: STT audio cache: 1 active, 0 old (4 B)\n'
            'visionImageCacheStatus: Vision image cache: empty\n'
            'ttsPlaybackCacheStatus: TTS playback cache: empty',
        chatDiagnostics: 'runMode: Text\nrunCanRun: true',
        messages: [
          ChatMessage(
            role: 'user',
            text: 'where is Indonesia',
            createdAt: DateTime.utc(2026, 6, 2, 1),
          ),
        ],
        runDiagnostics: const NativeRunDiagnostics(
          promptSeed: '9/16 tokens',
          promptPreview: 'where is Indonesia',
          generated: '4/6 tokens',
          candidates: [
            NativeTokenCandidate(tokenId: 1018, text: 'Indonesia', logit: 27.5),
          ],
          tokenizer: 'ready',
        ),
        logs: [
          LogEntry(
            time: DateTime.utc(2026, 6, 2, 2),
            message: 'Runtime loaded',
          ),
          LogEntry(
            time: DateTime.utc(2026, 6, 2, 2, 1),
            message: 'Model ready',
          ),
        ],
        generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5),
      );

      expect(bundle, contains('Aqli Edge support bundle'));
      expect(bundle, contains('generatedAt: 2026-06-02T03:04:05.000Z'));
      expect(bundle, contains('redacted: true'));
      expect(
        bundle,
        contains(
          '## Triage\n'
          'summary: Triage: No actions need attention | 5 status items | 1 note\n'
          'first: none\n'
          'counts: actions=0 warnings=0 status=5 notes=1',
        ),
      );
      expect(bundle, contains('## Runtime\nruntime: ready'));
      expect(
        bundle,
        contains(
          '## Native smoke\n'
          'summary: Passed: native runtime and model readiness\n'
          'status: passed\n'
          'target: litert/text memory bridge',
        ),
      );
      expect(bundle, contains('## Model\nmodel: ready'));
      expect(
        bundle,
        contains(
          '## Media cache diagnostics\n'
          'Aqli Edge media cache diagnostics\n'
          'sttAudioCacheStatus: STT audio cache: 1 active, 0 old (4 B)\n'
          'visionImageCacheStatus: Vision image cache: empty\n'
          'ttsPlaybackCacheStatus: TTS playback cache: empty',
        ),
      );
      expect(
        bundle,
        contains('## Chat diagnostics\nrunMode: Text\nrunCanRun: true'),
      );
      expect(bundle, contains('promptSeed: 9/16 tokens'));
      expect(bundle, contains('prompt: where is Indonesia'));
      expect(bundle, contains('nextTokens: 1018 "Indonesia"@27.50'));
      expect(bundle, contains('tokenizer: ready'));
      expect(bundle, contains('2026-06-02T01:00:00.000Z  USER'));
      expect(bundle, contains('where is Indonesia'));
      expect(bundle, contains('showing 2 of 2 entries'));
      expect(
        bundle,
        contains(
          '2026-06-02T02:00:00.000Z [aqli_edge_example]  Runtime loaded',
        ),
      );
      expect(
        bundle,
        contains('2026-06-02T02:01:00.000Z [aqli_edge_example]  Model ready'),
      );
    });

    test('marks missing optional sections and caps logs', () {
      final bundle = exportSupportBundle(
        runtimeDiagnostics: '',
        modelDiagnostics: '',
        logs: [
          LogEntry(time: DateTime.utc(2026, 6, 2, 1), message: 'old'),
          LogEntry(time: DateTime.utc(2026, 6, 2, 2), message: 'new'),
        ],
        maxLogEntries: 1,
        generatedAt: DateTime.utc(2026, 6, 2, 3),
      );

      expect(bundle, contains('## Runtime\nnone'));
      expect(
        bundle,
        contains(
          '## Triage\n'
          'summary: No triage signals\n'
          'first: none\n'
          'counts: actions=0 warnings=0 status=0 notes=0',
        ),
      );
      expect(bundle, contains('## Native smoke\nnone'));
      expect(bundle, contains('## Model\nnone'));
      expect(bundle, contains('## Media cache diagnostics\nnone'));
      expect(bundle, contains('## Chat diagnostics\nnone'));
      expect(bundle, contains('## Last native run\nnone'));
      expect(bundle, contains('## Chat\nnone'));
      expect(bundle, contains('showing 1 of 2 entries'));
      expect(bundle, isNot(contains('old')));
      expect(bundle, contains('new'));
    });

    test('adds warning-first triage for blocked runtime capabilities', () {
      final bundle = exportSupportBundle(
        runtimeDiagnostics:
            'runtime: ready\n'
            'capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
            'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
            '(6 total)',
        modelDiagnostics: 'model: unchecked',
        generatedAt: DateTime.utc(2026, 6, 2, 3),
      );

      expect(
        bundle,
        contains(
          '## Triage\n'
          'summary: Triage: No actions need attention | 1 warning\n'
          'first: Review first: Capabilities: 1 ready; 5 blocked; '
          'ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
          '(6 total)\n'
          'counts: actions=0 warnings=1 status=0 notes=0\n'
          'warnings: 1 item\n'
          'warnings[1]: Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
          '(6 total)',
        ),
      );
    });

    test('adds last native run blockers to generated triage', () {
      final bundle = exportSupportBundle(
        runtimeDiagnostics: '',
        modelDiagnostics: '',
        runDiagnostics: const NativeRunDiagnostics(
          inputRecovery:
              'Recovered native input is still not readable: image, '
              'not readable, open failed',
          tokenizer: 'tokenizer-unresolved; import tokenizer.json beside model',
        ),
        generatedAt: DateTime.utc(2026, 6, 2, 3),
      );

      expect(
        bundle,
        contains(
          '## Triage\n'
          'summary: Triage: 2 actions need attention\n'
          'first: Start with: Last native run input recovery: Recovered native '
          'input is still not readable: image, not readable, open failed\n'
          'counts: actions=2 warnings=0 status=0 notes=0\n'
          'actions: 2 items\n'
          'actions[1]: Last native run input recovery: Recovered native input '
          'is still not readable: image, not readable, open failed\n'
          'actions[2]: Last native run tokenizer: tokenizer-unresolved; import '
          'tokenizer.json beside model',
        ),
      );
      expect(
        bundle,
        contains(
          'inputRecovery: Recovered native input is still not readable: image, '
          'not readable, open failed',
        ),
      );
      expect(
        bundle,
        contains('tokenizer: tokenizer-unresolved; import tokenizer.json'),
      );
    });

    test('redacts secrets by default and preserves raw output on request', () {
      final bundle = exportSupportBundle(
        runtimeDiagnostics:
            'Authorization: Bearer hf_abcdefghijklmnopqrstuvwxyz\n'
            'HUGGING_FACE_HUB_TOKEN=hf_abcdefghijklmnop',
        modelDiagnostics:
            'credentials: kaggle-user:kaggle-key\n'
            'KAGGLE_KEY=kaggle-secret-key',
        chatDiagnostics: 'url: https://host/model?token=query-secret',
        logs: [
          LogEntry(
            time: DateTime.utc(2026, 6, 2, 1),
            message:
                'api_key=secret-api-key tokenizer=ready '
                'mirror=https://user:super-secret@huggingface.co/model',
          ),
        ],
        generatedAt: DateTime.utc(2026, 6, 2, 3),
      );

      expect(bundle, isNot(contains('hf_abcdefghijklmnopqrstuvwxyz')));
      expect(bundle, isNot(contains('hf_abcdefghijklmnop')));
      expect(bundle, isNot(contains('kaggle-user:kaggle-key')));
      expect(bundle, isNot(contains('kaggle-secret-key')));
      expect(bundle, isNot(contains('query-secret')));
      expect(bundle, isNot(contains('secret-api-key')));
      expect(bundle, isNot(contains('user:super-secret@')));
      expect(bundle, contains('[redacted]'));
      expect(bundle, contains('tokenizer=ready'));
      expect(bundle, contains('redacted: true'));
      expect(bundle, contains('## Triage\nsummary: No triage signals'));

      final raw = exportSupportBundle(
        runtimeDiagnostics:
            'Authorization: Bearer hf_abcdefghijklmnopqrstuvwxyz',
        modelDiagnostics: 'credentials: kaggle-user:kaggle-key',
        chatDiagnostics: 'url: https://host/model?token=query-secret',
        redactSecrets: false,
        generatedAt: DateTime.utc(2026, 6, 2, 3),
      );

      expect(raw, contains('hf_abcdefghijklmnopqrstuvwxyz'));
      expect(raw, contains('kaggle-user:kaggle-key'));
      expect(raw, contains('query-secret'));
      expect(raw, contains('redacted: false'));
    });
  });
}
