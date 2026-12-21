import 'dart:async';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import 'native_run_diagnostics.dart';

export 'native_operation_requests.dart';
export 'native_run_diagnostics.dart';
export 'run_request_lifecycle.dart';

class RunResultPresentation {
  const RunResultPresentation({
    required this.chatRole,
    required this.chatText,
    required this.rawText,
    required this.hasHiddenNativeDiagnostics,
  });

  final String chatRole;
  final String chatText;
  final String rawText;
  final bool hasHiddenNativeDiagnostics;
}

String nativeTextPreviewPlaceholder(AqliEdgeTextResult result) {
  switch (result.generatedTextStatus) {
    case 'tokenizer-unresolved':
      return 'Native preview generated token ids, but tokenizer text is unresolved.';
    case 'empty-stop':
      return 'Native preview stopped before producing readable text.';
    case 'empty':
    case 'none':
      return 'Native preview did not produce readable text yet.';
    default:
      return 'Native preview did not produce readable text yet.';
  }
}

class NativeRunUiPresentation {
  const NativeRunUiPresentation({
    required this.presentation,
    required this.diagnostics,
    required this.tokenizerImportStatus,
    required this.logLines,
    required this.shouldRecoverTokenizer,
    required this.shouldRecoverInput,
  });

  final RunResultPresentation presentation;
  final NativeRunDiagnostics? diagnostics;
  final String? tokenizerImportStatus;
  final List<String> logLines;
  final bool shouldRecoverTokenizer;
  final bool shouldRecoverInput;

  String get responseText => presentation.rawText;

  NativeRunUiPresentation withDiagnostics(NativeRunDiagnostics? value) {
    return NativeRunUiPresentation(
      presentation: presentation,
      diagnostics: value,
      tokenizerImportStatus: tokenizerImportStatus,
      logLines: logLines,
      shouldRecoverTokenizer: shouldRecoverTokenizer,
      shouldRecoverInput: shouldRecoverInput,
    );
  }
}

enum NativeInputRecoveryOutcome { recovered, unchanged }

class NativeInputRecoveryPlan {
  const NativeInputRecoveryPlan({
    required this.outcome,
    required this.runMode,
    required this.sourcePath,
    required this.recoveredPath,
    required this.message,
  });

  final NativeInputRecoveryOutcome outcome;
  final RunMode runMode;
  final String sourcePath;
  final String recoveredPath;
  final String message;

  bool get shouldRetry => outcome == NativeInputRecoveryOutcome.recovered;

  String? get retryInputPath => shouldRetry ? recoveredPath : null;
}

class NativeInputRecoveryRetryResult {
  const NativeInputRecoveryRetryResult({
    required this.runResult,
    required this.presentation,
    required this.logLines,
    required this.currentPresentationAlreadyLogged,
    required this.inputRecoveryStatus,
    required this.retried,
  });

  final AqliEdgeNativeRunResult runResult;
  final NativeRunUiPresentation presentation;
  final List<String> logLines;
  final bool currentPresentationAlreadyLogged;
  final String inputRecoveryStatus;
  final bool retried;
}

/// Result of restoring tokenizer sidecars and retrying a native text run once.
class NativeTokenizerRecoveryRetryResult {
  const NativeTokenizerRecoveryRetryResult({
    required this.runResult,
    required this.presentation,
    required this.logLines,
    required this.currentPresentationAlreadyLogged,
    required this.retried,
  });

  final AqliEdgeNativeRunResult runResult;
  final NativeRunUiPresentation presentation;
  final List<String> logLines;
  final bool currentPresentationAlreadyLogged;
  final bool retried;
}

String modelReadinessFailureMessage(
  AqliEdgeNativeModelReadinessContract readiness,
) {
  final failureMessage = readiness.failureMessage;
  if (failureMessage != null && failureMessage.isNotEmpty) {
    return failureMessage;
  }

  final probe = readiness.probe;
  if (probe != null) {
    return '${probe.code}: ${probe.message}';
  }

  return readiness.blockReason ?? 'Native model is not ready';
}

bool shouldLogLiteRtPreviewDecode(
  AqliEdgeNativeModelReadinessContract readiness,
) {
  final probe = readiness.probe;
  return probe != null && !probe.ready && readiness.canRunLiteRtNativePreview;
}

