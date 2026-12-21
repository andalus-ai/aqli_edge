import 'package:aqli_edge/aqli_edge.dart';

import 'native_stop_sources.dart';

String nativeFormatReadinessSummary({
  required bool loadingRuntime,
  required AqliEdgeNativeRuntimeInfo? nativeInfo,
  required AqliEdgeModelFormat selectedFormat,
  required String nativeMode,
  required List<AqliEdgeNativeDelegate> delegates,
}) {
  if (loadingRuntime) {
    return 'Loading runtime';
  }
  final info = nativeInfo;
  if (info == null) {
    return 'Runtime unavailable';
  }
  final contract = info.modeContractFor(selectedFormat, nativeMode, delegates);
  if (!contract.satisfied) {
    return contract.summary;
  }
  final parts = [...contract.summaryParts];
  return parts.join(', ');
}

String nativeFormatNextStep({
  required bool loadingRuntime,
  required AqliEdgeNativeRuntimeInfo? nativeInfo,
  required AqliEdgeModelFormat selectedFormat,
  required String nativeMode,
  required List<AqliEdgeNativeDelegate> delegates,
}) {
  if (loadingRuntime) {
    return 'Wait for the runtime profile to load';
  }
  final info = nativeInfo;
  if (info == null) {
    return 'Rebuild or reload the Flutter plugin runtime';
  }
  return info.modeContractFor(selectedFormat, nativeMode, delegates).nextStep;
}

String modelProbeSummary({
  required bool probingModel,
  required AqliEdgeModelFormat selectedFormat,
  required String nativeMode,
  required AqliEdgeModelProbe? probe,
  required AqliEdgeModelProbe? readinessCacheProbe,
}) {
  if (probingModel) {
    return 'Checking ${selectedFormat.value} $nativeMode';
  }
  if (probe == null) {
    return 'Not checked';
  }
  final state = probe.ready ? 'Ready' : 'Not ready';
  final delegate = probe.delegateName.isEmpty
      ? probe.delegateKind
      : probe.delegateName;
  final delegateState = probe.delegateRunnable
      ? 'runnable'
      : probe.delegateLinked
      ? 'linked/not runnable'
      : 'not linked';
  final modelState = probe.modelFileChecked
      ? ', model=${_modelInspectionState(probe)}'
      : '';
  final cacheState = identical(readinessCacheProbe, probe) ? ', cached' : '';
  return '$state: ${probe.code} ($delegate $delegateState, feature=${probe.requiredFeature}$modelState$cacheState)';
}

String adapterDiagnosticsSummary(AqliEdgeAdapterDiagnostics? diagnostics) {
  if (diagnostics == null) {
    return 'Not checked';
  }
  final state = diagnostics.adapterRunnable
      ? 'runnable'
      : diagnostics.adapterLinked
      ? 'linked/not runnable'
      : 'not linked';
  return '${diagnostics.adapterName} $state, ${diagnostics.code}';
}

