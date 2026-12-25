import 'aqli_edge_capability.dart';
import 'aqli_edge_platform_interface.dart';
import 'aqli_edge_profile.dart';

export 'aqli_edge_bundle_audit.dart';
export 'aqli_edge_profile.dart';
export 'aqli_edge_capability.dart';

class AqliEdgeRuntimeException implements Exception {
  const AqliEdgeRuntimeException(this.message, this.info);

  final String message;
  final AqliEdgeNativeRuntimeInfo info;

  AqliEdgeNativeRuntimeContract get contract => info.nativeEdgeContract;

  @override
  String toString() => 'AqliEdgeRuntimeException: $message';
}

class AqliEdgeNativeRuntimeHealth {
  const AqliEdgeNativeRuntimeHealth({
    required this.info,
    required this.delegates,
  });

  final AqliEdgeNativeRuntimeInfo info;
  final List<AqliEdgeNativeDelegate> delegates;

  AqliEdgeNativeRuntimeContract get runtimeContract => info.nativeEdgeContract;

  List<AqliEdgeNativeFormatContract> get formatContracts {
    return AqliEdgeModelFormat.values
        .map((format) => info.formatContractFor(format, delegates))
        .toList(growable: false);
  }

  bool get nativeBridgeReady => runtimeContract.satisfied;

  bool get hasBridgeSmokeDelegate {
    return delegates.any(
      (delegate) =>
          delegate.kind == 'bridge' && delegate.linked && delegate.runnable,
    );
  }

  bool get modelLifecycleReady {
    return nativeBridgeReady &&
        formatContracts.any(
          (contract) =>
              contract.profileSupportsFormat && contract.delegateLinked,
        );
  }

  bool get nativeTextReady {
    return nativeBridgeReady &&
        formatContracts.any(
          (contract) =>
              contract.profileSupportsFormat &&
              contract.delegateRunnable &&
              contract.textGenerationRunnable,
        );
  }

  bool get ready =>
      nativeBridgeReady &&
      (nativeTextReady || modelLifecycleReady || hasBridgeSmokeDelegate);

  String? get blockReason {
    final runtimeBlockReason = runtimeContract.blockReason;
    if (runtimeBlockReason != null) {
      return runtimeBlockReason;
    }
    if (ready) {
      return null;
    }
    for (final contract in formatContracts) {
      final reason = contract.blockReason;
      if (reason != null) {
        return reason;
      }
    }
    return 'No runnable native bridge capability was reported';
  }

  String get summary {
    final reason = blockReason;
    if (reason != null) {
      return 'blocked: $reason';
    }
    if (nativeTextReady) {
      return 'Ready: native text runtime';
    }
    if (modelLifecycleReady) {
      return 'Ready: native model lifecycle';
    }
    return 'Ready: memory bridge smoke';
  }

  String get nextStep {
    final runtimeBlockReason = runtimeContract.blockReason;
    if (runtimeBlockReason != null) {
      return '$runtimeBlockReason. Rebuild mobile runtime and reload the Flutter plugin.';
    }
    if (nativeTextReady) {
      return 'Probe or run the selected model';
    }
    if (modelLifecycleReady) {
      for (final contract in formatContracts) {
        if (contract.delegateLinked && !contract.delegateRunnable) {
          return contract.nextStep;
        }
      }
      return 'Probe a model; adapter diagnostics will show remaining native work';
    }
    if (hasBridgeSmokeDelegate) {
      return 'Run a memory bridge smoke request or package a native model delegate';
    }
    for (final contract in formatContracts) {
      return contract.nextStep;
    }
    return 'Build the mobile runtime with at least one model format enabled';
  }

  Map<String, Object?> toMap() {
    return {
      'ready': ready,
      'nativeBridgeReady': nativeBridgeReady,
      'modelLifecycleReady': modelLifecycleReady,
      'nativeTextReady': nativeTextReady,
      'hasBridgeSmokeDelegate': hasBridgeSmokeDelegate,
      'summary': summary,
      'nextStep': nextStep,
      'blockReason': blockReason,
      'runtime': info.toMap(),
      'runtimeContract': runtimeContract.toMap(),
      'delegates': delegates.map((delegate) => delegate.toMap()).toList(),
      'formats': formatContracts.map((contract) => contract.toMap()).toList(),
    };
  }
}

