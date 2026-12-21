import 'package:aqli_edge/aqli_edge.dart';

import 'native_capability_matrix.dart';
import 'runtime_labels.dart';

const String runtimeDiagnosticsCopiedMessage =
    'Redacted runtime diagnostics copied';
const String runtimeDiagnosticsCopyFailedMessage =
    'Could not copy runtime diagnostics';

String exportRuntimeDiagnostics({
  required String platformVersion,
  required AqliEdgeProfile profile,
  required AqliEdgeNativeRuntimeInfo? nativeInfo,
  required AqliEdgeNativeRuntimeHealth? nativeHealth,
  required Iterable<AqliEdgeNativeDelegate> delegates,
  String nativeSmokeDiagnostics = '',
  DateTime? generatedAt,
}) {
  final info = nativeInfo ?? nativeHealth?.info;
  final delegateList = delegates.isNotEmpty
      ? delegates.toList(growable: false)
      : nativeHealth?.delegates.toList(growable: false) ?? const [];
  final lines = <String>[
    'Aqli Edge runtime diagnostics',
    'generatedAt: ${(generatedAt ?? DateTime.now()).toIso8601String()}',
    'platform: ${_valueOrUnavailable(platformVersion)}',
    'runtimeTarget: ${_valueOrUnavailable(profile.runtimeTarget)}',
    'pluginPath: ${_valueOrUnavailable(profile.pluginPath)}',
    'profileFormats: ${_joined(profile.formats.map((format) => format.value))}',
    'profileFeatures: ${_joined(profile.features.map((feature) => feature.value))}',
  ];

  if (info == null) {
    lines.add('native: unavailable');
  } else {
    lines.addAll([
      'nativeRuntime: ${info.runtime} ${info.version}',
      'host: ${_valueOrUnavailable(info.host)}',
      'buildProfile: ${_valueOrUnavailable(info.buildProfile)}',
      'runtimeOrigin: ${_valueOrUnavailable(info.runtimeOrigin)}',
      'runtimeIntegration: ${_valueOrUnavailable(info.runtimeIntegration)}',
      'aqliRelationship: ${_valueOrUnavailable(info.aqliRelationship)}',
      'executionMode: ${info.runtimeExecutionMode.value}',
      'usesAqliCli: ${info.usesAqliCli}',
      'usesAqliJvmRuntime: ${info.usesAqliJvmRuntime}',
      'compiled: ${info.compiled}',
      'nativeLibraryName: ${_valueOrUnavailable(info.nativeLibraryName)}',
      'libraryPath: ${_valueOrUnavailable(info.libraryPath)}',
      'headerPath: ${_valueOrUnavailable(info.headerPath)}',
      'contract: ${runtimeContractLabel(info)}',
      'exports: ${runtimeExportVerificationLabel(info)}',
      if (info.macosDeploymentTarget.isNotEmpty)
        'macosDeploymentTarget: ${info.macosDeploymentTarget}',
      if (info.hasRuntimeLoadError)
        'runtimeLoadError: ${info.runtimeLoadError}',
      'runtimeLinks: ${_runtimeLinkSummary(info)}',
      'androidPackaging: ${_androidPackagingSummary(info)}',
      'operationFeatures: ${nativeOperationFeatureSupportLabel(info)}',
      'directFfiCache: ${directFfiModelCacheLabel(info)}',
      if (info.modelSidecarFiles.isNotEmpty)
        'modelSidecars: ${info.modelSidecarFiles.join(', ')}',
      if (info.hasInvalidNativeLibraries)
        'invalidNativeLibraries: ${info.invalidNativeLibraries.map(invalidNativeLibraryLog).join('; ')}',
      if (info.hasOptionalInvalidNativeLibraries)
        'optionalInvalidNativeLibraries: ${info.optionalInvalidNativeLibraries.map(invalidNativeLibraryLog).join('; ')}',
    ]);
  }

  if (nativeHealth == null) {
    lines.add('health: unavailable');
  } else {
    final checkedInfo = nativeHealth.info;
    lines.addAll([
      'health: ${nativeHealth.summary}',
      'healthNext: ${nativeHealth.nextStep}',
      'readiness: bridge ${readyLabel(nativeHealth.nativeBridgeReady)}, '
          'lifecycle ${readyLabel(nativeHealth.modelLifecycleReady)}, '
          'text ${readyLabel(nativeHealth.nativeTextReady)}, '
          'smoke ${readyLabel(nativeHealth.hasBridgeSmokeDelegate)}',
    ]);
    for (final contract in nativeHealth.formatContracts) {
      lines.add(
        'format.${contract.format.value}: ${contract.summary}; '
        'next=${contract.nextStep}; '
        'profile=${readyLabel(contract.profileSupportsFormat)}, '
        'runtime=${linkedLabel(contract.runtimeLinked)}, '
        'delegate=${contract.delegateReported ? delegateStateLabel(contract.delegateLinked, contract.delegateRunnable) : 'not reported'}, '
        'text=${runnableLabel(contract.textGenerationRunnable)}, '
        'android=${packagedLabel(contract.androidRuntimePackaged)}',
      );
    }
    lines.addAll(
      nativeCapabilityMatrixDiagnosticLines(checkedInfo, delegateList),
    );
  }

  lines.addAll(_diagnosticBlockLines('nativeSmoke', nativeSmokeDiagnostics));

  if (delegateList.isEmpty) {
    lines.add('delegates: none reported');
  } else {
    for (final delegate in delegateList) {
      lines.add(
        'delegate.${delegate.kind}: ${delegate.name}; '
        'format=${_valueOrUnavailable(delegate.format)}, '
        'state=${delegateState(delegate)}, '
        'message=${_valueOrUnavailable(delegate.message)}',
      );
    }
  }

  return lines.join('\n');
}