bool nativeRunNeedsInputRecovery({
  required RunMode runMode,
  required AqliEdgeTextResult result,
}) {
  if (runMode != RunMode.stt && runMode != RunMode.vision) {
    return false;
  }
  if (!result.fields.containsKey('inputReadable') || result.inputReadable) {
    return false;
  }
  return visibleNativeText(result.inputPath).isNotEmpty;
}

String nativeInputRecoveryLogLine(AqliEdgeTextResult result) {
  final status = nativeInputStatusText(result);
  if (status.isNotEmpty) {
    return 'Native input is not readable: $status';
  }
  final path = visibleNativeText(result.inputPath);
  return path.isEmpty
      ? 'Native input is not readable'
      : 'Native input is not readable: $path';
}

NativeInputRecoveryPlan nativeInputRecoveryPlan({
  required RunMode runMode,
  required String sourcePath,
  required String recoveredPath,
}) {
  final recovered = p.normalize(recoveredPath);
  final source = p.normalize(sourcePath);
  final isStt = runMode == RunMode.stt;
  final label = isStt ? 'STT' : 'Vision';
  final fileKind = isStt ? 'audio file' : 'image file';
  if (p.equals(recovered, source)) {
    return NativeInputRecoveryPlan(
      outcome: NativeInputRecoveryOutcome.unchanged,
      runMode: runMode,
      sourcePath: sourcePath,
      recoveredPath: recoveredPath,
      message:
          'Native $label input is already in the app sandbox but is still not '
          'readable; select the $fileKind again',
    );
  }
  return NativeInputRecoveryPlan(
    outcome: NativeInputRecoveryOutcome.recovered,
    runMode: runMode,
    sourcePath: sourcePath,
    recoveredPath: recoveredPath,
    message: 'Native $label input recovered in app sandbox: $recoveredPath',
  );
}

String nativeInputRetryLogLine(NativeInputRecoveryPlan plan) {
  return 'Retrying native run with recovered input: ${plan.recoveredPath}';
}

String nativeInputRetryStillUnreadableLogLine(AqliEdgeTextResult result) {
  final status = nativeInputStatusText(result);
  if (status.isNotEmpty) {
    return 'Recovered native input is still not readable: $status';
  }
  final path = visibleNativeText(result.inputPath);
  return path.isEmpty
      ? 'Recovered native input is still not readable'
      : 'Recovered native input is still not readable: $path';
}

bool nativeRunInputReadable(AqliEdgeTextResult result) {
  return result.fields.containsKey('inputReadable') && result.inputReadable;
}

String nativeInputRetryReadableLogLine(AqliEdgeTextResult result) {
  final status = nativeInputStatusText(result);
  return status.isEmpty
      ? 'Recovered native input is readable after retry'
      : 'Recovered native input is readable after retry: $status';
}

Future<NativeInputRecoveryRetryResult> recoverAndRetryNativeInput({
  required RunMode runMode,
  required AqliEdgeNativeRunResult runResult,
  required FutureOr<NativeInputRecoveryPlan?> Function(AqliEdgeTextResult)
  recoverInput,
  required FutureOr<AqliEdgeNativeRunResult> Function(String inputPath)
  retryInput,
}) async {
  var currentRunResult = runResult;
  var currentPresentation = presentNativeRunResult(
    runMode: runMode,
    runResult: currentRunResult,
  );
  final logLines = <String>[];
  var currentPresentationAlreadyLogged = false;
  var inputRecoveryStatus = '';
  var retried = false;

  if (currentPresentation.shouldRecoverInput) {
    logLines.addAll(currentPresentation.logLines);
    logLines.add(nativeInputRecoveryLogLine(currentRunResult.result));
    currentPresentationAlreadyLogged = true;

    final recovery = await recoverInput(currentRunResult.result);
    inputRecoveryStatus = recovery?.message ?? '';
    if (inputRecoveryStatus.isNotEmpty) {
      logLines.add(inputRecoveryStatus);
    }

    final retryInputPath = recovery?.retryInputPath;
    if (retryInputPath != null) {
      logLines.add(nativeInputRetryLogLine(recovery!));
      currentRunResult = await retryInput(retryInputPath);
      currentPresentation = presentNativeRunResult(
        runMode: runMode,
        runResult: currentRunResult,
      );
      retried = true;
      currentPresentationAlreadyLogged = false;

      if (currentPresentation.shouldRecoverInput) {
        inputRecoveryStatus = nativeInputRetryStillUnreadableLogLine(
          currentRunResult.result,
        );
        logLines.add(inputRecoveryStatus);
      } else if (nativeRunInputReadable(currentRunResult.result)) {
        inputRecoveryStatus = nativeInputRetryReadableLogLine(
          currentRunResult.result,
        );
        logLines.add(inputRecoveryStatus);
      }
    }
  }

  var diagnostics = currentPresentation.diagnostics;
  if (inputRecoveryStatus.isNotEmpty) {
    diagnostics =
        diagnostics?.withInputRecovery(inputRecoveryStatus) ??
        NativeRunDiagnostics(inputRecovery: inputRecoveryStatus);
  }

  return NativeInputRecoveryRetryResult(
    runResult: currentRunResult,
    presentation: currentPresentation.withDiagnostics(diagnostics),
    logLines: List.unmodifiable(logLines),
    currentPresentationAlreadyLogged: currentPresentationAlreadyLogged,
    inputRecoveryStatus: inputRecoveryStatus,
    retried: retried,
  );
}

