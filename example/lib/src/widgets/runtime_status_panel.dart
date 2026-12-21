import 'package:flutter/material.dart';
import 'package:aqli_edge/aqli_edge.dart';

import '../runtime/native_capability_matrix.dart';
import '../runtime/native_smoke.dart';
import '../runtime/runtime_labels.dart';
import 'info_row.dart';
import 'stacked_controls.dart';

/// Shows native runtime readiness, delegate state, and model lifecycle diagnostics.
class RuntimeStatusPanel extends StatelessWidget {
  const RuntimeStatusPanel({
    required this.platformVersion,
    required this.loadingRuntime,
    required this.profile,
    required this.nativeInfo,
    required this.nativeHealth,
    required this.delegates,
    this.runningNativeSmokeTest = false,
    this.nativeSmokeTest,
    this.nativeSmokeError,
    super.key,
  });

  final String platformVersion;
  final bool loadingRuntime;
  final AqliEdgeProfile profile;
  final AqliEdgeNativeRuntimeInfo? nativeInfo;
  final AqliEdgeNativeRuntimeHealth? nativeHealth;
  final List<AqliEdgeNativeDelegate> delegates;
  final bool runningNativeSmokeTest;
  final AqliEdgeNativeSmokeTestResult? nativeSmokeTest;
  final String? nativeSmokeError;

