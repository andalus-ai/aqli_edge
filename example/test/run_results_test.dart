import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/models/model_uri.dart';
import 'package:aqli_edge_example/src/runtime/native_stop_sources.dart';
import 'package:aqli_edge_example/src/runtime/run_results.dart';

void main() {
  group('modelReadinessFailureMessage', () {
    test('prefers native failure detail from failed probes', () {
      final readiness = _textReadiness(
        const AqliEdgeModelProbe(
          ready: false,
          status: 4,
          code: 'AQLI_EDGE_MODEL_NOT_LOADABLE',
          message: 'model graph could not be loaded',
          modelPath: '/tmp/model.litertlm',
          format: AqliEdgeModelFormat.litert,
          mode: 'text',
          requiredFeature: 'text',
          backendLinked: true,
          bridgeOnly: false,
          delegateName: 'aqli-litert-native',
          delegateKind: 'litert',
          delegateLinked: true,
          delegateRunnable: true,
          delegateMessage: 'delegate runnable',
        ),
      );

      expect(
        modelReadinessFailureMessage(readiness),
        'AQLI_EDGE_MODEL_NOT_LOADABLE: model graph could not be loaded',
      );
    });

    test('falls back to request block reasons without a probe', () {
      final readiness = _textReadiness(null, prompt: '');

      expect(modelReadinessFailureMessage(readiness), 'Enter a prompt');
    });
  });

  group('shouldLogLiteRtPreviewDecode', () {
    test('is true for usable LiteRT native preview probes', () {
      final readiness = _textReadiness(
        const AqliEdgeModelProbe(
          ready: false,
          status: 6,
          code: 'AQLI_EDGE_DELEGATE_NOT_READY',
          message: 'full adapter not ready',
          modelPath: '/tmp/model.litertlm',
          format: AqliEdgeModelFormat.litert,
          mode: 'text',
          requiredFeature: 'text',
          backendLinked: true,
          bridgeOnly: false,
          delegateName: 'aqli-litert-native',
          delegateKind: 'litert',
          delegateLinked: true,
          delegateRunnable: false,
          delegateMessage: 'preview decode works',
          modelContainer: 'litertlm',
          modelGraphLayout: 'raw-self-contained',
          modelGraphDecodeInvoked: 3,
          modelGraphDecodeLogitsBytes: 1024,
          modelGraphDecodeGreedyTokenId: 7,
        ),
      );

      expect(readiness.ready, isTrue);
      expect(shouldLogLiteRtPreviewDecode(readiness), isTrue);
    });

    test('is false for normal ready probes', () {
      final readiness = _textReadiness(
        const AqliEdgeModelProbe(
          ready: true,
          status: 0,
          code: 'AQLI_EDGE_OK',
          message: 'ready',
          modelPath: '/tmp/model.litertlm',
          format: AqliEdgeModelFormat.litert,
          mode: 'text',
          requiredFeature: 'text',
          backendLinked: true,
          bridgeOnly: false,
          delegateName: 'aqli-litert-native',
          delegateKind: 'litert',
          delegateLinked: true,
          delegateRunnable: true,
          delegateMessage: 'ready',
        ),
      );

      expect(shouldLogLiteRtPreviewDecode(readiness), isFalse);
    });
  });

  group('presentRunResult', () {
    test('uses native preview text for chat text mode', () {
      final result = AqliEdgeTextResult.parse(
        'LiteRT native preview '
        '(generatedTextPreview=Hello edge, generatedTokenCount=2, '
        'requestedGeneratedTokens=4, generatedTokens=1,2)',
      );

      final presentation = presentRunResult(
        runMode: RunMode.text,
        result: result,
      );

      expect(presentation.chatRole, 'assistant');
      expect(presentation.chatText, 'Hello edge');
      expect(presentation.rawText, startsWith('LiteRT native preview'));
      expect(presentation.hasHiddenNativeDiagnostics, isTrue);
    });

    test('keeps raw runtime output visible for TTS mode', () {
      final result = AqliEdgeTextResult.parse(
        'Audio saved to: /tmp/voice.wav '
        '(generatedTextPreview=hidden, generatedTokenCount=1, '
        'requestedGeneratedTokens=1, generatedTokens=1)',
      );

      final presentation = presentRunResult(
        runMode: RunMode.tts,
        result: result,
      );

      expect(presentation.chatRole, 'tts');
      expect(presentation.chatText, result.rawText);
      expect(presentation.hasHiddenNativeDiagnostics, isFalse);
    });

    test('extracts a clean transcript for STT mode', () {
      final result = AqliEdgeTextResult.parse(
        'Transcribed audio: hello edge '
        '(generatedTextPreview=hidden, generatedTokenCount=1, '
        'requestedGeneratedTokens=1, generatedTokens=1)',
      );

      final presentation = presentRunResult(
        runMode: RunMode.stt,
        result: result,
      );

      expect(presentation.chatRole, 'transcript');
      expect(presentation.chatText, 'hello edge');
      expect(presentation.rawText, result.rawText);
      expect(presentation.hasHiddenNativeDiagnostics, isTrue);
    });

    test('uses native transcript preview for STT mode when available', () {
      final result = AqliEdgeTextResult.parse(
        'Native STT preview '
        '(generatedTextPreview=hello from preview, generatedTextStatus=text)',
      );

      final presentation = presentRunResult(
        runMode: RunMode.stt,
        result: result,
      );

      expect(presentation.chatRole, 'transcript');
      expect(presentation.chatText, 'hello from preview');
      expect(presentation.hasHiddenNativeDiagnostics, isTrue);
    });

    test('uses native preview text for vision mode', () {
      final result = AqliEdgeTextResult.parse(
        'Native vision preview '
        '(generatedTextPreview=A red cup on a desk, generatedTextStatus=text)',
      );

      final presentation = presentRunResult(
        runMode: RunMode.vision,
        result: result,
      );

      expect(presentation.chatRole, 'vision');
      expect(presentation.chatText, 'A red cup on a desk');
      expect(presentation.rawText, startsWith('Native vision preview'));
      expect(presentation.hasHiddenNativeDiagnostics, isTrue);
    });

    test('does not use unresolved native preview as chat text', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(generatedTextPreview=unresolved, generatedTextStatus=none, '
        r'generatedTokenCount=0, '
        r'requestedGeneratedTokens=4, generatedTokens=none)',
      );

      final presentation = presentRunResult(
        runMode: RunMode.text,
        result: result,
      );

      expect(
        presentation.chatText,
        'Native preview did not produce readable text yet.',
      );
      expect(presentation.hasHiddenNativeDiagnostics, isTrue);
    });

    test('explains tokenizer-unresolved native preview output', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(generatedTextPreview=unresolved, '
        r'generatedTextStatus=tokenizer-unresolved, '
        r'generatedTokenCount=4, requestedGeneratedTokens=4, '
        r'generatedTokens=1,2,3,4)',
      );

      final presentation = presentRunResult(
        runMode: RunMode.text,
        result: result,
      );

      expect(
        presentation.chatText,
        'Native preview generated token ids, but tokenizer text is unresolved.',
      );
      expect(presentation.hasHiddenNativeDiagnostics, isTrue);
    });
  });

  group('presentNativeRunResult', () {
    test('packages chat text, diagnostics, and log lines for text runs', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(generatedTextPreview=Indonesia is in Southeast Asia, '
        r'generatedTextStatus=text, '
        r'promptTokenCount=9, promptTokenLimit=16, '
        r'promptTextPreview=where is Indonesia, '
        r'compiled=3, invoked=39, decodeCache=hit, sessionPrepares=2, '
        r'sessionCacheHits=1, decodeMillis=18450, '
        r'decodeSetupMillis=3000, decodeLoopMillis=15450, '
        r'decodeSteps=13, promptDecodeSteps=9, generatedDecodeSteps=4, '
        r'decodeMillisPerStep=1419.23, decodeStepsPerSecond=0.70, '
        r'decodeLoopMillisPerStep=1188.46, decodeLoopStepsPerSecond=0.84, '
        r'generatedTokensPerSecond=0.22, generatedLoopTokensPerSecond=0.26, '
        r'logitsBytes=1048576, '
        r'outputBytes=295994368, '
        r'generatedTokenCount=4, requestedGeneratedTokens=6, '
        r'generationStopTokens=106,1, '
        r'generationStopSource=generation-config+tokenizer-vocab, '
        r'generatedStopped=true, generatedStopToken=106, '
        r'generatedStopTokenText=<turn|>, '
        r'tokenizer=/models/gemma/tokenizer.json, '
        r'tokenizerStatus=ready, tokenizerMode=companion-json, '
        r'generationConfig=/models/gemma/generation_config.json, '
        r'textFileCache=hits:3/misses:2/owned:0/evictions:0/invalidations:0/slots:3/pinned:0/stale:0/bytes:1024, '
        r'tokenLookupCache=hits:8/misses:5/stores:5/evictions:0/slots:5, '
        r'tokenTextCache=hits:6/misses:4/stores:4/evictions:0/slots:4, '
        r'tokenizerIndexCache=hits:10/misses:1/builds:1/evictions:0/slots:1/entries:262144/truncated:0, '
        r'nextTopTokens=1018,38475, '
        r'nextTopTokenTexts=1018=▁Indonesia,38475=▁Hungary, '
        r'topLogits=1018=27.5,38475=26.125)',
      );
      final runResult = AqliEdgeNativeRunResult(
        result: result,
        readiness: _textReadiness(null),
      );

      final presentation = presentNativeRunResult(
        runMode: RunMode.text,
        runResult: runResult,
      );

      expect(presentation.presentation.chatRole, 'assistant');
      expect(
        presentation.presentation.chatText,
        'Indonesia is in Southeast Asia',
      );
      expect(presentation.diagnostics?.promptPreview, 'where is Indonesia');
      expect(
        presentation.diagnostics?.generated,
        '4/6 tokens (stopped: <turn|>)',
      );
      expect(
        presentation.diagnostics?.stopTokens,
        '106, 1 (generation config, tokenizer vocab)',
      );
      expect(
        presentation.diagnostics?.tokenizer,
        'ready (companion-json, generation config, file cache '
        '3 hits/2 misses, 3 slots, 1.0 KiB, lookup cache '
        '8 hits/5 misses, 5 stores, 5 slots, text cache '
        '6 hits/4 misses, 4 stores, 4 slots, index cache '
        '10 hits/1 miss, 1 build, 1 slot, 262144 entries)',
      );
      expect(
        presentation.diagnostics?.decode,
        'compiled=3, invoked=39, cache=hit, session=2 prepares/1 hits, '
        'steps=13 (prompt=9, generated=4), '
        'time=18.45 s, setup=3.00 s, loop=15.45 s, '
        'step=1.19 s, speed=0.84 step/s, gen=0.26 tok/s, '
        'logits=1.0 MiB, out=282.3 MiB',
      );
      expect(presentation.shouldRecoverTokenizer, isFalse);
      expect(presentation.shouldRecoverInput, isFalse);
      expect(presentation.tokenizerImportStatus, 'Ready: tokenizer.json');
      expect(
        presentation.logLines,
        containsAllInOrder([
          'Runtime response received (${result.rawText.length} chars)',
          'Runtime readiness: ${runResult.readiness.summary}',
          'Runtime prompt seed: 9/16 tokens',
          'Runtime prompt seed preview: where is Indonesia',
          'Runtime preview: 4/6 tokens (stopped: <turn|>)',
          'Runtime stop tokens: 106, 1 (generation config, tokenizer vocab)',
          'Runtime decode: compiled=3, invoked=39, cache=hit, '
              'session=2 prepares/1 hits, steps=13 (prompt=9, generated=4), '
              'time=18.45 s, setup=3.00 s, loop=15.45 s, step=1.19 s, '
              'speed=0.84 step/s, gen=0.26 tok/s, logits=1.0 MiB, '
              'out=282.3 MiB',
          'Runtime next candidates: 1018 "▁Indonesia"@27.50, '
              '38475 "▁Hungary"@26.13',
          'Runtime tokenizer: ready (companion-json, generation config, '
              'file cache 3 hits/2 misses, 3 slots, 1.0 KiB, '
              'lookup cache 8 hits/5 misses, 5 stores, 5 slots, '
              'text cache 6 hits/4 misses, 4 stores, 4 slots, '
              'index cache 10 hits/1 miss, 1 build, 1 slot, '
              '262144 entries)',
          'Runtime diagnostic: ${result.rawText}',
        ]),
      );
    });

    test('requests tokenizer recovery only for unresolved native text', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(generatedTextPreview=unresolved, '
        r'generatedTextStatus=tokenizer-unresolved, '
        r'generatedTokenCount=4, requestedGeneratedTokens=4, '
        r'generatedTokens=38475,568,236778,236771, '
        r'generatedTokenTexts=unresolved, tokenizer=unresolved, '
        r'tokenizerStatus=unresolved, tokenizerMode=unresolved)',
      );
      final runResult = AqliEdgeNativeRunResult(
        result: result,
        readiness: _textReadiness(null),
      );

      final presentation = presentNativeRunResult(
        runMode: RunMode.text,
        runResult: runResult,
      );

      expect(presentation.shouldRecoverTokenizer, isTrue);
      expect(presentation.shouldRecoverInput, isFalse);
      expect(presentation.tokenizerImportStatus, isNull);
      expect(
        presentation.presentation.chatText,
        'Native preview generated token ids, but tokenizer text is unresolved.',
      );
    });

    test('keeps plain TTS responses simple', () {
      final result = AqliEdgeTextResult.parse('Audio saved to: /tmp/a.wav');
      final runResult = AqliEdgeNativeRunResult(
        result: result,
        readiness: _textReadiness(null),
      );

      final presentation = presentNativeRunResult(
        runMode: RunMode.tts,
        runResult: runResult,
      );

      expect(presentation.presentation.chatRole, 'tts');
      expect(presentation.diagnostics, isNull);
      expect(presentation.tokenizerImportStatus, isNull);
      expect(presentation.shouldRecoverTokenizer, isFalse);
      expect(presentation.shouldRecoverInput, isFalse);
      expect(presentation.logLines, [
        'Runtime response received (${result.rawText.length} chars)',
        'Runtime readiness: ${runResult.readiness.summary}',
      ]);
    });

    test('logs cleaned STT transcripts alongside raw diagnostics', () {
      final result = AqliEdgeTextResult.parse(
        'Transcribed audio: hello edge '
        '(generatedTextPreview=hidden, generatedTokenCount=1, '
        'requestedGeneratedTokens=1, generatedTokens=1)',
      );
      final runResult = AqliEdgeNativeRunResult(
        result: result,
        readiness: _textReadiness(null),
      );

      final presentation = presentNativeRunResult(
        runMode: RunMode.stt,
        runResult: runResult,
      );

      expect(presentation.presentation.chatText, 'hello edge');
      expect(
        presentation.logLines,
        containsAllInOrder([
          'Runtime response received (${result.rawText.length} chars)',
          'Runtime readiness: ${runResult.readiness.summary}',
          'Runtime transcript: hello edge',
          'Runtime diagnostic: ${result.rawText}',
        ]),
      );
    });

    test('requests input recovery for unreadable STT and Vision inputs', () {
      final sttResult = AqliEdgeTextResult.parse(
        r'native bridge '
        r'(inputPath=/tmp/audio.wav, inputKind=audio, inputReadable=false, '
        r'inputBytes=0, inputMessage=open failed: Operation not permitted)',
      );
      final visionResult = AqliEdgeTextResult.parse(
        r'native bridge '
        r'(inputPath=/tmp/frame.png, inputKind=image, inputReadable=false, '
        r'inputBytes=0, inputMessage=open failed: Operation not permitted)',
      );
      final readableVision = AqliEdgeTextResult.parse(
        r'native bridge '
        r'(inputPath=/tmp/frame.png, inputKind=image, inputReadable=true, '
        r'inputBytes=4, inputMessage=readable)',
      );

      expect(
        presentNativeRunResult(
          runMode: RunMode.stt,
          runResult: AqliEdgeNativeRunResult(
            result: sttResult,
            readiness: _textReadiness(null),
          ),
        ).shouldRecoverInput,
        isTrue,
      );
      expect(
        presentNativeRunResult(
          runMode: RunMode.vision,
          runResult: AqliEdgeNativeRunResult(
            result: visionResult,
            readiness: _textReadiness(null),
          ),
        ).shouldRecoverInput,
        isTrue,
      );
      expect(
        presentNativeRunResult(
          runMode: RunMode.text,
          runResult: AqliEdgeNativeRunResult(
            result: visionResult,
            readiness: _textReadiness(null),
          ),
        ).shouldRecoverInput,
        isFalse,
      );
      expect(
        presentNativeRunResult(
          runMode: RunMode.vision,
          runResult: AqliEdgeNativeRunResult(
            result: readableVision,
            readiness: _textReadiness(null),
          ),
        ).shouldRecoverInput,
        isFalse,
      );
      expect(nativeRunInputReadable(readableVision), isTrue);
      expect(nativeRunInputReadable(visionResult), isFalse);
      expect(
        nativeInputRecoveryLogLine(visionResult),
        'Native input is not readable: image, not readable, '
        'open failed: Operation not permitted',
      );
      expect(
        nativeInputRetryStillUnreadableLogLine(visionResult),
        'Recovered native input is still not readable: image, not readable, '
        'open failed: Operation not permitted',
      );
      expect(
        nativeInputRetryReadableLogLine(readableVision),
        'Recovered native input is readable after retry: image, readable, 4 B',
      );
    });

    test('plans recovered and unchanged native input retries', () {
      final recovered = nativeInputRecoveryPlan(
        runMode: RunMode.vision,
        sourcePath: '/tmp/frame.png',
        recoveredPath: '/app/support/frame.png',
      );
      final unchanged = nativeInputRecoveryPlan(
        runMode: RunMode.stt,
        sourcePath: '/app/support/audio.wav',
        recoveredPath: '/app/support/audio.wav',
      );

      expect(recovered.outcome, NativeInputRecoveryOutcome.recovered);
      expect(recovered.shouldRetry, isTrue);
      expect(recovered.retryInputPath, '/app/support/frame.png');
      expect(
        recovered.message,
        'Native Vision input recovered in app sandbox: /app/support/frame.png',
      );
      expect(
        nativeInputRetryLogLine(recovered),
        'Retrying native run with recovered input: /app/support/frame.png',
      );

      expect(unchanged.outcome, NativeInputRecoveryOutcome.unchanged);
      expect(unchanged.shouldRetry, isFalse);
      expect(unchanged.retryInputPath, isNull);
      expect(
        unchanged.message,
        'Native STT input is already in the app sandbox but is still not '
        'readable; select the audio file again',
      );
    });

    test('recovers, retries, and returns the final readable native run', () async {
      final firstRun = _nativeRunResult(
        r'native bridge '
        r'(inputPath=/tmp/frame.png, inputKind=image, inputReadable=false, '
        r'inputBytes=0, inputMessage=open failed: Operation not permitted, '
        r'generatedTextPreview=unresolved, '
        r'generatedTextStatus=tokenizer-unresolved)',
      );
      final secondRun = _nativeRunResult(
        r'native bridge '
        r'(inputPath=/app/support/frame.png, inputKind=image, '
        r'inputReadable=true, inputBytes=4, inputMessage=readable, '
        r'generatedTextPreview=vision ok, generatedTextStatus=text)',
      );
      final recoveredSources = <String>[];
      final retryInputs = <String>[];

      final result = await recoverAndRetryNativeInput(
        runMode: RunMode.vision,
        runResult: firstRun,
        recoverInput: (textResult) {
          recoveredSources.add(textResult.inputPath);
          return nativeInputRecoveryPlan(
            runMode: RunMode.vision,
            sourcePath: textResult.inputPath,
            recoveredPath: '/app/support/frame.png',
          );
        },
        retryInput: (inputPath) {
          retryInputs.add(inputPath);
          return secondRun;
        },
      );

      expect(result.retried, isTrue);
      expect(result.currentPresentationAlreadyLogged, isFalse);
      expect(result.runResult, secondRun);
      expect(result.presentation.presentation.chatText, 'vision ok');
      expect(
        result.presentation.diagnostics?.inputRecovery,
        'Recovered native input is readable after retry: image, readable, 4 B',
      );
      expect(recoveredSources, ['/tmp/frame.png']);
      expect(retryInputs, ['/app/support/frame.png']);
      expect(
        result.logLines,
        containsAllInOrder([
          'Runtime input: image, not readable, open failed: Operation not permitted',
          'Native input is not readable: image, not readable, open failed: Operation not permitted',
          'Native Vision input recovered in app sandbox: /app/support/frame.png',
          'Retrying native run with recovered input: /app/support/frame.png',
          'Recovered native input is readable after retry: image, readable, 4 B',
        ]),
      );
    });

    test('recovers tokenizer and retries native text once', () async {
      final firstRun = _nativeRunResult(
        r'LiteRT native preview '
        r'(generatedTextPreview=unresolved, '
        r'generatedTextStatus=tokenizer-unresolved, '
        r'generatedTokenCount=4, requestedGeneratedTokens=4, '
        r'generatedTokens=1,2,3,4, tokenizer=unresolved, '
        r'tokenizerStatus=unresolved)',
      );
      final secondRun = _nativeRunResult(
        r'LiteRT native preview '
        r'(generatedTextPreview=Indonesia is in Southeast Asia, '
        r'generatedTextStatus=text, generatedTokenCount=4, '
        r'requestedGeneratedTokens=4, '
        r'tokenizer=/models/gemma/tokenizer.json, tokenizerStatus=ready, '
        r'tokenizerMode=companion-json)',
      );
      var recoverCount = 0;
      var retryCount = 0;

      final result = await recoverAndRetryNativeTokenizer(
        runMode: RunMode.text,
        runResult: firstRun,
        recoverTokenizer: (textResult) {
          recoverCount += 1;
          expect(textResult.nativePreviewNeedsTokenizer, isTrue);
          return true;
        },
        retry: () {
          retryCount += 1;
          return secondRun;
        },
      );

      expect(result.retried, isTrue);
      expect(recoverCount, 1);
      expect(retryCount, 1);
      expect(result.runResult, secondRun);
      expect(result.currentPresentationAlreadyLogged, isFalse);
      expect(
        result.presentation.presentation.chatText,
        'Indonesia is in Southeast Asia',
      );
      expect(
        result.logLines,
        containsAllInOrder([
          'Runtime response received (${firstRun.result.rawText.length} chars)',
          'Runtime readiness: ${firstRun.readiness.summary}',
          nativeTokenizerRetryLogLine(),
        ]),
      );
    });
  });

  group('native preview candidate logs', () {
    test('formats tokenizer import status from native run results', () {
      expect(
        tokenizerImportStatusForRunResult(
          AqliEdgeTextResult.parse(
            r'LiteRT native preview '
            r'(tokenizer=/models/gemma/tokenizer.json, '
            r'tokenizerStatus=ready, tokenizerMode=companion-json)',
          ),
        ),
        'Ready: tokenizer.json',
      );
      expect(
        tokenizerImportStatusForRunResult(
          AqliEdgeTextResult.parse(
            r'LiteRT native preview '
            r'(tokenizer=unresolved, tokenizerStatus=ready, '
            r'tokenizerMode=companion-json)',
          ),
        ),
        'Ready: companion-json',
      );
      expect(
        tokenizerImportStatusForRunResult(
          AqliEdgeTextResult.parse(
            r'LiteRT native preview '
            r'(tokenizer=unresolved, tokenizerStatus=unresolved)',
          ),
        ),
        isNull,
      );
    });

    test('formats token text and logits when available', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(nextTopTokens=1018,38475,106, '
        r'nextTopTokenTexts=1018=▁Indonesia,38475=▁Hungary,106=<turn|>, '
        r'topLogits=1018=27.5,38475=26.125,106=-1.25)',
      );

      final candidates = nativeNextTokenCandidates(result);

      expect(candidates.map((candidate) => candidate.tokenId), [
        1018,
        38475,
        106,
      ]);
      expect(candidates.map((candidate) => candidate.text), [
        '▁Indonesia',
        '▁Hungary',
        '<turn|>',
      ]);
      expect(candidates.map((candidate) => candidate.logit), [
        27.5,
        26.125,
        -1.25,
      ]);
      expect(
        nativeNextTokenCandidatesText(result),
        '1018 "▁Indonesia"@27.50, 38475 "▁Hungary"@26.13, '
        '106 "<turn|>"@-1.25',
      );
      expect(
        nativeNextTokenCandidatesLogLine(result),
        'Runtime next candidates: 1018 "▁Indonesia"@27.50, '
        '38475 "▁Hungary"@26.13, 106 "<turn|>"@-1.25',
      );
    });

    test('returns null when no native candidates are present', () {
      final result = AqliEdgeTextResult.parse('plain response');

      expect(nativeNextTokenCandidatesLogLine(result), isNull);
    });

    test('includes native prompt format in prompt seed text', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(promptTokenCount=12, promptTokenLimit=32, promptTruncated=false, '
        r'promptFormat=gemma-chat-template)',
      );

      expect(
        nativePromptFormatLabel('gemma-chat-template'),
        'Gemma chat template',
      );
      expect(
        nativePromptFormatLabel('gemma4-chat-preview'),
        'Gemma chat preview',
      );
      expect(
        nativePromptFormatLabel('chatml-chat-template'),
        'ChatML chat template',
      );
      expect(
        nativePromptFormatLabel('llama3-chat-template'),
        'Llama 3 chat template',
      );
      expect(
        nativePromptFormatLabel('mistral-inst-template'),
        'Mistral INST template',
      );
      expect(
        nativePromptSeedText(result),
        '12/32 tokens via Gemma chat template',
      );
      expect(
        nativePromptSeedLogLine(result),
        'Runtime prompt seed: 12/32 tokens via Gemma chat template',
      );
    });
  });

  group('native run diagnostics', () {
    test('formats native stop source labels', () {
      expect(
        formatNativeStopSource(
          'generation-config+tokenizer-vocab+tokenizer-specials',
        ),
        'generation config, tokenizer vocab, tokenizer specials',
      );
      expect(nativeStopSourceSuffix(''), '');
    });

    test('summarizes prompt, generation, tokenizer, and candidates', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(inputPath=/tmp/frame.png, inputPrompt=describe this, '
        r'inputKind=image, inputReadable=true, inputBytes=4, '
        r'inputMessage=readable, '
        r'promptTokenCount=9, promptTokenLimit=16, promptTruncated=false, '
        r'promptTextPreview=where is Indonesia, '
        r'compiled=3, invoked=39, decodeCache=hit, sessionPrepares=2, '
        r'sessionCacheHits=1, decodeMillis=18450, '
        r'decodeSetupMillis=3000, decodeLoopMillis=15450, '
        r'decodeSteps=13, promptDecodeSteps=9, generatedDecodeSteps=4, '
        r'decodeMillisPerStep=1419.23, decodeStepsPerSecond=0.70, '
        r'decodeLoopMillisPerStep=1188.46, decodeLoopStepsPerSecond=0.84, '
        r'generatedTokensPerSecond=0.22, generatedLoopTokensPerSecond=0.26, '
        r'logitsBytes=1048576, '
        r'outputBytes=295994368, '
        r'generatedTextStatus=text, generatedTokenCount=4, '
        r'requestedGeneratedTokens=6, generationStopTokens=106,1, '
        r'generationStopSource=generation-config+tokenizer-vocab+tokenizer-specials, '
        r'generatedStopped=true, generatedStopToken=106, '
        r'generatedStopTokenText=<turn|>, '
        r'nextTopTokens=1018,38475, '
        r'nextTopTokenTexts=1018=▁Indonesia,38475=▁Hungary, '
        r'topLogits=1018=27.5,38475=26.125, '
        r'tokenizerStatus=ready, tokenizerMode=companion-json, '
        r'generationConfig=/models/gemma/generation_config.json, '
        r'textFileCache=hits:4/misses:3/owned:0/evictions:1/invalidations:0/slots:3/pinned:0/stale:0/bytes:2048, '
        r'tokenLookupCache=hits:9/misses:6/stores:6/evictions:1/slots:6, '
        r'tokenTextCache=hits:7/misses:5/stores:5/evictions:1/slots:5, '
        r'tokenizerIndexCache=hits:11/misses:2/builds:2/evictions:1/slots:2/entries:524288/truncated:1)',
      );

      final diagnostics = nativeRunDiagnostics(result);

      expect(diagnostics.hasAny, isTrue);
      expect(diagnostics.promptSeed, '9/16 tokens');
      expect(diagnostics.inputPath, '/tmp/frame.png');
      expect(diagnostics.inputPrompt, 'describe this');
      expect(diagnostics.inputStatus, 'image, readable, 4 B');
      expect(diagnostics.promptPreview, 'where is Indonesia');
      expect(diagnostics.generated, '4/6 tokens (stopped: <turn|>)');
      expect(
        diagnostics.stopTokens,
        '106, 1 (generation config, tokenizer vocab, tokenizer specials)',
      );
      expect(
        diagnostics.decode,
        'compiled=3, invoked=39, cache=hit, session=2 prepares/1 hits, '
        'steps=13 (prompt=9, generated=4), '
        'time=18.45 s, setup=3.00 s, loop=15.45 s, '
        'step=1.19 s, speed=0.84 step/s, gen=0.26 tok/s, '
        'logits=1.0 MiB, out=282.3 MiB',
      );
      expect(nativeGeneratedStopText(result), '<turn|>');
      expect(
        nativeGenerationStopTokensText(result),
        '106, 1 (generation config, tokenizer vocab, tokenizer specials)',
      );
      expect(
        nativeDecodeMetricsText(result),
        'compiled=3, invoked=39, cache=hit, session=2 prepares/1 hits, '
        'steps=13 (prompt=9, generated=4), '
        'time=18.45 s, setup=3.00 s, loop=15.45 s, '
        'step=1.19 s, speed=0.84 step/s, gen=0.26 tok/s, '
        'logits=1.0 MiB, out=282.3 MiB',
      );
      expect(diagnostics.candidates.map((candidate) => candidate.tokenId), [
        1018,
        38475,
      ]);
      expect(diagnostics.nextCandidates, contains('1018 "▁Indonesia"@27.50'));
      expect(
        diagnostics.tokenizer,
        'ready (companion-json, generation config, file cache '
        '4 hits/3 misses, 1 eviction, 3 slots, 2.0 KiB, lookup cache '
        '9 hits/6 misses, 6 stores, 1 eviction, 6 slots, text cache '
        '7 hits/5 misses, 5 stores, 1 eviction, 5 slots, index cache '
        '11 hits/2 misses, 2 builds, 1 eviction, 2 slots, 524288 entries, '
        '1 truncated index)',
      );
      expect(
        nativePromptSeedLogLine(result),
        'Runtime prompt seed: 9/16 tokens',
      );
    });

    test('omits unresolved fields', () {
      final result = AqliEdgeTextResult.parse(
        r'LiteRT native preview '
        r'(promptTextPreview=unresolved, tokenizerStatus=unresolved, '
        r'generatedTextStatus=none, generatedTokenCount=0, '
        r'requestedGeneratedTokens=0)',
      );

      final diagnostics = nativeRunDiagnostics(result);

      expect(diagnostics.hasAny, isFalse);
      expect(nativePromptSeedLogLine(result), isEmpty);
      expect(nativeGeneratedTokenText(result), isEmpty);
      expect(nativeGenerationStopTokensText(result), isEmpty);
      expect(nativeDecodeMetricsText(result), isEmpty);
      expect(nativeTokenizerText(result), isEmpty);
    });
  });

  group('run request logs', () {
    test('warns only when TTS is not using ONNX', () {
      expect(
        ttsFormatWarning(
          runMode: RunMode.tts,
          selectedFormat: AqliEdgeModelFormat.litert,
        ),
        'TTS usually needs a TTS-capable model; selected format is litert',
      );
      expect(
        ttsFormatWarning(
          runMode: RunMode.tts,
          selectedFormat: AqliEdgeModelFormat.onnx,
        ),
        isNull,
      );
      expect(
        ttsFormatWarning(
          runMode: RunMode.text,
          selectedFormat: AqliEdgeModelFormat.litert,
        ),
        isNull,
      );
    });

    test('logs native runtime selection only for file-backed models', () {
      expect(shouldLogNativeRuntimeSelection('/tmp/model.litertlm'), isTrue);
      expect(shouldLogNativeRuntimeSelection(defaultMemoryModelPath), isFalse);
      expect(shouldLogNativeRuntimeSelection('  '), isFalse);
    });

    test('clamps generated token limits for controls and logs', () {
      expect(clampGeneratedTokens(0), minimumGeneratedTokens);
      expect(clampGeneratedTokens(4), 4);
      expect(clampGeneratedTokens(99), maximumGeneratedTokens);
      expect(maxGeneratedTokensLogLine(99), 'Max generated tokens set to 32');
    });

    test('formats run request and bridge invocation logs', () {
      expect(
        runRequestLogLine(
          runMode: RunMode.text,
          selectedFormat: AqliEdgeModelFormat.litert,
          modelPath: '/tmp/model.litertlm',
        ),
        'Running text request format=litert model=/tmp/model.litertlm',
      );
      expect(shouldApplyRunUpdate(requestId: 9, currentRequestId: 9), isTrue);
      expect(shouldApplyRunUpdate(requestId: 9, currentRequestId: 10), isFalse);
      expect(
        staleRunResultLogLine('/tmp/model.litertlm'),
        'Ignored stale run result for model.litertlm',
      );
      final idleInvalidation = invalidatedRunRequestUpdate(
        currentRequestId: 10,
        running: false,
        activeRunRequest: null,
      );
      expect(idleInvalidation.currentRequestId, 11);
      expect(idleInvalidation.running, isFalse);
      expect(idleInvalidation.activeRunRequest, isNull);

      final activeInvalidation = invalidatedRunRequestUpdate(
        currentRequestId: 10,
        running: true,
        activeRunRequest: 10,
      );
      expect(activeInvalidation.currentRequestId, 11);
      expect(activeInvalidation.running, isFalse);
      expect(activeInvalidation.activeRunRequest, isNull);

      final activation = activatedRunRequestUpdate(12);
      expect(activation.running, isTrue);
      expect(activation.activeRunRequest, 12);

      final matchingCompletion = completedRunRequestUpdate(
        requestId: 12,
        running: true,
        activeRunRequest: 12,
      );
      expect(matchingCompletion.shouldApply, isTrue);
      expect(matchingCompletion.running, isFalse);
      expect(matchingCompletion.activeRunRequest, isNull);

      final staleCompletion = completedRunRequestUpdate(
        requestId: 12,
        running: false,
        activeRunRequest: null,
      );
      expect(staleCompletion.shouldApply, isFalse);
      expect(staleCompletion.running, isFalse);
      expect(staleCompletion.activeRunRequest, isNull);
      expect(
        nativeBridgeInvocationLog(
          runMode: RunMode.text,
          maxGeneratedTokens: 99,
        ),
        'Using Aqli Edge native bridge through Flutter plugin (maxTokens=32)',
      );
      expect(
        nativeBridgeInvocationLog(runMode: RunMode.tts, maxGeneratedTokens: 8),
        'Using Aqli Edge native bridge through Flutter plugin (maxTokens=0)',
      );
      expect(
        nativeBridgeInvocationLog(
          runMode: RunMode.vision,
          maxGeneratedTokens: 99,
        ),
        'Using Aqli Edge native bridge through Flutter plugin (maxTokens=32)',
      );
    });

    test('builds native operation requests from run mode', () {
      expect(nativeModeForRunMode(RunMode.text), 'text');
      expect(nativeModeForRunMode(RunMode.tts), 'tts');
      expect(nativeModeForRunMode(RunMode.stt), 'stt');
      expect(nativeModeForRunMode(RunMode.vision), 'vision');
      expect(
        runPromptForRunMode(
          runMode: RunMode.stt,
          prompt: 'ignored',
          sttAudioPath: ' /tmp/audio.wav ',
        ),
        '/tmp/audio.wav',
      );
      expect(
        userChatTextForRunMode(
          runMode: RunMode.stt,
          prompt: 'ignored',
          sttAudioPath: '/tmp/audio.wav',
        ),
        'Transcribe audio: audio.wav',
      );
      expect(
        runPromptForRunMode(
          runMode: RunMode.vision,
          prompt: ' what is shown? ',
          visionImagePath: ' /tmp/frame.png ',
        ),
        'what is shown?',
      );
      expect(
        runInputPathForRunMode(
          runMode: RunMode.vision,
          sttAudioPath: '',
          visionImagePath: ' /tmp/frame.png ',
        ),
        '/tmp/frame.png',
      );
      expect(
        userChatTextForRunMode(
          runMode: RunMode.vision,
          prompt: 'Describe it',
          visionImagePath: '/tmp/frame.png',
        ),
        'Analyze image: frame.png\nDescribe it',
      );

      const snapshot = RunRequestSnapshot(
        runMode: RunMode.text,
        selectedFormat: AqliEdgeModelFormat.litert,
        ttsOutputMode: TtsOutputMode.play,
        voice: ' en female ',
        maxGeneratedTokens: 99,
      );
      expect(snapshot.isTts, isFalse);
      expect(snapshot.formatWarning, isNull);
      expect(
        snapshot.requestLogLine('/tmp/model.litertlm'),
        'Running text request format=litert model=/tmp/model.litertlm',
      );
      expect(
        snapshot.bridgeInvocationLog(),
        'Using Aqli Edge native bridge through Flutter plugin (maxTokens=32)',
      );
      final snapshotRequest = snapshot.edgeTextRequest(
        prompt: 'hello',
        modelPath: '/tmp/model.litertlm',
      );
      expect(snapshotRequest.mode, 'text');
      expect(snapshotRequest.maxGeneratedTokens, maximumGeneratedTokens);
      final snapshotOperationRequest = snapshot.edgeOperationRequest(
        prompt: 'hello',
        modelPath: '/tmp/model.litertlm',
      );
      expect(snapshotOperationRequest, isA<AqliEdgeOperationRequest>());
      expect(snapshotOperationRequest, isNot(isA<AqliEdgeTextRequest>()));
      expect(snapshotOperationRequest.mode, 'text');
      expect(
        snapshotOperationRequest.maxGeneratedTokens,
        maximumGeneratedTokens,
      );

      final textRequest = edgeTextRequestForRunMode(
        runMode: RunMode.text,
        selectedFormat: AqliEdgeModelFormat.litert,
        prompt: 'hello',
        modelPath: '/tmp/model.litertlm',
        voice: ' en female ',
        maxGeneratedTokens: 99,
      );
      expect(textRequest.mode, 'text');
      expect(textRequest.voice, isNull);
      expect(textRequest.outputPath, isNull);
      expect(textRequest.maxGeneratedTokens, maximumGeneratedTokens);

      final ttsRequest = edgeTextRequestForRunMode(
        runMode: RunMode.tts,
        selectedFormat: AqliEdgeModelFormat.onnx,
        prompt: 'hello',
        modelPath: '/tmp/model.onnx',
        voice: ' en female ',
        outputPath: '/tmp/voice.wav',
        maxGeneratedTokens: 4,
      );
      expect(ttsRequest.mode, 'tts');
      expect(ttsRequest.voice, 'en female');
      expect(ttsRequest.outputPath, '/tmp/voice.wav');
      expect(ttsRequest.maxGeneratedTokens, isNull);

      const ttsSnapshot = RunRequestSnapshot(
        runMode: RunMode.tts,
        selectedFormat: AqliEdgeModelFormat.litert,
        ttsOutputMode: TtsOutputMode.save,
        voice: ' en female ',
        maxGeneratedTokens: 4,
      );
      expect(ttsSnapshot.isTts, isTrue);
      expect(
        ttsSnapshot.formatWarning,
        'TTS usually needs a TTS-capable model; selected format is litert',
      );
      expect(
        ttsSnapshot
            .edgeOperationRequest(
              prompt: 'hello',
              modelPath: '/tmp/model.litertlm',
              outputPath: '/tmp/voice.wav',
            )
            .voice,
        'en female',
      );

      final sttRequest = edgeTextRequestForRunMode(
        runMode: RunMode.stt,
        selectedFormat: AqliEdgeModelFormat.onnx,
        prompt: '',
        inputPath: '/tmp/audio.wav',
        modelPath: '/tmp/whisper.onnx',
        voice: ' en female ',
        maxGeneratedTokens: 4,
      );
      expect(sttRequest.mode, 'stt');
      expect(sttRequest.prompt, '');
      expect(sttRequest.inputPath, '/tmp/audio.wav');
      expect(sttRequest.nativePrompt, '/tmp/audio.wav');
      expect(sttRequest.voice, isNull);
      expect(sttRequest.outputPath, isNull);
      expect(sttRequest.maxGeneratedTokens, isNull);

      final visionRequest = edgeTextRequestForRunMode(
        runMode: RunMode.vision,
        selectedFormat: AqliEdgeModelFormat.litert,
        prompt: 'describe the image',
        inputPath: '/tmp/cup.png',
        modelPath: '/tmp/vision.litertlm',
        voice: ' en female ',
        maxGeneratedTokens: 99,
      );
      expect(visionRequest.mode, 'vision');
      expect(visionRequest.prompt, 'describe the image');
      expect(visionRequest.inputPath, '/tmp/cup.png');
      expect(
        visionRequest.nativePrompt,
        'image: /tmp/cup.png\nprompt: describe the image',
      );
      expect(visionRequest.voice, isNull);
      expect(visionRequest.outputPath, isNull);
      expect(visionRequest.maxGeneratedTokens, maximumGeneratedTokens);

      final visionOperation = edgeOperationRequestForRunMode(
        runMode: RunMode.vision,
        selectedFormat: AqliEdgeModelFormat.litert,
        prompt: 'what is shown?',
        inputPath: '/tmp/frame.png',
        modelPath: '/tmp/vision.litertlm',
        voice: '',
        maxGeneratedTokens: 8,
      );
      expect(visionOperation.inputPath, '/tmp/frame.png');
      expect(
        visionOperation.toMap(),
        containsPair('inputPath', '/tmp/frame.png'),
      );
      expect(
        visionOperation.toMap(),
        containsPair('prompt', 'image: /tmp/frame.png\nprompt: what is shown?'),
      );
    });
  });
}

AqliEdgeNativeRunResult _nativeRunResult(String text) {
  return AqliEdgeNativeRunResult(
    result: AqliEdgeTextResult.parse(text),
    readiness: _textReadiness(null),
  );
}

AqliEdgeNativeModelReadinessContract _textReadiness(
  AqliEdgeModelProbe? probe, {
  String prompt = 'hello',
}) {
  final request =
      const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ).operationRequestContractFor(
        AqliEdgeTextRequest(prompt: prompt, modelPath: '/tmp/model.litertlm'),
        const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: true,
            message: 'delegate runnable',
          ),
        ],
      );
  return request.readinessWithProbe(probe);
}
