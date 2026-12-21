import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/model_uri.dart';
import 'model_diagnostics.dart';
import 'model_preparation_lifecycle.dart';

export 'model_preparation_lifecycle.dart';

class WarmModelStateUpdate {
  const WarmModelStateUpdate({required this.cacheKey, required this.status});

  final String? cacheKey;
  final String status;
}

class NativeAccessRetryDecision {
  const NativeAccessRetryDecision({
    required this.shouldRetry,
    required this.diagnosticsText,
    this.logLine,
  });

  final bool shouldRetry;
  final String diagnosticsText;
  final String? logLine;
}

class WarmModelActionMessage {
  const WarmModelActionMessage({required this.status, required this.logLine});

  final String status;
  final String logLine;
}

class CachedModelPreparationResult {
  const CachedModelPreparationResult({
    required this.preparation,
    required this.probe,
    required this.diagnostics,
    required this.logLine,
  });

  final AqliEdgeNativeModelPreparation preparation;
  final AqliEdgeModelProbe probe;
  final AqliEdgeAdapterDiagnostics? diagnostics;
  final String logLine;
}

class ModelPreparationStateUpdate {
  const ModelPreparationStateUpdate({
    required this.probe,
    required this.diagnostics,
    required this.tokenizerImportStatus,
    required this.readinessCacheKey,
    required this.readinessCacheProbe,
    required this.readinessCacheDiagnostics,
    required this.warmState,
    required this.logLines,
  });

  final AqliEdgeModelProbe? probe;
  final AqliEdgeAdapterDiagnostics? diagnostics;
  final String? tokenizerImportStatus;
  final String? readinessCacheKey;
  final AqliEdgeModelProbe? readinessCacheProbe;
  final AqliEdgeAdapterDiagnostics? readinessCacheDiagnostics;
  final WarmModelStateUpdate? warmState;
  final List<String> logLines;
}

class ModelPreparationFailureStateUpdate {
  const ModelPreparationFailureStateUpdate({
    required this.probe,
    required this.diagnostics,
    required this.readinessCacheKey,
    required this.readinessCacheProbe,
    required this.readinessCacheDiagnostics,
    required this.warmModelCacheKey,
    required this.warmModelStatus,
    required this.probingModel,
    required this.warmingModel,
  });

  final AqliEdgeModelProbe? probe;
  final AqliEdgeAdapterDiagnostics? diagnostics;
  final String? readinessCacheKey;
  final AqliEdgeModelProbe? readinessCacheProbe;
  final AqliEdgeAdapterDiagnostics? readinessCacheDiagnostics;
  final String? warmModelCacheKey;
  final String warmModelStatus;
  final bool probingModel;
  final bool warmingModel;
}

class StaleModelPreparationException implements Exception {
  const StaleModelPreparationException(this.modelPath);

  final String modelPath;

  @override
  String toString() => staleModelPreparationLogLine(modelPath);
}

typedef NativeReadinessForProbe =
    AqliEdgeNativeModelReadinessContract? Function(AqliEdgeModelProbe probe);

String modelReadinessCacheKey({
  required AqliEdgeModelFormat format,
  required String nativeMode,
  required String modelPath,
  String fileFingerprint = '',
}) {
  final suffix = fileFingerprint.trim();
  return suffix.isEmpty
      ? '${format.value}|$nativeMode|$modelPath'
      : '${format.value}|$nativeMode|$modelPath|files:$suffix';
}

Future<String> modelReadinessFileFingerprint({
  required String modelPath,
  Iterable<String> sidecarFiles = defaultAqliEdgeModelSidecarFiles,
}) async {
  final entries = <String>[];
  final seen = <String>{};

  Future<void> addFile(String label, String path) async {
    try {
      final stat = await File(path).stat();
      if (stat.type == FileSystemEntityType.file) {
        entries.add(
          '$label:${stat.size}:${stat.modified.microsecondsSinceEpoch}',
        );
      } else {
        entries.add('$label:missing');
      }
    } catch (error) {
      entries.add('$label:unreadable:${error.runtimeType}');
    }
  }

  await addFile('model', modelPath);
  final modelDir = p.dirname(modelPath);
  for (final rawFilename in sidecarFiles) {
    final filename = rawFilename.trim();
    if (filename.isEmpty ||
        p.basename(filename) != filename ||
        !seen.add(filename)) {
      continue;
    }
    await addFile(filename, p.join(modelDir, filename));
  }
  return entries.join(',');
}