String nativeTokenizerRetryLogLine() {
  return 'Retrying native run after tokenizer recovery';
}

Future<NativeTokenizerRecoveryRetryResult> recoverAndRetryNativeTokenizer({
  required RunMode runMode,
  required AqliEdgeNativeRunResult runResult,
  NativeRunUiPresentation? initialPresentation,
  bool initialPresentationAlreadyLogged = false,
  required FutureOr<bool> Function(AqliEdgeTextResult) recoverTokenizer,
  required FutureOr<AqliEdgeNativeRunResult> Function() retry,
}) async {
  var currentRunResult = runResult;
  var currentPresentation =
      initialPresentation ??
      presentNativeRunResult(runMode: runMode, runResult: currentRunResult);
  final logLines = <String>[];
  var currentPresentationAlreadyLogged = initialPresentationAlreadyLogged;
  var retried = false;

  if (currentPresentation.shouldRecoverTokenizer) {
    if (!currentPresentationAlreadyLogged) {
      logLines.addAll(currentPresentation.logLines);
      currentPresentationAlreadyLogged = true;
    }

    final recovered = await recoverTokenizer(currentRunResult.result);
    if (recovered) {
      logLines.add(nativeTokenizerRetryLogLine());
      currentRunResult = await retry();
      currentPresentation = presentNativeRunResult(
        runMode: runMode,
        runResult: currentRunResult,
      );
      currentPresentationAlreadyLogged = false;
      retried = true;
    }
  }

  return NativeTokenizerRecoveryRetryResult(
    runResult: currentRunResult,
    presentation: currentPresentation,
    logLines: List.unmodifiable(logLines),
    currentPresentationAlreadyLogged: currentPresentationAlreadyLogged,
    retried: retried,
  );
}

RunResultPresentation presentRunResult({
  required RunMode runMode,
  required AqliEdgeTextResult result,
}) {
  final rawText = result.rawText;
  final chatText = runMode == RunMode.tts
      ? rawText
      : runMode == RunMode.stt
      ? sttTranscriptText(result)
      : result.hasGeneratedTextPreview
      ? result.generatedTextPreview.trim()
      : result.hasNativeDiagnostics
      ? nativeTextPreviewPlaceholder(result)
      : result.displayText;
  return RunResultPresentation(
    chatRole: switch (runMode) {
      RunMode.text => 'assistant',
      RunMode.tts => 'tts',
      RunMode.stt => 'transcript',
      RunMode.vision => 'vision',
    },
    chatText: chatText,
    rawText: rawText,
    hasHiddenNativeDiagnostics:
        result.hasNativeDiagnostics && chatText != rawText,
  );
}