String modelSegmentSummary({
  required AqliEdgeModelProbe? probe,
  required AqliEdgeAdapterDiagnostics? diagnostics,
}) {
  final segmentCount =
      diagnostics?.modelSegmentCount ?? probe?.modelSegmentCount ?? 0;
  final loadableIndex =
      diagnostics?.modelLoadableSegmentIndex ??
      probe?.modelLoadableSegmentIndex ??
      -1;
  final loadableBytes =
      diagnostics?.modelLoadableSegmentBytes ??
      probe?.modelLoadableSegmentBytes ??
      0;
  final signatures =
      diagnostics?.modelSignatures ?? probe?.modelSignatures ?? '';
  final generationConfig =
      diagnostics?.modelGenerationConfigPath ??
      probe?.modelGenerationConfigPath ??
      '';
  final generationStops =
      diagnostics?.modelGenerationStopTokens ??
      probe?.modelGenerationStopTokens ??
      '';
  final generationStopSource =
      diagnostics?.modelGenerationStopSource ??
      probe?.modelGenerationStopSource ??
      '';
  final graphCompiled =
      diagnostics?.modelGraphCompiled ?? probe?.modelGraphCompiled ?? false;
  final graphAccelerated =
      diagnostics?.modelGraphFullyAccelerated ??
      probe?.modelGraphFullyAccelerated ??
      false;
  final graphLayout =
      diagnostics?.modelGraphLayout ?? probe?.modelGraphLayout ?? '';
  final graphSegments =
      diagnostics?.modelGraphSegments ?? probe?.modelGraphSegments ?? '';
  final auxInvoked =
      diagnostics?.modelGraphAuxiliaryInvoked ??
      probe?.modelGraphAuxiliaryInvoked ??
      0;
  final auxCompiled =
      diagnostics?.modelGraphAuxiliaryCompiled ??
      probe?.modelGraphAuxiliaryCompiled ??
      0;
  final auxOutputBytes =
      diagnostics?.modelGraphAuxiliaryOutputBytes ??
      probe?.modelGraphAuxiliaryOutputBytes ??
      0;
  final decodeInvoked =
      diagnostics?.modelGraphDecodeInvoked ??
      probe?.modelGraphDecodeInvoked ??
      0;
  final decodeCompiled =
      diagnostics?.modelGraphDecodeCompiled ??
      probe?.modelGraphDecodeCompiled ??
      0;
  final decodeLogitsBytes =
      diagnostics?.modelGraphDecodeLogitsBytes ??
      probe?.modelGraphDecodeLogitsBytes ??
      0;
  final decodeOutputBytes =
      diagnostics?.modelGraphDecodeOutputBytes ??
      probe?.modelGraphDecodeOutputBytes ??
      0;
  final decodeGreedyToken =
      diagnostics?.modelGraphDecodeGreedyTokenId ??
      probe?.modelGraphDecodeGreedyTokenId ??
      -1;
  final decodeTopTokens =
      diagnostics?.modelGraphDecodeTopTokenIds ??
      probe?.modelGraphDecodeTopTokenIds ??
      '';
  final decodeTopTokenTexts =
      diagnostics?.modelGraphDecodeTopTokenTexts ??
      probe?.modelGraphDecodeTopTokenTexts ??
      '';
  final graphInputs =
      diagnostics?.modelGraphInputCount ?? probe?.modelGraphInputCount ?? 0;
  final graphOutputs =
      diagnostics?.modelGraphOutputCount ?? probe?.modelGraphOutputCount ?? 0;
  final kvCaches =
      diagnostics?.modelGraphKvCacheCount ?? probe?.modelGraphKvCacheCount ?? 0;
  final tokenInputs =
      diagnostics?.modelGraphTokenInputCount ??
      probe?.modelGraphTokenInputCount ??
      0;
  final embeddingInputs =
      diagnostics?.modelGraphEmbeddingInputCount ??
      probe?.modelGraphEmbeddingInputCount ??
      0;
  final perLayerEmbeddingInputs =
      diagnostics?.modelGraphPerLayerEmbeddingInputCount ??
      probe?.modelGraphPerLayerEmbeddingInputCount ??
      0;
  final positionInputs =
      diagnostics?.modelGraphPositionInputCount ??
      probe?.modelGraphPositionInputCount ??
      0;
  final maskInputs =
      diagnostics?.modelGraphMaskInputCount ??
      probe?.modelGraphMaskInputCount ??
      0;
  final graphInputBytes =
      diagnostics?.modelGraphInputBytes ?? probe?.modelGraphInputBytes ?? 0;
  final graphOutputBytes =
      diagnostics?.modelGraphOutputBytes ?? probe?.modelGraphOutputBytes ?? 0;
  final parts = <String>[];
  if (segmentCount > 0) {
    parts.add('$segmentCount TFL3 segment${segmentCount == 1 ? '' : 's'}');
  }
  if (loadableIndex >= 0) {
    parts.add('segment $loadableIndex opens (${_formatBytes(loadableBytes)})');
  }
  if (signatures.isNotEmpty) {
    parts.add('signatures: $signatures');
  }
  if (generationConfig.isNotEmpty) {
    parts.add('generation config ready');
  }
  if (generationStops.isNotEmpty) {
    final source = nativeStopSourceSuffix(generationStopSource);
    parts.add('stop ids $generationStops$source');
  }
  if (graphLayout.isNotEmpty) {
    parts.add('layout $graphLayout');
  }
  if (graphSegments.isNotEmpty) {
    parts.add(graphSegments);
  }
  if (graphCompiled) {
    parts.add(graphAccelerated ? 'compiled accelerated' : 'compiled');
  }
  if (auxCompiled > 0 || auxInvoked > 0) {
    parts.add(
      'aux compiled=$auxCompiled invoked=$auxInvoked out=${_formatBytes(auxOutputBytes)}',
    );
  }
  if (decodeCompiled > 0 || decodeInvoked > 0) {
    parts.add(
      'decode compiled=$decodeCompiled invoked=$decodeInvoked logits=${_formatBytes(decodeLogitsBytes)} out=${_formatBytes(decodeOutputBytes)}',
    );
  }
  if (decodeGreedyToken >= 0) {
    parts.add(
      decodeTopTokenTexts.isNotEmpty
          ? 'greedy token=$decodeGreedyToken topText=$decodeTopTokenTexts'
          : decodeTopTokens.isEmpty
          ? 'greedy token=$decodeGreedyToken'
          : 'greedy token=$decodeGreedyToken top=$decodeTopTokens',
    );
  }
  if (graphInputs > 0 || graphOutputs > 0) {
    parts.add('decode io $graphInputs/$graphOutputs, kv=$kvCaches');
  }
  if (tokenInputs > 0 ||
      embeddingInputs > 0 ||
      perLayerEmbeddingInputs > 0 ||
      positionInputs > 0 ||
      maskInputs > 0) {
    parts.add(
      'map token=$tokenInputs emb=$embeddingInputs perLayer=$perLayerEmbeddingInputs pos=$positionInputs mask=$maskInputs',
    );
  }
  if (graphInputBytes > 0 || graphOutputBytes > 0) {
    parts.add(
      'buffers ${_formatBytes(graphInputBytes)} in/${_formatBytes(graphOutputBytes)} out',
    );
  }
  return parts.isEmpty ? 'No segment metadata' : parts.join(', ');
}

