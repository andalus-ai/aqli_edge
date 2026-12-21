import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import 'native_stop_sources.dart';

const String modelDiagnosticsCopiedMessage =
    'Redacted model diagnostics copied';
const String modelDiagnosticsCopyFailedMessage =
    'Could not copy model diagnostics';

List<String> modelProbeLogLines(AqliEdgeModelProbe probe) {
  final lines = <String>[
    'Model probe: ${probe.code} (${probe.actionableMessage})',
  ];
  if (probe.actionableMessage != probe.message) {
    lines.add('Model delegate: ${probe.message}');
  }
  if (probe.modelInspection.isNotEmpty) {
    lines.add('Model inspection: ${probe.modelInspection}');
  }
  if (probe.modelSignatures.isNotEmpty) {
    lines.add('Model signatures: ${probe.modelSignatures}');
  }
  if (probe.modelTokenizerPath.isNotEmpty) {
    lines.add('Model tokenizer: ${probe.modelTokenizerPath}');
  }
  if (probe.modelGenerationConfigPath.isNotEmpty) {
    lines.add('Model generation config: ${probe.modelGenerationConfigPath}');
  }
  if (probe.modelGenerationStopTokens.isNotEmpty) {
    final source = nativeStopSourceSuffix(probe.modelGenerationStopSource);
    lines.add(
      'Model generation stops: ${probe.modelGenerationStopTokens}$source',
    );
  }
  if (probe.modelGraphMessage.isNotEmpty) {
    lines.add('Model graph: ${probe.modelGraphMessage}');
  }
  if (probe.modelGraphLayout.isNotEmpty) {
    lines.add(
      'Model graph layout: ${probe.modelGraphLayout} (${probe.modelGraphSegments})',
    );
  } else if (probe.modelGraphSegments.isNotEmpty) {
    lines.add('Model graph segments: ${probe.modelGraphSegments}');
  }
  if (probe.modelGraphAuxiliaryMessage.isNotEmpty) {
    lines.add(
      'Model auxiliary invocation: ${probe.modelGraphAuxiliaryMessage}',
    );
  }
  if (probe.modelGraphDecodeMessage.isNotEmpty) {
    lines.add('Model decode invocation: ${probe.modelGraphDecodeMessage}');
  }
  if (probe.modelGraphDecodeGreedyTokenId >= 0) {
    lines.add(
      'Model decode logits: greedy=${probe.modelGraphDecodeGreedyTokenId}, '
      'top=${probe.modelGraphDecodeTopTokenIds}, '
      'text=${probe.modelGraphDecodeTopTokenTexts}',
    );
  }
  if (probe.modelGraphIoSummary.isNotEmpty) {
    lines.add('Model graph I/O: ${probe.modelGraphIoSummary}');
  }
  if (probe.modelGraphInvocationPlan.isNotEmpty) {
    lines.add('Model invocation plan: ${probe.modelGraphInvocationPlan}');
  }
  return lines;
}

bool nativeRunNeedsTokenizer(AqliEdgeTextResult result) {
  return result.nativePreviewNeedsTokenizer;
}

String tokenizerRecoveryAttemptKey(String modelPath) {
  return p.normalize(modelPath);
}

bool markAutomaticTokenizerRecoveryAttempt({
  required Set<String> attemptedModelPaths,
  required String modelPath,
}) {
  return attemptedModelPaths.add(tokenizerRecoveryAttemptKey(modelPath));
}

void clearAutomaticTokenizerRecoveryAttempt({
  required Set<String> attemptedModelPaths,
  required String modelPath,
}) {
  attemptedModelPaths.remove(tokenizerRecoveryAttemptKey(modelPath));
}

String automaticTokenizerRecoveryAlreadyAttemptedLogLine(String modelPath) {
  return 'Tokenizer recovery already attempted for ${p.basename(modelPath)}; '
      'skipping automatic retry';
}

