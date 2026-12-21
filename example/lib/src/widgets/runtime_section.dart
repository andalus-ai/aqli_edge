import 'package:flutter/material.dart';
import 'package:aqli_edge/aqli_edge.dart';

import 'example_section.dart';
import 'runtime_status_panel.dart';

class RuntimeSection extends StatelessWidget {
  const RuntimeSection({
    required this.platformVersion,
    required this.loadingRuntime,
    required this.profile,
    required this.nativeInfo,
    required this.nativeHealth,
    required this.delegates,
    required this.runningNativeSmokeTest,
    required this.onRunNativeSmokeTest,
    required this.onRefreshRuntime,
    required this.onCopyRuntimeDiagnostics,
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
  final VoidCallback? onRunNativeSmokeTest;
  final VoidCallback? onRefreshRuntime;
  final VoidCallback? onCopyRuntimeDiagnostics;

  @override
  Widget build(BuildContext context) {
    return ExampleSection(
      title: 'Runtime',
      actions: [
        IconButton(
          tooltip: loadingRuntime
              ? 'Runtime diagnostics unavailable while loading'
              : 'Copy redacted runtime diagnostics',
          onPressed: onCopyRuntimeDiagnostics,
          icon: const Icon(Icons.assignment_outlined),
        ),
        IconButton(
          tooltip: runningNativeSmokeTest
              ? 'Native smoke test already running'
              : loadingRuntime
              ? 'Wait for runtime load before smoke test'
              : 'Run native smoke test',
          onPressed: onRunNativeSmokeTest,
          icon: const Icon(Icons.health_and_safety_outlined),
        ),
        IconButton(
          tooltip: loadingRuntime
              ? 'Runtime refresh already running'
              : 'Refresh runtime health',
          onPressed: onRefreshRuntime,
          icon: const Icon(Icons.refresh),
        ),
      ],
      children: [
        RuntimeStatusPanel(
          platformVersion: platformVersion,
          loadingRuntime: loadingRuntime,
          profile: profile,
          nativeInfo: nativeInfo,
          nativeHealth: nativeHealth,
          delegates: delegates,
          runningNativeSmokeTest: runningNativeSmokeTest,
          nativeSmokeTest: nativeSmokeTest,
          nativeSmokeError: nativeSmokeError,
        ),
      ],
    );
  }
}