String staleRunPreparationLogLine(String modelPath) {
  return 'Run cancelled because model preparation became stale for '
      '${p.basename(modelPath)}';
}

String preparingModelStatus(String modelPath) {
  return 'Preparing ${p.basename(modelPath)}';
}

WarmModelActionMessage warmModelNoSelectionMessage() {
  return const WarmModelActionMessage(
    status: 'No model selected',
    logLine: 'Warm skipped: no model selected',
  );
}

WarmModelActionMessage warmModelSkippedMessage(String message) {
  return WarmModelActionMessage(
    status: 'Warm skipped: $message',
    logLine: 'Warm skipped: $message',
  );
}

String warmModelAlreadyWarmLogLine(String modelPath) {
  return 'Native model cache already warm for ${p.basename(modelPath)}';
}

String cachedModelReadinessLogLine(String modelPath) {
  return 'Using cached model readiness for ${p.basename(modelPath)}';
}

String? tokenizerImportStatusForProbe(AqliEdgeModelProbe? probe) {
  final tokenizerPath = probe?.modelTokenizerPath.trim();
  if (tokenizerPath == null || tokenizerPath.isEmpty) {
    return null;
  }
  final tokenizerName = p.basename(tokenizerPath).trim();
  return 'Ready: ${tokenizerName.isEmpty ? 'tokenizer.json' : tokenizerName}';
}

String releasedWarmModelStatus() {
  return 'Released';
}

String releaseWarmModelFailedStatus(String message) {
  return 'Release failed: $message';
}

WarmModelStateUpdate? warmModelStateForPreparation({
  required AqliEdgeNativeModelPreparation preparation,
  required String modelPath,
  required String cacheKey,
}) {
  if (preparation.warmed) {
    return WarmModelStateUpdate(
      cacheKey: cacheKey,
      status: 'Warm: ${p.basename(modelPath)}',
    );
  }
  if (preparation.hasWarmError) {
    return WarmModelStateUpdate(
      cacheKey: null,
      status: 'Warm failed: ${preparation.warmError}',
    );
  }
  final skippedReason = preparation.actionableWarmSkippedReason;
  if (skippedReason != null) {
    return WarmModelStateUpdate(
      cacheKey: null,
      status: 'Not warmed: $skippedReason',
    );
  }
  return null;
}

CachedModelPreparationResult? cachedModelPreparationResult({
  required String modelPath,
  required String cacheKey,
  required String? readinessCacheKey,
  required AqliEdgeModelProbe? readinessCacheProbe,
  required AqliEdgeAdapterDiagnostics? readinessCacheDiagnostics,
  required String? warmModelCacheKey,
  required NativeReadinessForProbe readinessForProbe,
}) {
  if (readinessCacheKey != cacheKey || readinessCacheProbe == null) {
    return null;
  }

  final readiness = readinessForProbe(readinessCacheProbe);
  if (readiness == null) {
    throw StateError('native runtime is unavailable');
  }

  final warmed = warmModelCacheKey == cacheKey;
  return CachedModelPreparationResult(
    probe: readinessCacheProbe,
    diagnostics: readinessCacheDiagnostics,
    logLine: cachedModelReadinessLogLine(modelPath),
    preparation: AqliEdgeNativeModelPreparation(
      readiness: readiness,
      diagnostics: readinessCacheDiagnostics,
      warmed: warmed,
      warmSkippedReason: warmed ? null : 'cache not warm yet',
    ),
  );
}

List<String> modelPreparationSummaryLogLines(
  AqliEdgeNativeModelPreparation preparation,
) {
  final lines = ['Model preparation: ${preparation.readiness.summary}'];
  if (preparation.nextStep != preparation.readiness.summary) {
    lines.add('Model preparation next: ${preparation.nextStep}');
  }
  return lines;
}