class AqliEdgeNativeRunResult {
  const AqliEdgeNativeRunResult({
    required this.result,
    required this.readiness,
  });

  final AqliEdgeTextResult result;
  final AqliEdgeNativeModelReadinessContract readiness;

  String get rawText => result.rawText;

  String get displayText => result.displayText;

  bool get hasNativeDiagnostics => result.hasNativeDiagnostics;

  int get generatedTokenCount => result.generatedTokenCount;

  int get requestedGeneratedTokens => result.requestedGeneratedTokens;

  Map<String, Object?> toMap() {
    return {'result': result.toMap(), 'readiness': readiness.toMap()};
  }
}

class AqliEdgeNativeSmokeTestResult {
  const AqliEdgeNativeSmokeTestResult({
    required this.health,
    required this.request,
    required this.runRequested,
    this.readiness,
    this.run,
    this.error,
  });

  final AqliEdgeNativeRuntimeHealth health;
  final AqliEdgeOperationRequest request;
  final bool runRequested;
  final AqliEdgeNativeModelReadinessContract? readiness;
  final AqliEdgeNativeRunResult? run;
  final String? error;

  bool get runtimeReady => health.nativeBridgeReady;

  bool get modelReady => readiness?.ready ?? false;

  bool get runReady => run != null;

  bool get hasError => error != null && error!.trim().isNotEmpty;

  bool get passed {
    return !hasError &&
        runtimeReady &&
        modelReady &&
        (!runRequested || runReady);
  }

  String get summary {
    if (passed) {
      return runRequested
          ? 'Passed: native runtime, model readiness, and run'
          : 'Passed: native runtime and model readiness';
    }
    if (hasError) {
      return 'Failed: $error';
    }
    final checkedReadiness = readiness;
    if (!runtimeReady || checkedReadiness == null) {
      return health.summary;
    }
    return checkedReadiness.summary;
  }

  String get nextStep {
    if (passed) {
      return 'Native smoke passed';
    }
    if (hasError) {
      return error!;
    }
    final checkedReadiness = readiness;
    if (!runtimeReady || checkedReadiness == null) {
      return health.nextStep;
    }
    if (!checkedReadiness.ready) {
      return checkedReadiness.nextStep;
    }
    return runRequested
        ? 'Run request did not produce a result'
        : 'Run native operation smoke request';
  }

  Map<String, Object?> toMap() {
    return {
      'passed': passed,
      'runtimeReady': runtimeReady,
      'modelReady': modelReady,
      'runRequested': runRequested,
      'runReady': runReady,
      'summary': summary,
      'nextStep': nextStep,
      'error': error,
      'request': request.toMap(),
      'health': health.toMap(),
      if (readiness != null) 'readiness': readiness!.toMap(),
      if (run != null) 'run': run!.toMap(),
    };
  }
}

@Deprecated(
  'Use AqliEdgeNativeRunResult; native runs now cover text, TTS, and STT.',
)
class AqliEdgeNativeTextRunResult extends AqliEdgeNativeRunResult {
  const AqliEdgeNativeTextRunResult({
    required super.result,
    required super.readiness,
  });
}

class AqliEdgeNativeModelPreparation {
  const AqliEdgeNativeModelPreparation({
    required this.readiness,
    this.diagnostics,
    this.diagnosticsError,
    this.warmed = false,
    this.warmError,
    this.warmSkippedReason,
  });

  final AqliEdgeNativeModelReadinessContract readiness;
  final AqliEdgeAdapterDiagnostics? diagnostics;
  final String? diagnosticsError;
  final bool warmed;
  final String? warmError;
  final String? warmSkippedReason;

  bool get ready => readiness.ready;

  AqliEdgeModelProbe? get probe => readiness.probe;

  bool get hasDiagnostics => diagnostics != null;

  bool get hasDiagnosticsError =>
      diagnosticsError != null && diagnosticsError!.isNotEmpty;

  bool get hasWarmError => warmError != null && warmError!.isNotEmpty;

  String get nextStep => readiness.nextStep;

  String? get actionableWarmSkippedReason {
    final reason = warmSkippedReason?.trim();
    if (reason == null || reason.isEmpty) {
      return null;
    }
    if (reason == 'model lifecycle unavailable') {
      return nextStep;
    }
    return reason;
  }

