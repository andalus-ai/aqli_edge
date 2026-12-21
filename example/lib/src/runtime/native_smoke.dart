import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/model_uri.dart';

const String nativeSmokePassedMessage = 'Native smoke test passed';
const String nativeSmokeNeedsAttentionMessage =
    'Native smoke test needs attention';

String nativeSmokeStatus({
  required bool running,
  required AqliEdgeNativeSmokeTestResult? smoke,
  String? error,
}) {
  if (running) {
    return 'running';
  }
  final normalizedError = error?.trim();
  if (normalizedError != null && normalizedError.isNotEmpty) {
    return 'blocked';
  }
  if (smoke == null) {
    return 'not-run';
  }
  return smoke.passed ? 'passed' : 'needs-attention';
}

String nativeSmokeStatusLabel({
  required bool running,
  required AqliEdgeNativeSmokeTestResult? smoke,
  String? error,
}) {
  return nativeSmokeStatus(
    running: running,
    smoke: smoke,
    error: error,
  ).replaceAll('-', ' ');
}

String nativeSmokeStatusMessage(AqliEdgeNativeSmokeTestResult smoke) {
  return smoke.passed
      ? nativeSmokePassedMessage
      : nativeSmokeNeedsAttentionMessage;
}

String nativeSmokePanelSummary({
  required bool running,
  required AqliEdgeNativeSmokeTestResult? smoke,
  String? error,
}) {
  if (running) {
    return 'Running native smoke test';
  }
  final normalizedError = error?.trim();
  if (normalizedError != null && normalizedError.isNotEmpty) {
    return 'Blocked: $normalizedError';
  }
  if (smoke == null) {
    return 'Not run yet';
  }
  return smoke.summary;
}

String? nativeSmokePanelTarget(AqliEdgeNativeSmokeTestResult? smoke) {
  if (smoke == null) {
    return null;
  }
  return nativeSmokeTargetLabel(smoke.request);
}

String? nativeSmokePanelNextStep({
  required AqliEdgeNativeSmokeTestResult? smoke,
  String? error,
}) {
  final normalizedError = error?.trim();
  if (normalizedError != null && normalizedError.isNotEmpty) {
    return 'Resolve the blocked action, then rerun native smoke test';
  }
  return smoke?.nextStep;
}

String nativeSmokeDiagnosticsExportText({
  required bool running,
  required AqliEdgeNativeSmokeTestResult? smoke,
  String? error,
}) {
  final lines = <String>[
    'summary: ${nativeSmokePanelSummary(running: running, smoke: smoke, error: error)}',
    'status: ${nativeSmokeStatus(running: running, smoke: smoke, error: error)}',
  ];

  if (running) {
    return lines.join('\n');
  }

  final normalizedError = error?.trim();
  if (normalizedError != null && normalizedError.isNotEmpty) {
    lines.add('next: Resolve the blocked action, then rerun native smoke test');
    return lines.join('\n');
  }

  final checkedSmoke = smoke;
  if (checkedSmoke == null) {
    lines.add('next: Run native smoke test');
    return lines.join('\n');
  }

  final request = checkedSmoke.request;
  final readiness = checkedSmoke.readiness;
  final run = checkedSmoke.run;
  lines.addAll([
    'target: ${nativeSmokeTargetLabel(request)}',
    'modelPath: ${request.modelPath}',
    'format: ${request.format.value}',
    'mode: ${request.mode}',
    'passed: ${checkedSmoke.passed}',
    'runtimeReady: ${checkedSmoke.runtimeReady}',
    'modelReady: ${checkedSmoke.modelReady}',
    'runRequested: ${checkedSmoke.runRequested}',
    'runReady: ${checkedSmoke.runReady}',
    'next: ${checkedSmoke.nextStep}',
    'runtime: ${checkedSmoke.health.summary}',
    'runtimeNext: ${checkedSmoke.health.nextStep}',
  ]);

  if (readiness != null) {
    lines.addAll([
      'readiness: ${readiness.summary}',
      'readinessNext: ${readiness.nextStep}',
    ]);
  }

  if (run != null) {
    final text = run.displayText.trim();
    lines.add(
      text.isEmpty ? 'run: completed without display text' : 'run: $text',
    );
    if (run.requestedGeneratedTokens > 0 || run.generatedTokenCount > 0) {
      lines.add(
        'tokens: ${run.generatedTokenCount}/${run.requestedGeneratedTokens}',
      );
    }
  }

  final smokeError = checkedSmoke.error?.trim();
  if (smokeError != null && smokeError.isNotEmpty) {
    lines.add('error: $smokeError');
  }

  return lines.join('\n');
}

List<String> nativeSmokeLogLines(AqliEdgeNativeSmokeTestResult smoke) {
  final request = smoke.request;
  final readiness = smoke.readiness;
  final run = smoke.run;
  final lines = <String>[
    'Native smoke test: ${smoke.summary}',
    'Native smoke target: ${nativeSmokeTargetLabel(request)}',
    'Native smoke runtime: ${smoke.health.summary}',
    'Native smoke next step: ${smoke.nextStep}',
  ];

  if (readiness != null) {
    lines.add('Native smoke readiness: ${readiness.summary}');
    if (!readiness.ready) {
      lines.add('Native smoke readiness next: ${readiness.nextStep}');
    }
  }

  if (run != null) {
    final text = run.displayText.trim();
    lines.add(
      text.isEmpty
          ? 'Native smoke run: completed without display text'
          : 'Native smoke run: $text',
    );
    if (run.requestedGeneratedTokens > 0 || run.generatedTokenCount > 0) {
      lines.add(
        'Native smoke tokens: ${run.generatedTokenCount}/'
        '${run.requestedGeneratedTokens}',
      );
    }
  } else if (smoke.runRequested) {
    lines.add('Native smoke run: skipped');
  }

  final error = smoke.error?.trim();
  if (error != null && error.isNotEmpty) {
    lines.add('Native smoke error: $error');
  }

  return lines;
}

String nativeSmokeTargetLabel(AqliEdgeOperationRequest request) {
  final model = request.modelPath.trim();
  final modelLabel = isMemoryModelPath(model)
      ? 'memory bridge'
      : p.basename(model);
  return '${request.format.value}/${request.mode} $modelLabel';
}