String exportModelDiagnostics({
  required ModelSource modelSource,
  required AqliEdgeModelFormat selectedFormat,
  required String? modelLabel,
  required String? selectedModelPath,
  required String typedModelPath,
  required String modelLifecycleSummary,
  required String modelPathReadiness,
  required String runTargetSummary,
  required String runPreflightSummary,
  required String modelLibraryStatus,
  required String currentModelLibraryStatus,
  String? currentModelLibraryCompatibility,
  String edgeModelDirectoryStatus = 'Not configured',
  String edgeModelDirectoryScanStatus = 'Not configured',
  String? edgeModelDirectoryScanDetails,
  String? edgeModelDirectoryScannedAt,
  String? localModelImportDetails,
  String? localImportCacheStatus,
  required String localImportStatus,
  required String remoteCacheStatus,
  required String tokenizerImportStatus,
  required String downloadStatus,
  required String nativeFormatReadiness,
  required String nativeFormatNextStep,
  required bool hasCurrentModelPath,
  required bool modelPathInAppSandbox,
  required bool hasPendingModelPathChange,
  required bool hasPendingModelPathClear,
  required bool probingModel,
  required String modelProbeSummary,
  required bool warmingModel,
  required String warmModelStatus,
  required bool showAdapterDiagnostics,
  required String adapterSummary,
  required String modelSegmentSummary,
  required String decodePlanSummary,
  required String adapterChecksSummary,
  required String adapterNextStep,
  DateTime? generatedAt,
}) {
  final lines = <String>[
    'Aqli Edge model diagnostics',
    'generatedAt: ${(generatedAt ?? DateTime.now()).toIso8601String()}',
    'source: ${modelSource.label}',
    'format: ${selectedFormat.value}',
    'selected: ${_valueOrNone(modelLabel)}',
    'selectedModelPath: ${_valueOrNone(selectedModelPath)}',
    'typedModelPath: ${_valueOrNone(typedModelPath)}',
    'hasCurrentModelPath: $hasCurrentModelPath',
    'modelPathInAppSandbox: $modelPathInAppSandbox',
    'pendingPathChange: $hasPendingModelPathChange',
    'pendingPathClear: $hasPendingModelPathClear',
    'lifecycle: ${_valueOrNone(modelLifecycleSummary)}',
    'path: ${_valueOrNone(modelPathReadiness)}',
    'runTarget: ${_valueOrNone(runTargetSummary)}',
    'runPreflight: ${_valueOrNone(runPreflightSummary)}',
    'library: ${_valueOrNone(modelLibraryStatus)}',
    'savedCurrent: ${_valueOrNone(currentModelLibraryStatus)}',
    'savedCompatibility: ${_valueOrNone(currentModelLibraryCompatibility)}',
    'edgeDirectory: ${_valueOrNone(edgeModelDirectoryStatus)}',
    'edgeDirectoryScan: ${_valueOrNone(edgeModelDirectoryScanStatus)}',
    'edgeDirectoryScanDetails: ${_valueOrNone(edgeModelDirectoryScanDetails)}',
    'edgeDirectoryScannedAt: ${_valueOrNone(edgeModelDirectoryScannedAt)}',
    'localImportDetails: ${_valueOrNone(localModelImportDetails)}',
    'localImportCache: ${_valueOrNone(localImportCacheStatus)}',
    'localImport: ${_valueOrNone(localImportStatus)}',
    'remoteCache: ${_valueOrNone(remoteCacheStatus)}',
    'tokenizer: ${_valueOrNone(tokenizerImportStatus)}',
    'download: ${_valueOrNone(downloadStatus)}',
    'nativeOperation: ${_valueOrNone(nativeFormatReadiness)}',
    'nativeNext: ${_valueOrNone(nativeFormatNextStep)}',
    'probing: $probingModel',
    'readiness: ${_valueOrNone(modelProbeSummary)}',
    'warming: $warmingModel',
    'warmCache: ${_valueOrNone(warmModelStatus)}',
  ];

  if (showAdapterDiagnostics) {
    lines.addAll([
      'adapter: ${_valueOrNone(adapterSummary)}',
      'segments: ${_valueOrNone(modelSegmentSummary)}',
      'decode: ${_valueOrNone(decodePlanSummary)}',
      'checks: ${_valueOrNone(adapterChecksSummary)}',
      'adapterNext: ${_valueOrNone(adapterNextStep)}',
    ]);
  } else {
    lines.add('adapter: unavailable');
  }

  return lines.join('\n');
}

String _valueOrNone(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? 'none' : trimmed;
}