  @override
  Widget build(BuildContext context) {
    final info = nativeInfo;
    final health = nativeHealth;
    final capabilityDelegates = health?.delegates ?? delegates;
    final capabilityEntries = info == null
        ? const <NativeCapabilityMatrixEntry>[]
        : nativeCapabilityMatrixEntries(info, capabilityDelegates);
    final capabilitySummary = nativeCapabilityMatrixSummary(capabilityEntries);
    final smokeTarget = runningNativeSmokeTest
        ? null
        : nativeSmokePanelTarget(nativeSmokeTest);
    final smokeNextStep = runningNativeSmokeTest
        ? null
        : nativeSmokePanelNextStep(
            smoke: nativeSmokeTest,
            error: nativeSmokeError,
          );
    return StackedControls(
      children: [
        InfoRow(label: 'Platform', value: platformVersion),
        InfoRow(
          label: 'Native',
          value: loadingRuntime
              ? 'Loading'
              : info == null
              ? 'Unavailable'
              : '${info.runtime} ${info.version}',
        ),
        InfoRow(
          label: 'Build',
          value: info == null
              ? 'Loading'
              : '${info.buildProfile} on ${info.host}',
        ),
        if (info != null)
          InfoRow(label: 'Aqli link', value: runtimeRelationshipLabel(info)),
        if (info != null)
          InfoRow(label: 'Contract', value: runtimeContractLabel(info)),
        if (info != null)
          InfoRow(
            label: 'Direct FFI cache',
            value: directFfiModelCacheLabel(info),
          ),
        if (health != null) InfoRow(label: 'Health', value: health.summary),
        if (health != null)
          InfoRow(label: 'Health next', value: health.nextStep),
        if (health != null)
          InfoRow(
            label: 'Readiness',
            value:
                'bridge ${readyLabel(health.nativeBridgeReady)}, '
                'lifecycle ${readyLabel(health.modelLifecycleReady)}, '
                'text ${readyLabel(health.nativeTextReady)}, '
                'smoke ${readyLabel(health.hasBridgeSmokeDelegate)}',
          ),
        if (info != null)
          InfoRow(label: 'Capabilities', value: capabilitySummary.label),
        if (info != null)
          InfoRow(
            label: 'Capability next',
            value: capabilitySummary.nextStepLabel,
          ),
        if (info != null)
          ...capabilityEntries.map(
            (entry) =>
                InfoRow(label: entry.panelLabel, value: entry.panelValue),
          ),
        InfoRow(
          label: 'Smoke',
          value: nativeSmokePanelSummary(
            running: runningNativeSmokeTest,
            smoke: nativeSmokeTest,
            error: nativeSmokeError,
          ),
        ),
        InfoRow(
          label: 'Smoke status',
          value: nativeSmokeStatusLabel(
            running: runningNativeSmokeTest,
            smoke: nativeSmokeTest,
            error: nativeSmokeError,
          ),
        ),
        if (smokeTarget != null)
          InfoRow(label: 'Smoke target', value: smokeTarget),
        if (smokeNextStep != null)
          InfoRow(label: 'Smoke next', value: smokeNextStep),
        if (info != null && info.hasRuntimeLoadError)
          InfoRow(label: 'Load error', value: info.runtimeLoadError),
        if (info != null)
          InfoRow(label: 'Integration', value: info.runtimeIntegration),
        if (info != null)
          InfoRow(
            label: 'Exports',
            value: runtimeExportVerificationLabel(info),
          ),
        if (info != null && info.macosDeploymentTarget.isNotEmpty)
          InfoRow(label: 'macOS target', value: info.macosDeploymentTarget),
        if (info != null)
          InfoRow(
            label: 'Runtime links',
            value:
                'LiteRT ${linkedLabel(info.runtimeLinkedForFormat(AqliEdgeModelFormat.litert))}, '
                'text ${runnableLabel(info.textGenerationRunnableForFormat(AqliEdgeModelFormat.litert))}; '
                'ONNX ${linkedLabel(info.runtimeLinkedForFormat(AqliEdgeModelFormat.onnx))}, '
                'text ${runnableLabel(info.textGenerationRunnableForFormat(AqliEdgeModelFormat.onnx))}',
          ),
        if (info != null)
          InfoRow(
            label: 'Android libs',
            value:
                'bridge ${packagedLabel(info.androidBridgeRuntimePackaged)}, '
                'LiteRT ${packagedLabel(info.androidRuntimePackagedForFormat(AqliEdgeModelFormat.litert))}, '
                'ONNX ${packagedLabel(info.androidRuntimePackagedForFormat(AqliEdgeModelFormat.onnx))}',
          ),
        if (info != null && info.androidAbis.isNotEmpty)
          InfoRow(
            label: 'Android target',
            value:
                '${info.androidPlatform.isEmpty ? 'default' : info.androidPlatform}, '
                '${info.androidAbis.join(', ')}, '
                'exports ${readyLabel(info.androidRuntimeExportsVerified)}',
          ),
        if (info != null && info.androidBridgeRuntimeError.isNotEmpty)
          InfoRow(
            label: 'Android bridge',
            value: info.androidBridgeRuntimeError,
          ),
        if (info != null && info.hasInvalidNativeLibraries)
          ...info.invalidNativeLibraries.map(
            (library) => InfoRow(
              label: 'Invalid lib',
              value: invalidNativeLibraryLog(library),
            ),
          ),
        if (info != null && info.hasOptionalInvalidNativeLibraries)
          ...info.optionalInvalidNativeLibraries.map(
            (library) => InfoRow(
              label: 'Optional invalid lib',
              value: invalidNativeLibraryLog(library),
            ),
          ),
        InfoRow(
          label: 'Formats',
          value: profile.formats.map((format) => format.value).join(', '),
        ),
        InfoRow(
          label: 'Features',
          value: profile.features.map((feature) => feature.value).join(', '),
        ),
        if (info != null)
          InfoRow(
            label: 'Operation features',
            value: nativeOperationFeatureSupportLabel(info),
          ),
        if (info != null && info.modelSidecarFiles.isNotEmpty)
          InfoRow(
            label: 'Model sidecars',
            value: info.modelSidecarFiles.join(', '),
          ),
        if (delegates.isEmpty)
          const InfoRow(label: 'Delegates', value: 'None reported')
        else
          ...delegates.map(
            (delegate) => InfoRow(
              label: 'Delegate ${delegate.kind}',
              value:
                  '${delegate.name}: ${delegateState(delegate)} '
                  '(${delegate.message})',
            ),
          ),
      ],
    );
  }
}