  Map<String, Object?> toMap() {
    return {
      'ready': ready,
      'nextStep': nextStep,
      'warmed': warmed,
      'warmSkippedReason': warmSkippedReason,
      'actionableWarmSkippedReason': actionableWarmSkippedReason,
      'warmError': warmError,
      'diagnosticsError': diagnosticsError,
      'readiness': readiness.toMap(),
      if (diagnostics != null) 'diagnostics': diagnostics!.toMap(),
    };
  }
}

class AqliEdgeNativeModelPreparationRequest {
  const AqliEdgeNativeModelPreparationRequest({
    required this.modelPath,
    this.format = AqliEdgeModelFormat.litert,
    this.mode = 'text',
  });

  factory AqliEdgeNativeModelPreparationRequest.fromPath({
    required String modelPath,
    AqliEdgeModelFormat? format,
    String mode = 'text',
  }) {
    return AqliEdgeNativeModelPreparationRequest(
      modelPath: modelPath,
      format:
          format ??
          AqliEdgeModelFormat.fromPath(modelPath) ??
          AqliEdgeModelFormat.litert,
      mode: mode,
    );
  }

  factory AqliEdgeNativeModelPreparationRequest.fromOperationRequest(
    AqliEdgeOperationRequest request,
  ) {
    return AqliEdgeNativeModelPreparationRequest(
      modelPath: request.modelPath,
      format: request.format,
      mode: request.mode,
    );
  }

  factory AqliEdgeNativeModelPreparationRequest.fromTextRequest(
    AqliEdgeTextRequest request,
  ) {
    return AqliEdgeNativeModelPreparationRequest.fromOperationRequest(request);
  }

  final String modelPath;
  final AqliEdgeModelFormat format;
  final String mode;

  AqliEdgeModelProbeRequest toProbeRequest() {
    return AqliEdgeModelProbeRequest(
      modelPath: modelPath,
      format: format,
      mode: mode,
    );
  }

  AqliEdgeOperationRequest toReadinessRequest() {
    return AqliEdgeOperationRequest(
      prompt: 'aqli native model preparation',
      modelPath: modelPath,
      format: format,
      mode: mode,
    );
  }

  Map<String, Object> toMap() {
    return {'modelPath': modelPath, 'format': format.value, 'mode': mode};
  }
}

class AqliEdge {
  Future<String?> getPlatformVersion() {
    return AqliEdgePlatform.instance.getPlatformVersion();
  }

  Future<AqliEdgeCapabilityManifest> getCapabilityManifest() {
    return AqliEdgePlatform.instance.getCapabilityManifest();
  }

  Future<AqliEdgeProfile> getRuntimeProfile() {
    return AqliEdgePlatform.instance.getRuntimeProfile();
  }

  Future<AqliEdgeNativeRuntimeInfo> getNativeRuntimeInfo() {
    return AqliEdgePlatform.instance.getNativeRuntimeInfo();
  }

  Future<AqliEdgeRuntimeExecutionMode> getRuntimeExecutionMode() async {
    final info = await getNativeRuntimeInfo();
    return info.runtimeExecutionMode;
  }

  Future<AqliEdgeNativeRuntimeContract> checkNativeEdgeRuntime() async {
    final info = await getNativeRuntimeInfo();
    return info.nativeEdgeContract;
  }

  Future<AqliEdgeNativeRuntimeInfo> requireNativeEdgeRuntime() async {
    final contract = await checkNativeEdgeRuntime();
    final blockReason = contract.blockReason;
    if (blockReason != null) {
      throw AqliEdgeRuntimeException(blockReason, contract.info);
    }
    return contract.info;
  }

  Future<List<AqliEdgeNativeDelegate>> getNativeDelegates() {
    return AqliEdgePlatform.instance.getNativeDelegates();
  }

  Future<AqliEdgeNativeRuntimeHealth> getNativeRuntimeHealth() async {
    final info = await getNativeRuntimeInfo();
    final delegates = await getNativeDelegates();
    return AqliEdgeNativeRuntimeHealth(info: info, delegates: delegates);
  }