List<String> _diagnosticBlockLines(String label, String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return ['$label: none'];
  }
  return ['$label:', ...trimmed.split('\n').map((line) => '  $line')];
}

String delegateStateLabel(bool linked, bool runnable) {
  if (runnable) {
    return 'runnable';
  }
  if (linked) {
    return 'linked/not runnable';
  }
  return 'missing';
}

String _runtimeLinkSummary(AqliEdgeNativeRuntimeInfo info) {
  return 'LiteRT ${linkedLabel(info.runtimeLinkedForFormat(AqliEdgeModelFormat.litert))}, '
      'text ${runnableLabel(info.textGenerationRunnableForFormat(AqliEdgeModelFormat.litert))}; '
      'ONNX ${linkedLabel(info.runtimeLinkedForFormat(AqliEdgeModelFormat.onnx))}, '
      'text ${runnableLabel(info.textGenerationRunnableForFormat(AqliEdgeModelFormat.onnx))}';
}

String _androidPackagingSummary(AqliEdgeNativeRuntimeInfo info) {
  final abiSummary = info.androidAbis.isEmpty
      ? 'ABIs unavailable'
      : 'ABIs ${info.androidAbis.join(', ')}';
  final platform = info.androidPlatform.isEmpty
      ? 'platform unavailable'
      : info.androidPlatform;
  final error = info.androidBridgeRuntimeError.trim();
  return 'bridge ${packagedLabel(info.androidBridgeRuntimePackaged)}, '
      'exports ${readyLabel(info.androidRuntimeExportsVerified)} '
      '(${info.androidRuntimeExportLibraryCount}), '
      'LiteRT ${packagedLabel(info.androidRuntimePackagedForFormat(AqliEdgeModelFormat.litert))}, '
      'ONNX ${packagedLabel(info.androidRuntimePackagedForFormat(AqliEdgeModelFormat.onnx))}; '
      '$platform; $abiSummary'
      '${error.isEmpty ? '' : '; error=$error'}';
}

String _joined(Iterable<String> values) {
  final normalized = values
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .join(', ');
  return normalized.isEmpty ? 'none' : normalized;
}

String _valueOrUnavailable(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? 'unavailable' : trimmed;
}