String sttTranscriptText(AqliEdgeTextResult result) {
  final preview = result.generatedTextPreview.trim();
  final previewStatus = result.generatedTextStatus.trim().toLowerCase();
  final previewLower = preview.toLowerCase();
  if (preview.isNotEmpty &&
      previewLower != 'hidden' &&
      previewLower != 'none' &&
      previewLower != 'unresolved' &&
      previewStatus != 'none' &&
      previewStatus != 'tokenizer-unresolved') {
    return preview;
  }

  final raw = result.rawText.trim();
  final withoutDiagnostics = _stripNativeDiagnosticSuffix(result, raw);
  final withoutPrefix = _stripSttTranscriptPrefix(withoutDiagnostics);
  return withoutPrefix.isEmpty ? raw : withoutPrefix;
}

String? sttTranscriptLogLine({
  required RunMode runMode,
  required RunResultPresentation presentation,
}) {
  if (runMode != RunMode.stt) {
    return null;
  }
  final transcript = safeNativeTokenText(presentation.chatText);
  if (transcript.isEmpty) {
    return null;
  }
  return 'Runtime transcript: $transcript';
}

String _stripNativeDiagnosticSuffix(AqliEdgeTextResult result, String text) {
  if (!result.hasNativeDiagnostics) {
    return text;
  }
  final open = text.indexOf('(');
  if (open <= 0) {
    return text;
  }
  return text.substring(0, open).trim();
}

String _stripSttTranscriptPrefix(String text) {
  final lower = text.toLowerCase();
  const prefixes = [
    'transcribed audio:',
    'transcript:',
    'transcription:',
    'stt transcript:',
    'speech to text:',
    'speech-to-text:',
  ];
  for (final prefix in prefixes) {
    if (lower.startsWith(prefix)) {
      return text.substring(prefix.length).trim();
    }
  }
  return text;
}

NativeRunUiPresentation presentNativeRunResult({
  required RunMode runMode,
  required AqliEdgeNativeRunResult runResult,
}) {
  final result = runResult.result;
  final presentation = presentRunResult(runMode: runMode, result: result);
  final logLines = <String>[
    'Runtime response received (${presentation.rawText.length} chars)',
    'Runtime readiness: ${runResult.readiness.summary}',
  ];
  final transcriptLog = sttTranscriptLogLine(
    runMode: runMode,
    presentation: presentation,
  );
  if (transcriptLog != null) {
    logLines.add(transcriptLog);
  }

  NativeRunDiagnostics? diagnostics;
  if (presentation.hasHiddenNativeDiagnostics) {
    final nativeDiagnostics = nativeRunDiagnostics(result);
    if (nativeDiagnostics.hasAny) {
      diagnostics = nativeDiagnostics;
    }

    final promptSeedLog = nativePromptSeedLogLine(result);
    if (promptSeedLog.isNotEmpty) {
      logLines.add(promptSeedLog);
    }
    if (nativeDiagnostics.promptPreview.isNotEmpty) {
      logLines.add(
        'Runtime prompt seed preview: ${nativeDiagnostics.promptPreview}',
      );
    }
    if (nativeDiagnostics.inputStatus.isNotEmpty) {
      logLines.add('Runtime input: ${nativeDiagnostics.inputStatus}');
    }
    if (nativeDiagnostics.generated.isNotEmpty) {
      logLines.add('Runtime preview: ${nativeDiagnostics.generated}');
    }
    if (nativeDiagnostics.stopTokens.isNotEmpty) {
      logLines.add('Runtime stop tokens: ${nativeDiagnostics.stopTokens}');
    }
    if (nativeDiagnostics.decode.isNotEmpty) {
      logLines.add('Runtime decode: ${nativeDiagnostics.decode}');
    }
    final candidatesLog = nativeNextTokenCandidatesLogLine(result);
    if (candidatesLog != null) {
      logLines.add(candidatesLog);
    }
    if (nativeDiagnostics.tokenizer.isNotEmpty) {
      logLines.add('Runtime tokenizer: ${nativeDiagnostics.tokenizer}');
    }
    logLines.add('Runtime diagnostic: ${presentation.rawText}');
  }

  return NativeRunUiPresentation(
    presentation: presentation,
    diagnostics: diagnostics,
    tokenizerImportStatus: tokenizerImportStatusForRunResult(result),
    logLines: List.unmodifiable(logLines),
    shouldRecoverTokenizer: result.nativePreviewNeedsTokenizer,
    shouldRecoverInput: nativeRunNeedsInputRecovery(
      runMode: runMode,
      result: result,
    ),
  );
}