  Future<AqliEdgeNativeSmokeTestResult> smokeNativeEdge({
    AqliEdgeOperationRequest request = const AqliEdgeTextRequest(
      prompt: 'aqli edge smoke',
    ),
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
    bool runWhenReady = true,
  }) async {
    final health = await getNativeRuntimeHealth();
    AqliEdgeNativeModelReadinessContract? readiness;
    AqliEdgeNativeRunResult? run;
    String? error;

    try {
      readiness = await checkNativeModelReadiness(
        request,
        probe: probe,
        inspectModel: inspectModel,
      );
      if (runWhenReady && readiness.ready) {
        run = await runOperationResultWithReadinessOnNativeEdge(
          request,
          readiness: readiness,
          inspectModel: false,
        );
      }
    } catch (caught) {
      error = caught.toString();
    }

    return AqliEdgeNativeSmokeTestResult(
      health: health,
      request: request,
      runRequested: runWhenReady,
      readiness: readiness,
      run: run,
      error: error,
    );
  }

  Future<AqliEdgeNativeFormatContract> checkNativeFormatRuntime(
    AqliEdgeModelFormat format,
  ) async {
    final info = await getNativeRuntimeInfo();
    final delegates = await getNativeDelegates();
    return info.formatContractFor(format, delegates);
  }

  Future<AqliEdgeNativeFormatContract> requireNativeFormatRuntime(
    AqliEdgeModelFormat format,
  ) async {
    final contract = await checkNativeFormatRuntime(format);
    final blockReason = contract.blockReason;
    if (blockReason != null) {
      throw AqliEdgeRuntimeException(blockReason, contract.info);
    }
    return contract;
  }

  Future<AqliEdgeNativeModeContract> checkNativeModeRuntime(
    AqliEdgeModelFormat format,
    Object? mode,
  ) async {
    final formatContract = await checkNativeFormatRuntime(format);
    return formatContract.modeContractFor(mode);
  }

  Future<AqliEdgeNativeModeContract> requireNativeModeRuntime(
    AqliEdgeModelFormat format,
    Object? mode,
  ) async {
    final contract = await checkNativeModeRuntime(format, mode);
    final blockReason = contract.blockReason;
    if (blockReason != null) {
      throw AqliEdgeRuntimeException(blockReason, contract.info);
    }
    return contract;
  }

  Future<AqliEdgeNativeOperationRequestContract>
  checkNativeOperationRequestRuntime(AqliEdgeOperationRequest request) async {
    final modeContract = await checkNativeModeRuntime(
      request.format,
      request.mode,
    );
    return modeContract.operationRequestContractFor(request);
  }

  Future<AqliEdgeNativeOperationRequestContract>
  requireNativeOperationRequestRuntime(AqliEdgeOperationRequest request) async {
    final contract = await checkNativeOperationRequestRuntime(request);
    final blockReason = contract.blockReason;
    if (blockReason != null) {
      throw AqliEdgeRuntimeException(blockReason, contract.info);
    }
    return contract;
  }

  @Deprecated(
    'Use checkNativeOperationRequestRuntime; native requests now cover text, TTS, and STT.',
  )
  Future<AqliEdgeNativeTextRequestContract> checkNativeTextRequestRuntime(
    AqliEdgeOperationRequest request,
  ) async {
    return checkNativeOperationRequestRuntime(request);
  }

  @Deprecated(
    'Use requireNativeOperationRequestRuntime; native requests now cover text, TTS, and STT.',
  )
  Future<AqliEdgeNativeTextRequestContract> requireNativeTextRequestRuntime(
    AqliEdgeOperationRequest request,
  ) async {
    return requireNativeOperationRequestRuntime(request);
  }