String decodePlanSummary({
  required AqliEdgeModelProbe? probe,
  required AqliEdgeAdapterDiagnostics? diagnostics,
}) {
  final plan =
      diagnostics?.modelGraphInvocationPlan ??
      probe?.modelGraphInvocationPlan ??
      '';
  if (plan.isNotEmpty) {
    return plan;
  }
  final inputs =
      diagnostics?.modelGraphDecodeInputs ?? probe?.modelGraphDecodeInputs;
  final outputs =
      diagnostics?.modelGraphDecodeOutputs ?? probe?.modelGraphDecodeOutputs;
  if ((inputs == null || inputs.isEmpty) &&
      (outputs == null || outputs.isEmpty)) {
    return 'No decode plan';
  }
  return [
    if (inputs != null && inputs.isNotEmpty) 'inputs: ${_compactBody(inputs)}',
    if (outputs != null && outputs.isNotEmpty)
      'outputs: ${_compactBody(outputs)}',
  ].join('; ');
}

String adapterChecksSummary(AqliEdgeAdapterDiagnostics? diagnostics) {
  if (diagnostics == null || diagnostics.checks.isEmpty) {
    return 'No checks';
  }
  return diagnostics.checks.entries
      .map((entry) => '${entry.key}=${entry.value ? 'ok' : 'pending'}')
      .join(', ');
}

String _modelInspectionState(AqliEdgeModelProbe probe) {
  if (!probe.modelFileReadable) {
    return 'not readable';
  }
  if (probe.modelNativeLoadable) {
    return '${probe.modelContainer} native-loadable';
  }
  if (probe.modelRecognized) {
    return '${probe.modelContainer} recognized';
  }
  return '${probe.modelContainer} unrecognized';
}

String _compactBody(String body) {
  final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length <= 160) {
    return text;
  }
  return '${text.substring(0, 157)}...';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kib = bytes / 1024;
  if (kib < 1024) {
    return '${kib.toStringAsFixed(1)} KiB';
  }
  final mib = kib / 1024;
  if (mib < 1024) {
    return '${mib.toStringAsFixed(1)} MiB';
  }
  final gib = mib / 1024;
  return '${gib.toStringAsFixed(1)} GiB';
}