List<String> modelPreparationFollowupLogLines({
  required AqliEdgeNativeModelPreparation preparation,
  required String modelPath,
}) {
  return [
    if (preparation.diagnostics != null)
      'Adapter next step: ${preparation.diagnostics!.nextStep}',
    if (preparation.hasDiagnosticsError)
      'Adapter diagnostics unavailable: ${preparation.diagnosticsError}',
    if (preparation.warmed)
      'Native model cache warmed for ${p.basename(modelPath)}'
    else if (preparation.hasWarmError)
      'Native model cache warm failed: ${preparation.warmError}'
    else if (preparation.actionableWarmSkippedReason != null)
      'Native model cache not warmed: '
          '${preparation.actionableWarmSkippedReason}',
  ];
}

ModelPreparationStateUpdate modelPreparationStateUpdate({
  required AqliEdgeNativeModelPreparation preparation,
  required String modelPath,
  required String cacheKey,
}) {
  final probe = preparation.probe;
  final diagnostics = preparation.diagnostics;
  return ModelPreparationStateUpdate(
    probe: probe,
    diagnostics: diagnostics,
    tokenizerImportStatus: tokenizerImportStatusForProbe(probe),
    readinessCacheKey: probe == null ? null : cacheKey,
    readinessCacheProbe: probe,
    readinessCacheDiagnostics: diagnostics,
    warmState: warmModelStateForPreparation(
      preparation: preparation,
      modelPath: modelPath,
      cacheKey: cacheKey,
    ),
    logLines: List.unmodifiable([
      ...modelPreparationSummaryLogLines(preparation),
      if (probe != null) ...modelProbeLogLines(probe),
      ...modelPreparationFollowupLogLines(
        preparation: preparation,
        modelPath: modelPath,
      ),
    ]),
  );
}

ModelPreparationFailureStateUpdate modelPreparationFailureStateUpdate(
  String message,
) {
  return ModelPreparationFailureStateUpdate(
    probe: null,
    diagnostics: null,
    readinessCacheKey: null,
    readinessCacheProbe: null,
    readinessCacheDiagnostics: null,
    warmModelCacheKey: null,
    warmModelStatus: warmModelSkippedMessage(message).status,
    probingModel: false,
    warmingModel: false,
  );
}

NativeAccessRetryDecision nativeAccessRetryDecision({
  required String modelPath,
  required AqliEdgeNativeModelPreparation preparation,
  required bool Function(Object error) isFileAccessPermissionError,
}) {
  if (isMemoryModelPath(modelPath)) {
    return NativeAccessRetryDecision(
      shouldRetry: false,
      diagnosticsText: nativeAccessRetryDiagnosticsText(preparation),
    );
  }

  final diagnosticsText = nativeAccessRetryDiagnosticsText(preparation);
  if (!isFileAccessPermissionError(diagnosticsText)) {
    return NativeAccessRetryDecision(
      shouldRetry: false,
      diagnosticsText: diagnosticsText,
    );
  }

  return NativeAccessRetryDecision(
    shouldRetry: true,
    diagnosticsText: diagnosticsText,
    logLine:
        'Native probe could not read the model path; importing and retrying once',
  );
}

String nativeAccessRetryDiagnosticsText(
  AqliEdgeNativeModelPreparation preparation,
) {
  final probe = preparation.probe;
  return [
    preparation.nextStep,
    preparation.readiness.failureMessage,
    preparation.actionableWarmSkippedReason,
    probe?.message,
    probe?.actionableMessage,
    probe?.modelInspection,
  ].whereType<String>().join(' ');
}

AqliEdgeModelProbe failedModelProbeForProbeError({
  required Object error,
  required String modelPath,
  required AqliEdgeModelFormat selectedFormat,
  required String nativeMode,
}) {
  final bridgeOnly = isMemoryModelPath(modelPath);
  return AqliEdgeModelProbe(
    ready: false,
    status: 1,
    code: 'AQLI_EDGE_INVALID_ARGUMENT',
    message: error.toString(),
    modelPath: modelPath,
    format: selectedFormat,
    mode: nativeMode,
    requiredFeature: nativeMode == 'tts' ? 'tts' : 'text',
    backendLinked: false,
    bridgeOnly: bridgeOnly,
    delegateName: bridgeOnly
        ? 'aqli-edge-bridge'
        : '${selectedFormat.value}-native',
    delegateKind: bridgeOnly ? 'bridge' : selectedFormat.value,
    delegateLinked: bridgeOnly,
    delegateRunnable: false,
    delegateMessage: 'probe failed before native delegate selection',
  );
}