  Future<AqliEdgeNativeModelReadinessContract> checkNativeModelReadiness(
    AqliEdgeOperationRequest request, {
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    final contract = await checkNativeOperationRequestRuntime(request);
    if (probe != null ||
        !inspectModel ||
        !contract.requiresModelReadinessCheck ||
        contract.blockReason != null) {
      return contract.readinessWithProbe(probe);
    }

    final checkedProbe = await probeModelOnNativeEdge(
      AqliEdgeModelProbeRequest(
        modelPath: request.modelPath,
        format: request.format,
        mode: request.mode,
      ),
    );
    return contract.readinessWithProbe(checkedProbe);
  }

  Future<AqliEdgeNativeModelReadinessContract> requireNativeModelReadiness(
    AqliEdgeOperationRequest request, {
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    final readiness = await checkNativeModelReadiness(
      request,
      probe: probe,
      inspectModel: inspectModel,
    );
    if (!readiness.ready) {
      throw AqliEdgeRuntimeException(
        readiness.failureMessage ??
            readiness.blockReason ??
            'Native model is not ready',
        readiness.info,
      );
    }
    return readiness;
  }

  Future<AqliEdgeNativeModelPreparation> prepareModelOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
    bool collectDiagnostics = true,
    bool ignoreDiagnosticsErrors = true,
    bool warmWhenReady = true,
    bool ignoreWarmErrors = true,
    bool requireReady = false,
  }) async {
    return prepareModelRequestOnNativeEdge(
      AqliEdgeNativeModelPreparationRequest.fromOperationRequest(request),
      probe: probe,
      inspectModel: inspectModel,
      collectDiagnostics: collectDiagnostics,
      ignoreDiagnosticsErrors: ignoreDiagnosticsErrors,
      warmWhenReady: warmWhenReady,
      ignoreWarmErrors: ignoreWarmErrors,
      requireReady: requireReady,
    );
  }

  Future<AqliEdgeNativeModelPreparation> prepareModelPathOnNativeEdge({
    required String modelPath,
    AqliEdgeModelFormat? format,
    String mode = 'text',
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
    bool collectDiagnostics = true,
    bool ignoreDiagnosticsErrors = true,
    bool warmWhenReady = true,
    bool ignoreWarmErrors = true,
    bool requireReady = false,
  }) async {
    return prepareModelRequestOnNativeEdge(
      AqliEdgeNativeModelPreparationRequest.fromPath(
        modelPath: modelPath,
        format: format,
        mode: mode,
      ),
      probe: probe,
      inspectModel: inspectModel,
      collectDiagnostics: collectDiagnostics,
      ignoreDiagnosticsErrors: ignoreDiagnosticsErrors,
      warmWhenReady: warmWhenReady,
      ignoreWarmErrors: ignoreWarmErrors,
      requireReady: requireReady,
    );
  }

  Future<AqliEdgeNativeModelPreparation> prepareModelRequestOnNativeEdge(
    AqliEdgeNativeModelPreparationRequest request, {
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
    bool collectDiagnostics = true,
    bool ignoreDiagnosticsErrors = true,
    bool warmWhenReady = true,
    bool ignoreWarmErrors = true,
    bool requireReady = false,
  }) async {
    final readinessRequest = request.toReadinessRequest();
    final readiness = requireReady
        ? await requireNativeModelReadiness(
            readinessRequest,
            probe: probe,
            inspectModel: inspectModel,
          )
        : await checkNativeModelReadiness(
            readinessRequest,
            probe: probe,
            inspectModel: inspectModel,
          );

    final probeRequest = request.toProbeRequest();
    final canUseModelLifecycle =
        readiness.requiresModelReadinessCheck &&
        readiness.requestContract.blockReason == null &&
        readiness.info.nativeBridgeBlockReason == null;
    AqliEdgeAdapterDiagnostics? diagnostics;
    String? diagnosticsError;
    if (collectDiagnostics && canUseModelLifecycle) {
      try {
        final checkedProbe = readiness.probe;
        diagnostics = checkedProbe == null
            ? await getAdapterDiagnosticsOnNativeEdge(probeRequest)
            : AqliEdgeAdapterDiagnostics.fromProbe(
                checkedProbe,
                nextStep: checkedProbe.nextStep.trim().isEmpty
                    ? readiness.nextStep
                    : checkedProbe.nextStep,
              );
      } catch (error) {
        if (!ignoreDiagnosticsErrors) {
          rethrow;
        }
        diagnosticsError = error.toString();
      }
    }

    var warmed = false;
    String? warmError;
    String? warmSkippedReason;
    if (!warmWhenReady) {
      warmSkippedReason = 'warming disabled';
    } else if (!canUseModelLifecycle) {
      warmSkippedReason = readiness.isBridgeSmoke
          ? 'memory bridge smoke model does not need warming'
          : readiness.nextStep;
    } else if (!readiness.ready) {
      warmSkippedReason = readiness.failureMessage ?? readiness.nextStep;
    } else {
      try {
        await warmModelOnNativeEdge(probeRequest);
        warmed = true;
      } catch (error) {
        if (!ignoreWarmErrors) {
          rethrow;
        }
        warmError = error.toString();
      }
    }

    return AqliEdgeNativeModelPreparation(
      readiness: readiness,
      diagnostics: diagnostics,
      diagnosticsError: diagnosticsError,
      warmed: warmed,
      warmError: warmError,
      warmSkippedReason: warmSkippedReason,
    );
  }

