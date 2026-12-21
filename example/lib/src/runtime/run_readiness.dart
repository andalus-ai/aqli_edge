import 'package:aqli_edge/aqli_edge.dart';

import '../models/example_models.dart';

/// Describes whether the current UI and native contracts can start a run.
class RunReadinessState {
  const RunReadinessState({
    required this.blockReason,
    required this.summary,
    required this.willCheckModelBeforeRun,
  });

  final String? blockReason;
  final String summary;
  final bool willCheckModelBeforeRun;

  bool get canRun => blockReason == null;
}

String runPreflightStatusSummary(RunReadinessState runReadiness) {
  final blockReason = runReadiness.blockReason?.trim();
  if (blockReason != null && blockReason.isNotEmpty) {
    return 'Blocked: $blockReason';
  }

  final summary = runReadiness.summary.trim();
  if (summary.isEmpty) {
    return 'Ready';
  }
  if (summary.startsWith('Ready:')) {
    return summary;
  }
  return 'Ready: $summary';
}

String runTargetSummary({
  required RunMode runMode,
  required AqliEdgeModelFormat selectedFormat,
  required String nativeMode,
}) {
  final nativeModeLabel = nativeMode.trim();
  final format = selectedFormat.value;
  final base = '${runMode.label} on $format';
  if (nativeModeLabel.isEmpty) {
    return base;
  }
  return '$base (native: $nativeModeLabel)';
}

String? runPreflightBlockReason({
  required bool running,
  required bool downloading,
  required bool importingLocalModel,
  required bool pickingModel,
  required bool pickingModelDirectory,
  required bool pickingDownloadDirectory,
  required bool pickingTokenizer,
  required bool pickingSttAudio,
  required bool pickingVisionImage,
  required bool loadingRuntime,
  required bool pendingModelPathChange,
}) {
  if (running) {
    return 'Request is already running';
  }
  if (downloading) {
    return 'Wait for the model download to finish';
  }
  if (importingLocalModel) {
    return 'Wait for the local model import to finish';
  }
  if (pickingModel ||
      pickingModelDirectory ||
      pickingDownloadDirectory ||
      pickingTokenizer ||
      pickingSttAudio ||
      pickingVisionImage) {
    return 'Finish the open picker first';
  }
  if (loadingRuntime) {
    return 'Wait for the native runtime to load';
  }
  if (pendingModelPathChange) {
    return 'Apply model path changes before running';
  }
  return null;
}

String? modelProbeBlockReason({required bool probingModel}) {
  if (probingModel) {
    return 'Wait for the model check to finish';
  }
  return null;
}

String? runBlockReasonFromContracts({
  required String? preflightBlockReason,
  required AqliEdgeNativeOperationRequestContract? requestContract,
  required bool probingModel,
  required AqliEdgeModelProbe? probe,
}) {
  if (preflightBlockReason != null) {
    return preflightBlockReason;
  }
  if (requestContract == null) {
    return 'Native runtime is unavailable';
  }

  final requestBlockReason = requestContract.blockReason;
  if (requestBlockReason != null) {
    return requestBlockReason;
  }
  if (!requestContract.requiresModelReadinessCheck) {
    return null;
  }

  final probeBlockReason = modelProbeBlockReason(probingModel: probingModel);
  if (probeBlockReason != null) {
    return probeBlockReason;
  }
  return requestContract.readinessWithProbe(probe).blockReason;
}

String runReadinessSummaryFromContract({
  required String? blockReason,
  required AqliEdgeNativeModelReadinessContract? readiness,
}) {
  if (blockReason != null) {
    return blockReason;
  }
  return readiness?.summary ?? 'Runtime unavailable';
}

bool willCheckModelBeforeRun({
  required String? blockReason,
  required AqliEdgeNativeModelReadinessContract? readiness,
}) {
  if (blockReason != null) {
    return false;
  }
  final contract = readiness;
  if (contract == null || !contract.requiresModelReadinessCheck) {
    return false;
  }
  return contract.probe == null && contract.ready;
}

RunReadinessState runReadinessStateFromContracts({
  required String? preflightBlockReason,
  required AqliEdgeNativeOperationRequestContract? requestContract,
  required bool probingModel,
  required AqliEdgeModelProbe? probe,
}) {
  final blockReason = runBlockReasonFromContracts(
    preflightBlockReason: preflightBlockReason,
    requestContract: requestContract,
    probingModel: probingModel,
    probe: probe,
  );
  final readiness = requestContract?.readinessWithProbe(probe);
  return RunReadinessState(
    blockReason: blockReason,
    summary: runReadinessSummaryFromContract(
      blockReason: blockReason,
      readiness: readiness,
    ),
    willCheckModelBeforeRun: willCheckModelBeforeRun(
      blockReason: blockReason,
      readiness: readiness,
    ),
  );
}

String runActionButtonLabel({
  required RunMode runMode,
  required RunReadinessState runReadiness,
  required bool running,
}) {
  if (running) {
    return 'Running';
  }
  if (runReadiness.canRun && runReadiness.willCheckModelBeforeRun) {
    return 'Check & Run ${runMode.label}';
  }
  return 'Run ${runMode.label}';
}
