import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import 'native_capability_matrix.dart';

String delegateState(AqliEdgeNativeDelegate delegate) {
  if (delegate.runnable) {
    return 'runnable';
  }
  if (delegate.linked) {
    return 'linked/not runnable';
  }
  return 'missing';
}

String linkedLabel(bool linked) => linked ? 'linked' : 'missing';

String runnableLabel(bool runnable) => runnable ? 'runnable' : 'not runnable';

String packagedLabel(bool packaged) => packaged ? 'packaged' : 'missing';

String readyLabel(bool ready) => ready ? 'ready' : 'blocked';

String runtimeExportVerificationLabel(AqliEdgeNativeRuntimeInfo info) {
  if (!info.runtimeExportsVerified) {
    return 'not verified';
  }
  return '${info.runtimeExportSymbolCount} symbols verified';
}

String runtimeRelationshipLabel(AqliEdgeNativeRuntimeInfo info) {
  return '${info.aqliRelationship}, ${info.runtimeExecutionMode.value}';
}

String runtimeContractLabel(AqliEdgeNativeRuntimeInfo info) {
  return info.nativeEdgeContract.summary;
}

String nativeOperationFeatureSupportLabel(AqliEdgeNativeRuntimeInfo info) {
  return AqliEdgeNativeOperationMode.values
      .map((mode) => '${mode.label} ${_operationFeatureState(info, mode)}')
      .join(', ');
}

String directFfiModelCacheLabel(AqliEdgeNativeRuntimeInfo info) {
  final cache = info.ffiModelCache;
  final counters =
      'opens ${cache.openCount}, hits ${cache.cacheHitCount}, '
      'releases ${cache.releaseCount}';
  if (!cache.hasActivity) {
    return 'idle ($counters)';
  }
  if (!cache.hasOpenModel) {
    return 'closed ($counters)';
  }
  final format = cache.format ?? 'unknown';
  final model = cache.modelPath == null
      ? 'unknown model'
      : p.basename(cache.modelPath!);
  return 'open $format $model ($counters)';
}

List<String> runtimeStartupLogLines(
  AqliEdgeNativeRuntimeInfo info,
  Iterable<AqliEdgeNativeDelegate> delegates,
) {
  final delegateList = delegates.toList(growable: false);
  return [
    'Runtime loaded: ${info.runtime} ${info.version}',
    if (info.hasRuntimeLoadError)
      'Runtime load error: ${info.runtimeLoadError}',
    'Runtime origin: ${info.runtimeOrigin}; '
        'relationship=${info.aqliRelationship}; '
        'usesCli=${info.usesAqliCli}',
    'Runtime exports: ${runtimeExportVerificationLabel(info)}',
    if (info.macosDeploymentTarget.isNotEmpty)
      'macOS native deployment target: ${info.macosDeploymentTarget}',
    'Native runtime links: '
        'LiteRT ${linkedLabel(info.runtimeLinkedForFormat(AqliEdgeModelFormat.litert))}, '
        'ONNX ${linkedLabel(info.runtimeLinkedForFormat(AqliEdgeModelFormat.onnx))}',
    'Native operation features: ${nativeOperationFeatureSupportLabel(info)}',
    if (info.hasInvalidNativeLibraries)
      'Invalid native libraries ignored: '
          '${info.invalidNativeLibraries.map(invalidNativeLibraryLog).join('; ')}',
    if (info.hasOptionalInvalidNativeLibraries)
      'Optional invalid native libraries ignored: '
          '${info.optionalInvalidNativeLibraries.map(invalidNativeLibraryLog).join('; ')}',
    if (info.modelSidecarFiles.isNotEmpty)
      'Model sidecars: ${info.modelSidecarFiles.join(', ')}',
    'Direct FFI cache: ${directFfiModelCacheLabel(info)}',
    'Native delegates: ${_delegateSummary(delegateList)}',
    ...nativeCapabilityMatrixLogLines(info, delegateList),
  ];
}

String invalidNativeLibraryLog(AqliEdgeInvalidNativeLibrary library) {
  final fileName = library.path.isEmpty ? 'unknown' : p.basename(library.path);
  return '${library.label} $fileName (${library.kind})';
}

String _delegateSummary(List<AqliEdgeNativeDelegate> delegates) {
  if (delegates.isEmpty) {
    return 'none reported';
  }
  return delegates
      .map((delegate) => '${delegate.kind}:${delegateState(delegate)}')
      .join(', ');
}

String _operationFeatureState(
  AqliEdgeNativeRuntimeInfo info,
  AqliEdgeNativeOperationMode mode,
) {
  final feature = AqliEdgeFeature.fromValue(mode.requiredFeature);
  if (feature == null) {
    return 'unknown';
  }
  return info.supportsFeature(feature) ? 'enabled' : 'missing';
}