  Future<bool> supportsFormat(AqliEdgeModelFormat format) async {
    final profile = await getRuntimeProfile();
    return profile.supportsFormat(format);
  }

  Future<bool> supportsFeature(AqliEdgeFeature feature) async {
    final profile = await getRuntimeProfile();
    return profile.supportsFeature(feature);
  }

  Future<AqliEdgeModelProbe> probeModel(AqliEdgeModelProbeRequest request) {
    return AqliEdgePlatform.instance.probeModel(request);
  }

  Future<AqliEdgeModelProbe> probeModelOnNativeEdge(
    AqliEdgeModelProbeRequest request,
  ) async {
    await requireNativeEdgeRuntime();
    return probeModel(request);
  }

  Future<AqliEdgeAdapterDiagnostics> getAdapterDiagnostics(
    AqliEdgeModelProbeRequest request,
  ) {
    return AqliEdgePlatform.instance.getAdapterDiagnostics(request);
  }

  Future<AqliEdgeAdapterDiagnostics> getAdapterDiagnosticsOnNativeEdge(
    AqliEdgeModelProbeRequest request,
  ) async {
    await requireNativeEdgeRuntime();
    return getAdapterDiagnostics(request);
  }

  Future<void> warmModel(AqliEdgeModelProbeRequest request) {
    return AqliEdgePlatform.instance.warmModel(request);
  }

  Future<void> warmModelOnNativeEdge(AqliEdgeModelProbeRequest request) async {
    await requireNativeEdgeRuntime();
    return warmModel(request);
  }

  Future<void> releaseModelCache() {
    return AqliEdgePlatform.instance.releaseModelCache();
  }

  Future<void> releaseModelCacheOnNativeEdge() async {
    await requireNativeEdgeRuntime();
    return releaseModelCache();
  }

  Future<void> _ensureOperationRunnable(AqliEdgeOperationRequest request) async {
    final manifest = await getCapabilityManifest();
    // Preserve older native binaries that do not expose the versioned contract.
    if (manifest.isLegacyFallback) return;
    final mode = request.mode.trim().toLowerCase();
    final operationId = switch (mode) {
      'text' || 'nlp' => 'text-generation',
      'function-calling' || 'function_calling' => 'function-calling',
      'stt' || 'speech-to-text' || 'whisper' => 'speech-to-text',
      'tts' || 'text-to-speech' => 'text-to-speech',
      'streaming-asr' => 'streaming-asr',
      'streaming-tts' => 'streaming-tts',
      'vad' => 'vad',
      'vision' => 'vision',
      'embeddings' || 'embedding' => 'embeddings',
      'image-segmentation' => 'image-segmentation',
      'multimodal' || 'video-segmentation' => 'multimodal',
      _ => mode,
    };
    if (!manifest.canRun(operationId)) {
      final capability = manifest.operation(operationId);
      throw StateError(
        capability?.reason ??
            'Aqli Edge operation "$operationId" is not runnable for this target',
      );
    }
  }

  Future<String> runText(AqliEdgeOperationRequest request) async {
    await _ensureOperationRunnable(request);
    return AqliEdgePlatform.instance.runText(request);
  }

  Future<String> runOperation(AqliEdgeOperationRequest request) async {
    await _ensureOperationRunnable(request);
    return AqliEdgePlatform.instance.runOperation(request);
  }

  Stream<String> streamOperation(AqliEdgeOperationRequest request) async* {
    await _ensureOperationRunnable(request);
    yield* AqliEdgePlatform.instance.runOperationStream(request);
  }

  Stream<String> streamOperationOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async* {
    await _ensureOperationRunnable(request);
    if (readiness != null) {
      final checkedReadiness = AqliEdgeNativeModelReadinessContract(
        requestContract: readiness.requestContract,
        probe: probe ?? readiness.probe,
      );
      if (!checkedReadiness.ready) {
        throw StateError(
          checkedReadiness.failureMessage ??
              'Native model is not ready for ${request.mode}',
        );
      }
    }
    yield* streamOperation(request);
  }

  Future<String> runOperationOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    final run = await runOperationResultWithReadinessOnNativeEdge(
      request,
      readiness: readiness,
      probe: probe,
      inspectModel: inspectModel,
    );
    return run.rawText;
  }

  Future<String> runTextOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    return runOperationOnNativeEdge(
      request,
      readiness: readiness,
      probe: probe,
      inspectModel: inspectModel,
    );
  }

  Future<AqliEdgeTextResult> runTextResult(
    AqliEdgeOperationRequest request,
  ) async {
    final response = await runText(request);
    return AqliEdgeTextResult.parse(response);
  }

  Future<AqliEdgeTextResult> runOperationResult(
    AqliEdgeOperationRequest request,
  ) async {
    final response = await runOperation(request);
    return AqliEdgeTextResult.parse(response);
  }

  Future<AqliEdgeTextResult> runOperationResultOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    final run = await runOperationResultWithReadinessOnNativeEdge(
      request,
      readiness: readiness,
      probe: probe,
      inspectModel: inspectModel,
    );
    return run.result;
  }

  Future<AqliEdgeTextResult> runTextResultOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    return runOperationResultOnNativeEdge(
      request,
      readiness: readiness,
      probe: probe,
      inspectModel: inspectModel,
    );
  }

  Future<AqliEdgeNativeRunResult> runOperationResultWithReadinessOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    final checkedReadiness = await _requireNativeRunReadiness(
      request,
      readiness: readiness,
      probe: probe,
      inspectModel: inspectModel,
    );
    final response = await runOperation(request);
    return AqliEdgeNativeRunResult(
      result: AqliEdgeTextResult.parse(response),
      readiness: checkedReadiness,
    );
  }

  @Deprecated(
    'Use runOperationResultWithReadinessOnNativeEdge; native runs now cover text, TTS, and STT.',
  )
  Future<AqliEdgeNativeTextRunResult> runTextResultWithReadinessOnNativeEdge(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    bool inspectModel = true,
  }) async {
    final run = await runOperationResultWithReadinessOnNativeEdge(
      request,
      readiness: readiness,
      probe: probe,
      inspectModel: inspectModel,
    );
    // ignore: deprecated_member_use_from_same_package
    return AqliEdgeNativeTextRunResult(
      result: run.result,
      readiness: run.readiness,
    );
  }

  Future<AqliEdgeNativeModelReadinessContract> _requireNativeRunReadiness(
    AqliEdgeOperationRequest request, {
    AqliEdgeNativeModelReadinessContract? readiness,
    AqliEdgeModelProbe? probe,
    required bool inspectModel,
  }) async {
    final suppliedReadiness = readiness;
    if (suppliedReadiness != null) {
      await requireNativeOperationRequestRuntime(request);
      _requireMatchingReadiness(request, suppliedReadiness);
      _requireReadyModel(suppliedReadiness);
      return suppliedReadiness;
    }
    return requireNativeModelReadiness(
      request,
      probe: probe,
      inspectModel: inspectModel,
    );
  }

  void _requireMatchingReadiness(
    AqliEdgeOperationRequest request,
    AqliEdgeNativeModelReadinessContract readiness,
  ) {
    final checkedRequest = readiness.requestContract.request;
    final checkedMode = AqliEdgeNativeOperationMode.fromValue(request.mode);
    if (checkedRequest.modelPath == request.modelPath &&
        readiness.format == request.format &&
        readiness.mode == checkedMode) {
      return;
    }
    throw AqliEdgeRuntimeException(
      'Native readiness does not match the requested model',
      readiness.info,
    );
  }

  void _requireReadyModel(AqliEdgeNativeModelReadinessContract readiness) {
    if (readiness.ready) {
      return;
    }
    throw AqliEdgeRuntimeException(
      readiness.failureMessage ??
          readiness.blockReason ??
          'Native model is not ready',
      readiness.info,
    );
  }
}
