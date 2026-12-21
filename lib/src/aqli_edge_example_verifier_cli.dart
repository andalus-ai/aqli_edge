import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../aqli_edge_profile.dart';

const aqliEdgeExampleVerifierOkExitCode = 0;
const aqliEdgeExampleVerifierCapabilityExitCode = 4;
const aqliEdgeExampleVerifierUsageExitCode = 64;
const aqliEdgeDirectoryEnvironmentKey = 'AQLI_EDGE_DIR';
const _edgeModelDirectoryScanMaxDepth = 6;
const _edgeModelDirectoryScanMaxModels = 128;
const _edgeModelDirectoryListedModelLimit = 24;
const Set<String> _edgeModelDirectorySkippedNames = {
  '.dart_tool',
  '.git',
  '.gradle',
  '.idea',
  'Pods',
  'build',
  'node_modules',
};

Future<int> runAqliEdgeExampleVerifierCli(
  List<String> args, {
  Uri? scriptUri,
  Map<String, String>? environment,
  String? dartExecutable,
  StringSink? stdoutSink,
  StringSink? stderrSink,
}) async {
  final stdoutTarget = stdoutSink ?? stdout;
  final stderrTarget = stderrSink ?? stderr;
  final resolvedEnvironment = environment ?? Platform.environment;
  final options = AqliEdgeExampleVerifierOptions.parse(
    args,
    stderrSink: stderrTarget,
  );

  if (options.showHelp || options.usageError) {
    if (options.showHelp) {
      stdoutTarget.writeln(aqliEdgeExampleVerifierHelpText);
    }
    return options.usageError
        ? aqliEdgeExampleVerifierUsageExitCode
        : aqliEdgeExampleVerifierOkExitCode;
  }

  final toolFile = File.fromUri(scriptUri ?? Platform.script);
  final pluginRoot = toolFile.parent.parent;
  final exampleRoot = _childDirectory(pluginRoot, 'example');
  final plan = AqliEdgeExampleVerifierPlan.build(
    pluginRoot: pluginRoot,
    options: options,
    environment: resolvedEnvironment,
    dartExecutable: dartExecutable ?? Platform.resolvedExecutable,
  );
  final capabilities = _readCapabilitySummary(pluginRoot);
  final edgeModelDirectory = _readEdgeModelDirectorySummary(
    options: options,
    environment: resolvedEnvironment,
  );
  final capabilityFindings = _evaluateCapabilityRequirements(
    options,
    capabilities,
    edgeModelDirectory,
  );

  if (plan.steps.isEmpty) {
    stdoutTarget.writeln('No verification steps selected.');
    _printCapabilitySummary(
      options: options,
      findings: capabilityFindings,
      stdoutSink: stdoutTarget,
    );
    final exitCode = capabilityFindings.isEmpty
        ? aqliEdgeExampleVerifierOkExitCode
        : aqliEdgeExampleVerifierCapabilityExitCode;
    if (!_writeSummaryJson(
      options: options,
      pluginRoot: pluginRoot,
      exampleRoot: exampleRoot,
      androidRoot: plan.androidRoot,
      capabilities: capabilities,
      edgeModelDirectory: edgeModelDirectory,
      capabilityFindings: capabilityFindings,
      results: const [],
      exitCode: exitCode,
      stderrSink: stderrTarget,
    )) {
      return 1;
    }
    if (capabilityFindings.isNotEmpty) {
      stderrTarget.writeln('Capability verification failed.');
    }
    return exitCode;
  }

  stdoutTarget.writeln('Aqli Edge example verification');
  stdoutTarget.writeln('Plugin: ${pluginRoot.path}');
  stdoutTarget.writeln('Example: ${exampleRoot.path}');
  if (options.dryRun) {
    stdoutTarget.writeln(
      'Dry run: commands will be printed without execution.',
    );
  }

  final results = <AqliEdgeExampleVerifierStepResult>[];
  for (final step in plan.steps) {
    results.add(
      await step.run(
        dryRun: options.dryRun,
        environment: resolvedEnvironment,
        stdoutSink: stdoutTarget,
        stderrSink: stderrTarget,
      ),
    );
  }

  stdoutTarget.writeln('');
  stdoutTarget.writeln('Verification summary');
  for (final result in results) {
    final status = result.passed ? 'PASS' : 'FAIL';
    stdoutTarget.writeln(
      '[$status] ${result.step.label} '
      '(${_formatDuration(result.duration)}, exit ${result.exitCode})',
    );
  }
  _printCapabilitySummary(
    options: options,
    findings: capabilityFindings,
    stdoutSink: stdoutTarget,
  );

  final failed = results.where((result) => !result.passed).toList();
  final exitStatus = failed.isNotEmpty
      ? (failed.first.exitCode == 0 ? 1 : failed.first.exitCode)
      : capabilityFindings.isNotEmpty
      ? aqliEdgeExampleVerifierCapabilityExitCode
      : aqliEdgeExampleVerifierOkExitCode;
  final wroteSummary = _writeSummaryJson(
    options: options,
    pluginRoot: pluginRoot,
    exampleRoot: exampleRoot,
    androidRoot: plan.androidRoot,
    capabilities: capabilities,
    edgeModelDirectory: edgeModelDirectory,
    capabilityFindings: capabilityFindings,
    results: results,
    exitCode: exitStatus,
    stderrSink: stderrTarget,
  );
  if (!wroteSummary) {
    return 1;
  }

  if (failed.isNotEmpty) {
    stdoutTarget.writeln('');
    stderrTarget.writeln(
      'Verification failed at: ${failed.map((r) => r.step.label).join(', ')}',
    );
    return exitStatus;
  }
  if (capabilityFindings.isNotEmpty) {
    stderrTarget.writeln('Capability verification failed.');
    return exitStatus;
  }

  return exitStatus;
}

class AqliEdgeExampleVerifierPlan {
  const AqliEdgeExampleVerifierPlan({
    required this.pluginRoot,
    required this.exampleRoot,
    required this.androidRoot,
    required this.steps,
  });

  final Directory pluginRoot;
  final Directory exampleRoot;
  final Directory androidRoot;
  final List<AqliEdgeExampleVerifierStep> steps;

  static AqliEdgeExampleVerifierPlan build({
    required Directory pluginRoot,
    required AqliEdgeExampleVerifierOptions options,
    Map<String, String>? environment,
    String? dartExecutable,
  }) {
    final resolvedEnvironment = environment ?? Platform.environment;
    final exampleRoot = _childDirectory(pluginRoot, 'example');
    final androidRoot = _childDirectory(exampleRoot, 'android');
    final steps = <AqliEdgeExampleVerifierStep>[];
    final flutter = _commandFromEnvironment(
      resolvedEnvironment,
      'AQLI_EDGE_FLUTTER_BIN',
      'flutter',
    );

    if (!options.skipAnalyze) {
      steps.add(
        AqliEdgeExampleVerifierStep(
          label: 'Flutter analyzer',
          workingDirectory: pluginRoot,
          executable: flutter,
          arguments: const ['analyze'],
        ),
      );
    }

    if (!options.skipPluginTests) {
      steps.add(
        AqliEdgeExampleVerifierStep(
          label: 'Plugin focused tests',
          workingDirectory: pluginRoot,
          executable: flutter,
          arguments: const [
            'test',
            'test/aqli_edge_bundle_audit_test.dart',
            'test/aqli_edge_bundle_audit_cli_test.dart',
            'test/aqli_edge_example_verifier_cli_test.dart',
            'test/aqli_edge_ffi_test.dart',
            'test/aqli_edge_method_channel_test.dart',
            'test/aqli_edge_test.dart',
          ],
        ),
      );
    }

    if (!options.skipBundleAudit) {
      steps.add(
        AqliEdgeExampleVerifierStep(
          label: 'Mobile bundle audit',
          workingDirectory: pluginRoot,
          executable: dartExecutable ?? Platform.resolvedExecutable,
          arguments:
              _dartToolArguments(pluginRoot, 'tool/mobile_bundle_audit.dart', [
                if (!options.bundleAuditIncludeExampleArtifacts)
                  '--no-example-artifacts',
                if (options.bundleAuditFailOnBudget) '--fail-on-budget',
                if (options.bundleAuditFailOnFindings) '--fail-on-findings',
              ], environment: resolvedEnvironment),
        ),
      );
    }

    if (!options.skipExampleTests) {
      steps.add(
        AqliEdgeExampleVerifierStep(
          label: 'Example tests',
          workingDirectory: exampleRoot,
          executable: flutter,
          arguments: const ['test'],
        ),
      );
    }

    if (!options.skipAndroid) {
      final gradle = _commandFromEnvironment(
        resolvedEnvironment,
        'AQLI_EDGE_GRADLE_BIN',
        Platform.isWindows ? 'gradlew.bat' : './gradlew',
      );
      steps
        ..add(
          AqliEdgeExampleVerifierStep(
            label: 'Android debug APK verification',
            workingDirectory: androidRoot,
            executable: gradle,
            arguments: [
              '--no-daemon',
              'verifyAqliEdgeDebugApk',
              '--console=plain',
              if (options.offlineAndroid) '--offline',
            ],
          ),
        )
        ..add(
          AqliEdgeExampleVerifierStep(
            label: 'Android release APK verification',
            workingDirectory: androidRoot,
            executable: gradle,
            arguments: [
              '--no-daemon',
              'verifyAqliEdgeReleaseApk',
              '--console=plain',
              if (options.offlineAndroid) '--offline',
            ],
          ),
        );
    }

    return AqliEdgeExampleVerifierPlan(
      pluginRoot: pluginRoot,
      exampleRoot: exampleRoot,
      androidRoot: androidRoot,
      steps: steps,
    );
  }
}

class AqliEdgeExampleVerifierOptions {
  const AqliEdgeExampleVerifierOptions({
    required this.dryRun,
    required this.skipAnalyze,
    required this.skipPluginTests,
    required this.skipBundleAudit,
    required this.skipExampleTests,
    required this.skipAndroid,
    required this.offlineAndroid,
    required this.bundleAuditFailOnBudget,
    required this.bundleAuditFailOnFindings,
    required this.bundleAuditIncludeExampleArtifacts,
    required this.requireCapabilityAssets,
    required this.requiredRuntimeTarget,
    required this.requiredFormats,
    required this.requiredFeatures,
    required this.requiredLinkedRuntimes,
    required this.requiredAndroidAbis,
    required this.edgeModelDirectoryPath,
    required this.requireEdgeModelDirectory,
    required this.requiredEdgeModelFormats,
    required this.summaryJsonPath,
    required this.showHelp,
    required this.usageError,
  });

  final bool dryRun;
  final bool skipAnalyze;
  final bool skipPluginTests;
  final bool skipBundleAudit;
  final bool skipExampleTests;
  final bool skipAndroid;
  final bool offlineAndroid;
  final bool bundleAuditFailOnBudget;
  final bool bundleAuditFailOnFindings;
  final bool bundleAuditIncludeExampleArtifacts;
  final bool requireCapabilityAssets;
  final String? requiredRuntimeTarget;
  final List<String> requiredFormats;
  final List<String> requiredFeatures;
  final List<String> requiredLinkedRuntimes;
  final List<String> requiredAndroidAbis;
  final String? edgeModelDirectoryPath;
  final bool requireEdgeModelDirectory;
  final List<String> requiredEdgeModelFormats;
  final String? summaryJsonPath;
  final bool showHelp;
  final bool usageError;

  bool get hasCapabilityRequirements {
    return requireCapabilityAssets ||
        requiredRuntimeTarget != null ||
        requiredFormats.isNotEmpty ||
        requiredFeatures.isNotEmpty ||
        requiredLinkedRuntimes.isNotEmpty ||
        requiredAndroidAbis.isNotEmpty ||
        requireEdgeModelDirectory ||
        requiredEdgeModelFormats.isNotEmpty;
  }

  static AqliEdgeExampleVerifierOptions parse(
    List<String> args, {
    StringSink? stderrSink,
  }) {
    final stderrTarget = stderrSink ?? stderr;
    var dryRun = false;
    var skipAnalyze = false;
    var skipPluginTests = false;
    var skipBundleAudit = false;
    var skipExampleTests = false;
    var skipAndroid = false;
    var offlineAndroid = true;
    var bundleAuditFailOnBudget = false;
    var bundleAuditFailOnFindings = false;
    var bundleAuditIncludeExampleArtifacts = false;
    var requireCapabilityAssets = false;
    String? requiredRuntimeTarget;
    final requiredFormats = <String>[];
    final requiredFeatures = <String>[];
    final requiredLinkedRuntimes = <String>[];
    final requiredAndroidAbis = <String>[];
    String? edgeModelDirectoryPath;
    var requireEdgeModelDirectory = false;
    final requiredEdgeModelFormats = <String>[];
    String? summaryJsonPath;
    var showHelp = false;
    var usageError = false;

    for (var index = 0; index < args.length; index += 1) {
      final arg = args[index];
      if (arg.startsWith('--summary-json=')) {
        summaryJsonPath = arg.substring('--summary-json='.length);
        if (summaryJsonPath.isEmpty) {
          _reportMissingValue(stderrTarget, '--summary-json');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--require-runtime-target=')) {
        requiredRuntimeTarget = arg.substring(
          '--require-runtime-target='.length,
        );
        if (requiredRuntimeTarget.trim().isEmpty) {
          _reportMissingValue(stderrTarget, '--require-runtime-target');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--require-format=')) {
        if (_appendOptionValues(
              requiredFormats,
              arg.substring('--require-format='.length),
            ) ==
            0) {
          _reportMissingValue(stderrTarget, '--require-format');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--require-feature=')) {
        if (_appendOptionValues(
              requiredFeatures,
              arg.substring('--require-feature='.length),
            ) ==
            0) {
          _reportMissingValue(stderrTarget, '--require-feature');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--require-linked-runtime=')) {
        if (_appendOptionValues(
              requiredLinkedRuntimes,
              arg.substring('--require-linked-runtime='.length),
            ) ==
            0) {
          _reportMissingValue(stderrTarget, '--require-linked-runtime');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--require-android-abi=')) {
        if (_appendOptionValues(
              requiredAndroidAbis,
              arg.substring('--require-android-abi='.length),
            ) ==
            0) {
          _reportMissingValue(stderrTarget, '--require-android-abi');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--edge-model-dir=')) {
        edgeModelDirectoryPath = arg.substring('--edge-model-dir='.length);
        if (edgeModelDirectoryPath.trim().isEmpty) {
          _reportMissingValue(stderrTarget, '--edge-model-dir');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--require-edge-model-format=')) {
        if (_appendOptionValues(
              requiredEdgeModelFormats,
              arg.substring('--require-edge-model-format='.length),
            ) ==
            0) {
          _reportMissingValue(stderrTarget, '--require-edge-model-format');
          usageError = true;
        }
        continue;
      }
      if (arg.startsWith('--require-model-format=')) {
        if (_appendOptionValues(
              requiredEdgeModelFormats,
              arg.substring('--require-model-format='.length),
            ) ==
            0) {
          _reportMissingValue(stderrTarget, '--require-model-format');
          usageError = true;
        }
        continue;
      }
      switch (arg) {
        case '--dry-run':
          dryRun = true;
          break;
        case '--skip-analyze':
          skipAnalyze = true;
          break;
        case '--skip-plugin-tests':
          skipPluginTests = true;
          break;
        case '--skip-bundle-audit':
          skipBundleAudit = true;
          break;
        case '--bundle-audit-fail-on-budget':
          bundleAuditFailOnBudget = true;
          break;
        case '--bundle-audit-fail-on-findings':
          bundleAuditFailOnFindings = true;
          break;
        case '--bundle-audit-include-example-artifacts':
          bundleAuditIncludeExampleArtifacts = true;
          break;
        case '--require-capability-assets':
          requireCapabilityAssets = true;
          break;
        case '--require-mobile-runtime':
          requiredRuntimeTarget = 'mobile';
          break;
        case '--require-runtime-target':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--require-runtime-target');
            usageError = true;
          } else {
            index += 1;
            requiredRuntimeTarget = args[index];
          }
          break;
        case '--require-format':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--require-format');
            usageError = true;
          } else {
            index += 1;
            if (_appendOptionValues(requiredFormats, args[index]) == 0) {
              _reportMissingValue(stderrTarget, '--require-format');
              usageError = true;
            }
          }
          break;
        case '--require-feature':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--require-feature');
            usageError = true;
          } else {
            index += 1;
            if (_appendOptionValues(requiredFeatures, args[index]) == 0) {
              _reportMissingValue(stderrTarget, '--require-feature');
              usageError = true;
            }
          }
          break;
        case '--require-linked-runtime':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--require-linked-runtime');
            usageError = true;
          } else {
            index += 1;
            if (_appendOptionValues(requiredLinkedRuntimes, args[index]) == 0) {
              _reportMissingValue(stderrTarget, '--require-linked-runtime');
              usageError = true;
            }
          }
          break;
        case '--require-litert-runtime':
          requiredLinkedRuntimes.add('litert');
          break;
        case '--require-onnx-runtime':
          requiredLinkedRuntimes.add('onnx');
          break;
        case '--require-android-abi':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--require-android-abi');
            usageError = true;
          } else {
            index += 1;
            if (_appendOptionValues(requiredAndroidAbis, args[index]) == 0) {
              _reportMissingValue(stderrTarget, '--require-android-abi');
              usageError = true;
            }
          }
          break;
        case '--edge-model-dir':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--edge-model-dir');
            usageError = true;
          } else {
            index += 1;
            edgeModelDirectoryPath = args[index];
          }
          break;
        case '--require-edge-model-dir':
        case '--require-model-dir':
          requireEdgeModelDirectory = true;
          break;
        case '--require-edge-model-format':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--require-edge-model-format');
            usageError = true;
          } else {
            index += 1;
            if (_appendOptionValues(requiredEdgeModelFormats, args[index]) ==
                0) {
              _reportMissingValue(stderrTarget, '--require-edge-model-format');
              usageError = true;
            }
          }
          break;
        case '--require-model-format':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--require-model-format');
            usageError = true;
          } else {
            index += 1;
            if (_appendOptionValues(requiredEdgeModelFormats, args[index]) ==
                0) {
              _reportMissingValue(stderrTarget, '--require-model-format');
              usageError = true;
            }
          }
          break;
        case '--summary-json':
          if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
            _reportMissingValue(stderrTarget, '--summary-json');
            usageError = true;
          } else {
            index += 1;
            summaryJsonPath = args[index];
          }
          break;
        case '--skip-example-tests':
          skipExampleTests = true;
          break;
        case '--skip-android':
          skipAndroid = true;
          break;
        case '--no-offline-android':
          offlineAndroid = false;
          break;
        case '--help':
        case '-h':
          showHelp = true;
          break;
        default:
          stderrTarget.writeln('Unknown option: $arg');
          stderrTarget.writeln('');
          stderrTarget.writeln(aqliEdgeExampleVerifierHelpText);
          usageError = true;
          break;
      }
    }

    return AqliEdgeExampleVerifierOptions(
      dryRun: dryRun,
      skipAnalyze: skipAnalyze,
      skipPluginTests: skipPluginTests,
      skipBundleAudit: skipBundleAudit,
      skipExampleTests: skipExampleTests,
      skipAndroid: skipAndroid,
      offlineAndroid: offlineAndroid,
      bundleAuditFailOnBudget: bundleAuditFailOnBudget,
      bundleAuditFailOnFindings: bundleAuditFailOnFindings,
      bundleAuditIncludeExampleArtifacts: bundleAuditIncludeExampleArtifacts,
      requireCapabilityAssets: requireCapabilityAssets,
      requiredRuntimeTarget: _normalizeOptionValue(requiredRuntimeTarget),
      requiredFormats: _dedupeOptionValues(requiredFormats),
      requiredFeatures: _dedupeOptionValues(requiredFeatures),
      requiredLinkedRuntimes: _dedupeOptionValues(requiredLinkedRuntimes),
      requiredAndroidAbis: _dedupeOptionValues(requiredAndroidAbis),
      edgeModelDirectoryPath: _normalizePathOptionValue(edgeModelDirectoryPath),
      requireEdgeModelDirectory: requireEdgeModelDirectory,
      requiredEdgeModelFormats: _dedupeOptionValues(requiredEdgeModelFormats),
      summaryJsonPath: summaryJsonPath,
      showHelp: showHelp,
      usageError: usageError,
    );
  }
}

class AqliEdgeExampleVerifierStep {
  const AqliEdgeExampleVerifierStep({
    required this.label,
    required this.workingDirectory,
    required this.executable,
    required this.arguments,
  });

  final String label;
  final Directory workingDirectory;
  final String executable;
  final List<String> arguments;

  String get commandLine {
    return [executable, ...arguments].map(_quoteShellToken).join(' ');
  }

  Future<AqliEdgeExampleVerifierStepResult> run({
    required bool dryRun,
    required Map<String, String> environment,
    required StringSink stdoutSink,
    required StringSink stderrSink,
  }) async {
    final started = DateTime.now();
    stdoutSink.writeln('');
    stdoutSink.writeln('==> $label');
    stdoutSink.writeln('    cwd: ${workingDirectory.path}');
    stdoutSink.writeln('    command: $commandLine');

    if (dryRun) {
      return AqliEdgeExampleVerifierStepResult(
        step: this,
        exitCode: 0,
        duration: DateTime.now().difference(started),
      );
    }

    try {
      final process = await Process.start(
        executable,
        arguments,
        workingDirectory: workingDirectory.path,
        runInShell: Platform.isWindows,
      );
      final stdoutDone = process.stdout
          .transform(utf8.decoder)
          .listen(stdoutSink.write)
          .asFuture<void>();
      final stderrDone = process.stderr
          .transform(utf8.decoder)
          .listen(stderrSink.write)
          .asFuture<void>();
      final stepExitCode = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);

      return AqliEdgeExampleVerifierStepResult(
        step: this,
        exitCode: stepExitCode,
        duration: DateTime.now().difference(started),
      );
    } on Object catch (error, stackTrace) {
      stderrSink.writeln('Failed to run $label: $error');
      if (environment['AQLI_EDGE_VERIFY_STACKS'] == 'true') {
        stderrSink.writeln(stackTrace);
      }
      return AqliEdgeExampleVerifierStepResult(
        step: this,
        exitCode: 1,
        duration: DateTime.now().difference(started),
      );
    }
  }
}

class AqliEdgeExampleVerifierStepResult {
  const AqliEdgeExampleVerifierStepResult({
    required this.step,
    required this.exitCode,
    required this.duration,
  });

  final AqliEdgeExampleVerifierStep step;
  final int exitCode;
  final Duration duration;

  bool get passed => exitCode == 0;
}

class AqliEdgeCapabilityFinding {
  const AqliEdgeCapabilityFinding({
    required this.requirement,
    required this.message,
  });

  final String requirement;
  final String message;

  Map<String, Object?> toJson() {
    return {'requirement': requirement, 'message': message};
  }
}

List<AqliEdgeCapabilityFinding> _evaluateCapabilityRequirements(
  AqliEdgeExampleVerifierOptions options,
  Map<String, Object?> capabilities,
  Map<String, Object?> edgeModelDirectory,
) {
  if (!options.hasCapabilityRequirements) {
    return const [];
  }

  final findings = <AqliEdgeCapabilityFinding>[];
  final source = _mapValue(capabilities['source']);
  if (options.requireCapabilityAssets) {
    _expectTrue(
      findings,
      requirement: 'capability-assets',
      passed: _boolValue(source['profileAvailable']) == true,
      message: _sourceMissingMessage(source, 'profileAsset', 'profileError'),
    );
    _expectTrue(
      findings,
      requirement: 'capability-assets',
      passed: _boolValue(source['buildAvailable']) == true,
      message: _sourceMissingMessage(source, 'buildAsset', 'buildError'),
    );
  }

  final requiredRuntimeTarget = options.requiredRuntimeTarget;
  if (requiredRuntimeTarget != null) {
    final actual = _normalizeOptionValue(capabilities['runtimeTarget']);
    _expectTrue(
      findings,
      requirement: 'runtime-target:$requiredRuntimeTarget',
      passed: actual == requiredRuntimeTarget,
      message:
          'Expected runtime target $requiredRuntimeTarget, found '
          '${actual ?? 'none'}.',
    );
  }

  _expectValuesPresent(
    findings,
    requirementPrefix: 'format',
    expected: options.requiredFormats,
    actual: _stringList(capabilities['modelFormats']),
  );
  _expectValuesPresent(
    findings,
    requirementPrefix: 'feature',
    expected: options.requiredFeatures,
    actual: _stringList(capabilities['mobileFeatures']),
  );
  _expectValuesPresent(
    findings,
    requirementPrefix: 'android-abi',
    expected: options.requiredAndroidAbis,
    actual: _stringList(_mapValue(capabilities['android'])['abis']),
  );
  if (options.requireEdgeModelDirectory) {
    final configured = _boolValue(edgeModelDirectory['configured']) == true;
    final exists = _boolValue(edgeModelDirectory['exists']) == true;
    _expectTrue(
      findings,
      requirement: 'edge-model-dir',
      passed: configured && exists,
      message: configured
          ? 'Expected edge model directory to exist: '
                '${_firstString([edgeModelDirectory['path']]) ?? 'none'}.'
          : 'Expected $aqliEdgeDirectoryEnvironmentKey or '
                '--edge-model-dir to be configured.',
    );
  }
  _expectValuesPresent(
    findings,
    requirementPrefix: 'edge-model-format',
    expected: options.requiredEdgeModelFormats,
    actual: _stringList(edgeModelDirectory['formats']),
  );

  final native = _mapValue(capabilities['native']);
  for (final runtime in options.requiredLinkedRuntimes) {
    switch (runtime) {
      case 'litert':
        _expectTrue(
          findings,
          requirement: 'linked-runtime:litert',
          passed: _boolValue(native['litertRuntimeLinked']) == true,
          message: 'Expected LiteRT runtime to be linked.',
        );
        break;
      case 'onnx':
        _expectTrue(
          findings,
          requirement: 'linked-runtime:onnx',
          passed: _boolValue(native['onnxRuntimeLinked']) == true,
          message: 'Expected ONNX runtime to be linked.',
        );
        break;
      default:
        findings.add(
          AqliEdgeCapabilityFinding(
            requirement: 'linked-runtime:$runtime',
            message:
                'Unsupported linked runtime requirement. '
                'Expected litert or onnx.',
          ),
        );
    }
  }

  return findings;
}

void _printCapabilitySummary({
  required AqliEdgeExampleVerifierOptions options,
  required List<AqliEdgeCapabilityFinding> findings,
  required StringSink stdoutSink,
}) {
  if (!options.hasCapabilityRequirements) {
    return;
  }

  stdoutSink.writeln('');
  stdoutSink.writeln('Capability gates');
  if (findings.isEmpty) {
    stdoutSink.writeln('[PASS] Required mobile capabilities');
    return;
  }
  for (final finding in findings) {
    stdoutSink.writeln('[FAIL] ${finding.requirement}: ${finding.message}');
  }
}

Map<String, Object?> _capabilityRequirementsJson(
  AqliEdgeExampleVerifierOptions options,
) {
  return {
    'requireCapabilityAssets': options.requireCapabilityAssets,
    'runtimeTarget': options.requiredRuntimeTarget,
    'formats': options.requiredFormats,
    'features': options.requiredFeatures,
    'linkedRuntimes': options.requiredLinkedRuntimes,
    'androidAbis': options.requiredAndroidAbis,
    'edgeModelDirectoryRequired': options.requireEdgeModelDirectory,
    'edgeModelFormats': options.requiredEdgeModelFormats,
  };
}

bool _writeSummaryJson({
  required AqliEdgeExampleVerifierOptions options,
  required Directory pluginRoot,
  required Directory exampleRoot,
  required Directory androidRoot,
  required Map<String, Object?> capabilities,
  required Map<String, Object?> edgeModelDirectory,
  required List<AqliEdgeCapabilityFinding> capabilityFindings,
  required List<AqliEdgeExampleVerifierStepResult> results,
  required int exitCode,
  required StringSink stderrSink,
}) {
  final path = options.summaryJsonPath;
  if (path == null) {
    return true;
  }

  final summary = <String, Object?>{
    'pluginRoot': pluginRoot.path,
    'exampleRoot': exampleRoot.path,
    'androidRoot': androidRoot.path,
    'dryRun': options.dryRun,
    'exitCode': exitCode,
    'capabilityRequirements': _capabilityRequirementsJson(options),
    'capabilities': capabilities,
    'edgeModelDirectory': edgeModelDirectory,
    'capabilityFindings': [
      for (final finding in capabilityFindings) finding.toJson(),
    ],
    'steps': [
      for (final result in results)
        {
          'label': result.step.label,
          'workingDirectory': result.step.workingDirectory.path,
          'executable': result.step.executable,
          'arguments': result.step.arguments,
          'commandLine': result.step.commandLine,
          'exitCode': result.exitCode,
          'passed': result.passed,
          'durationMs': result.duration.inMilliseconds,
        },
    ],
  };

  try {
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(summary)}\n',
    );
    return true;
  } on Object catch (error) {
    stderrSink.writeln('Failed to write verifier summary JSON: $error');
    return false;
  }
}

Map<String, Object?> _readCapabilitySummary(Directory pluginRoot) {
  const profileAssetPath = 'assets/aqli_edge_profile.json';
  const buildAssetPath = 'assets/aqli_edge_build.json';
  final profileAsset = _readJsonAsset(pluginRoot, profileAssetPath);
  final buildAsset = _readJsonAsset(pluginRoot, buildAssetPath);
  final profile = profileAsset.contents;
  final build = buildAsset.contents;

  return {
    'source': {
      'profileAsset': profileAssetPath,
      'profileAvailable': profileAsset.available,
      if (profileAsset.error != null) 'profileError': profileAsset.error,
      'buildAsset': buildAssetPath,
      'buildAvailable': buildAsset.available,
      if (buildAsset.error != null) 'buildError': buildAsset.error,
    },
    'runtimeTarget': _firstString([profile?['runtimeTarget']]),
    'runtime': _firstString([build?['runtime'], profile?['runtime']]),
    'version': _firstString([build?['version'], profile?['version']]),
    'buildProfile': _firstString([build?['buildProfile'], profile?['profile']]),
    'compiled': _boolValue(build?['compiled']),
    'runtimeExportsVerified': _boolValue(build?['runtimeExportsVerified']),
    'runtimeExportSymbolCount': _intValue(build?['runtimeExportSymbolCount']),
    'usesAqliCli': _boolValue(build?['usesAqliCli']),
    'usesAqliJvmRuntime': _boolValue(build?['usesAqliJvmRuntime']),
    'modelFormats': _mergedStringList(
      _stringList(build?['modelFormats']),
      _stringList(profile?['modelFormats']),
    ),
    'mobileFeatures': _mergedStringList(
      _stringList(build?['mobileFeatures']),
      _stringList(profile?['mobileFeatures']),
    ),
    'modelSidecarFiles': _mergedStringList(
      _stringList(build?['modelSidecarFiles']),
      _stringList(profile?['modelSidecarFiles']),
    ),
    'native': {
      'litertRuntimeLinked': _boolValue(build?['litertRuntimeLinked']),
      'litertTextGenerationRunnable': _boolValue(
        build?['litertTextGenerationRunnable'],
      ),
      'onnxRuntimeLinked': _boolValue(build?['onnxRuntimeLinked']),
      'onnxTextGenerationRunnable': _boolValue(
        build?['onnxTextGenerationRunnable'],
      ),
    },
    'android': {
      'bridgeRuntimePackaged': _boolValue(
        build?['androidBridgeRuntimePackaged'],
      ),
      'runtimeExportsVerified': _boolValue(
        build?['androidRuntimeExportsVerified'],
      ),
      'runtimeExportLibraryCount': _intValue(
        build?['androidRuntimeExportLibraryCount'],
      ),
      'abis': _stringList(build?['androidAbis']),
      'platform': _firstString([build?['androidPlatform']]),
      'litertRuntimePackaged': _boolValue(
        build?['androidLiteRtRuntimePackaged'],
      ),
      'onnxRuntimePackaged': _boolValue(build?['androidOnnxRuntimePackaged']),
    },
    'invalidNativeLibraryCount': _listLength(build?['invalidNativeLibraries']),
    'optionalInvalidNativeLibraryCount': _listLength(
      build?['optionalInvalidNativeLibraries'],
    ),
  };
}

Map<String, Object?> _readEdgeModelDirectorySummary({
  required AqliEdgeExampleVerifierOptions options,
  required Map<String, String> environment,
}) {
  final optionPath = options.edgeModelDirectoryPath;
  final environmentPath = _normalizePathOptionValue(
    environment[aqliEdgeDirectoryEnvironmentKey],
  );
  final path = optionPath ?? environmentPath;
  final source = optionPath != null
      ? 'option'
      : environmentPath != null
      ? 'environment'
      : null;
  final base = <String, Object?>{
    'environmentKey': aqliEdgeDirectoryEnvironmentKey,
    'configured': path != null,
    'maxDepth': _edgeModelDirectoryScanMaxDepth,
    'maxModels': _edgeModelDirectoryScanMaxModels,
  };
  if (source != null) {
    base['source'] = source;
  }
  if (path != null) {
    base['path'] = path;
  }

  if (path == null) {
    return {
      ...base,
      'exists': false,
      'checkedFiles': 0,
      'skippedDirectories': 0,
      'modelCount': 0,
      'truncated': false,
      'formats': const <String>[],
      'formatCounts': const <String, int>{},
      'models': const <Map<String, Object?>>[],
      'errors': const <String>[],
    };
  }

  final root = Directory(path);
  if (!_safeDirectoryExistsSync(root)) {
    return {
      ...base,
      'exists': false,
      'checkedFiles': 0,
      'skippedDirectories': 0,
      'modelCount': 0,
      'truncated': false,
      'formats': const <String>[],
      'formatCounts': const <String, int>{},
      'models': const <Map<String, Object?>>[],
      'errors': ['Directory does not exist: $path'],
    };
  }

  final errors = <String>[];
  final models = <Map<String, Object?>>[];
  final formatCounts = <String, int>{};
  var checkedFiles = 0;
  var modelCount = 0;
  var skippedDirectories = 0;
  var truncated = false;
  final pending = <({Directory directory, int depth})>[
    (directory: root, depth: 0),
  ];

  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    for (final entity in _safeListDirectorySync(current.directory, errors)) {
      if (entity is Directory) {
        if (current.depth >= _edgeModelDirectoryScanMaxDepth ||
            _edgeModelDirectorySkippedNames.contains(_basename(entity.path))) {
          skippedDirectories += 1;
          continue;
        }
        pending.add((directory: entity, depth: current.depth + 1));
        continue;
      }
      if (entity is! File) {
        continue;
      }

      checkedFiles += 1;
      final format = AqliEdgeModelFormat.fromPath(entity.path);
      if (format == null) {
        continue;
      }
      final formatValue = format.value;
      formatCounts[formatValue] = (formatCounts[formatValue] ?? 0) + 1;
      modelCount += 1;
      if (models.length < _edgeModelDirectoryListedModelLimit) {
        models.add({
          'path': entity.path,
          'relativePath': _relativePath(root, entity),
          'format': formatValue,
          'bytes': _safeFileLengthSync(entity),
        });
      }
      if (modelCount >= _edgeModelDirectoryScanMaxModels) {
        truncated = true;
        break;
      }
    }
    if (truncated) {
      break;
    }
  }

  models.sort((left, right) {
    final leftPath = _firstString([left['relativePath']]) ?? '';
    final rightPath = _firstString([right['relativePath']]) ?? '';
    return leftPath.compareTo(rightPath);
  });
  final formats = [
    for (final format in AqliEdgeModelFormat.values)
      if ((formatCounts[format.value] ?? 0) > 0) format.value,
  ];

  return {
    ...base,
    'exists': true,
    'checkedFiles': checkedFiles,
    'skippedDirectories': skippedDirectories,
    'modelCount': modelCount,
    'truncated': truncated,
    'formats': formats,
    'formatCounts': formatCounts,
    'models': models,
    'errors': errors,
  };
}

class _JsonAsset {
  const _JsonAsset({this.contents, this.error});

  final Map<String, Object?>? contents;
  final String? error;

  bool get available => contents != null;
}

_JsonAsset _readJsonAsset(Directory root, String relativePath) {
  final file = _childFile(root, relativePath.split('/'));
  if (!file.existsSync()) {
    return const _JsonAsset();
  }

  try {
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map) {
      return const _JsonAsset(error: 'Expected a JSON object.');
    }
    return _JsonAsset(
      contents: decoded.map((key, value) => MapEntry('$key', value)),
    );
  } on Object catch (error) {
    return _JsonAsset(error: '$error');
  }
}

String? _firstString(Iterable<Object?> values) {
  for (final value in values) {
    if (value == null) {
      continue;
    }
    final text = '$value'.trim();
    if (text.isNotEmpty) {
      return text;
    }
  }
  return null;
}

List<String> _stringList(Object? value) {
  if (value == null) {
    return const [];
  }
  if (value is String) {
    return [
      for (final item in value.split(','))
        if (item.trim().isNotEmpty) item.trim(),
    ];
  }
  if (value is Iterable) {
    return [
      for (final item in value)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
  return const [];
}

List<String> _mergedStringList(List<String> first, List<String> second) {
  final seen = <String>{};
  final merged = <String>[];
  for (final value in [...first, ...second]) {
    if (seen.add(value)) {
      merged.add(value);
    }
  }
  return merged;
}

void _expectTrue(
  List<AqliEdgeCapabilityFinding> findings, {
  required String requirement,
  required bool passed,
  required String message,
}) {
  if (!passed) {
    findings.add(
      AqliEdgeCapabilityFinding(requirement: requirement, message: message),
    );
  }
}

void _expectValuesPresent(
  List<AqliEdgeCapabilityFinding> findings, {
  required String requirementPrefix,
  required List<String> expected,
  required List<String> actual,
}) {
  if (expected.isEmpty) {
    return;
  }

  final actualSet = <String>{};
  for (final value in actual) {
    final normalized = _normalizeOptionValue(value);
    if (normalized != null) {
      actualSet.add(normalized);
    }
  }
  for (final value in expected) {
    if (!actualSet.contains(value)) {
      findings.add(
        AqliEdgeCapabilityFinding(
          requirement: '$requirementPrefix:$value',
          message:
              'Expected $requirementPrefix $value, found '
              '${actualSet.isEmpty ? 'none' : actualSet.join(', ')}.',
        ),
      );
    }
  }
}

Map<String, Object?> _mapValue(Object? value) {
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, mapValue) => MapEntry('$key', mapValue));
  }
  return const {};
}

String _sourceMissingMessage(
  Map<String, Object?> source,
  String assetKey,
  String errorKey,
) {
  final asset = _firstString([source[assetKey]]) ?? 'unknown asset';
  final error = _firstString([source[errorKey]]);
  if (error == null) {
    return 'Expected $asset to exist and contain a JSON object.';
  }
  return 'Expected $asset to contain a JSON object: $error';
}

void _reportMissingValue(StringSink stderrSink, String option) {
  stderrSink.writeln('Missing value for $option');
  stderrSink.writeln('');
  stderrSink.writeln(aqliEdgeExampleVerifierHelpText);
}

int _appendOptionValues(List<String> target, String value) {
  final before = target.length;
  for (final item in value.split(',')) {
    final normalized = _normalizeOptionValue(item);
    if (normalized != null) {
      target.add(normalized);
    }
  }
  return target.length - before;
}

List<String> _dedupeOptionValues(List<String> values) {
  final seen = <String>{};
  final result = <String>[];
  for (final value in values) {
    final normalized = _normalizeOptionValue(value);
    if (normalized != null && seen.add(normalized)) {
      result.add(normalized);
    }
  }
  return result;
}

String? _normalizeOptionValue(Object? value) {
  if (value == null) {
    return null;
  }
  final normalized = '$value'.trim().toLowerCase();
  if (normalized.isEmpty) {
    return null;
  }
  return normalized;
}

String? _normalizePathOptionValue(Object? value) {
  if (value == null) {
    return null;
  }
  final normalized = '$value'.trim();
  if (normalized.isEmpty) {
    return null;
  }
  return normalized;
}

bool? _boolValue(Object? value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    switch (value.trim().toLowerCase()) {
      case '1':
      case 'true':
      case 'yes':
      case 'on':
        return true;
      case '0':
      case 'false':
      case 'no':
      case 'off':
        return false;
    }
  }
  return null;
}

int? _intValue(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

int _listLength(Object? value) {
  if (value is Iterable) {
    return value.length;
  }
  return _stringList(value).length;
}

bool _safeDirectoryExistsSync(Directory directory) {
  try {
    return directory.existsSync();
  } on FileSystemException {
    return false;
  }
}

List<FileSystemEntity> _safeListDirectorySync(
  Directory directory,
  List<String> errors,
) {
  try {
    return directory.listSync(followLinks: false);
  } on FileSystemException catch (error) {
    errors.add('${directory.path}: ${error.message}');
    return const [];
  }
}

int _safeFileLengthSync(File file) {
  try {
    return file.lengthSync();
  } on FileSystemException {
    return 0;
  }
}

String _relativePath(Directory root, FileSystemEntity entity) {
  final rootPath = _withTrailingSeparator(root.path);
  final entityPath = entity.path;
  if (entityPath.startsWith(rootPath)) {
    return entityPath.substring(rootPath.length);
  }
  return entityPath;
}

String _withTrailingSeparator(String path) {
  if (path.endsWith(Platform.pathSeparator)) {
    return path;
  }
  return '$path${Platform.pathSeparator}';
}

String _basename(String path) {
  final normalized = path.endsWith(Platform.pathSeparator)
      ? path.substring(0, path.length - Platform.pathSeparator.length)
      : path;
  final index = normalized.lastIndexOf(Platform.pathSeparator);
  if (index < 0) {
    return normalized;
  }
  return normalized.substring(index + Platform.pathSeparator.length);
}

Directory _childDirectory(Directory parent, String name) {
  return Directory('${parent.path}${Platform.pathSeparator}$name');
}

File _childFile(Directory parent, Iterable<String> names) {
  return File([parent.path, ...names].join(Platform.pathSeparator));
}

List<String> _dartToolArguments(
  Directory pluginRoot,
  String toolPath,
  List<String> toolArguments, {
  required Map<String, String> environment,
}) {
  final packageConfig = _childFile(pluginRoot, [
    '.dart_tool',
    'package_config.json',
  ]);
  if (packageConfig.existsSync() &&
      environment['AQLI_EDGE_VERIFY_DIRECT_DART'] != 'false') {
    return [
      '--packages=${packageConfig.path}',
      _childFile(pluginRoot, toolPath.split('/')).path,
      ...toolArguments,
    ];
  }
  return ['run', toolPath, ...toolArguments];
}

String _commandFromEnvironment(
  Map<String, String> environment,
  String name,
  String fallback,
) {
  final value = environment[name]?.trim();
  if (value == null || value.isEmpty) {
    return fallback;
  }
  return value;
}

String _quoteShellToken(String token) {
  if (token.isEmpty) {
    return "''";
  }
  if (!RegExp(r'''[\s'"\\$`]''').hasMatch(token)) {
    return token;
  }
  return "'${token.replaceAll("'", r"'\''")}'";
}

String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  final millis = duration.inMilliseconds
      .remainder(1000)
      .toString()
      .padLeft(3, '0');
  if (minutes > 0) {
    return '${minutes}m ${seconds}s';
  }
  return '${duration.inSeconds}.$millis s';
}

const aqliEdgeExampleVerifierHelpText = '''
Verify the Aqli Edge plugin and example app.

Usage:
  dart run tool/verify_example.dart [options]

Options:
  --dry-run              Print commands without running them.
  --skip-analyze         Skip flutter analyze in the plugin package.
  --skip-plugin-tests    Skip focused plugin tests.
  --skip-bundle-audit    Skip the mobile native payload audit.
  --bundle-audit-fail-on-budget
                         Fail when native payload budgets are crossed.
  --bundle-audit-fail-on-findings
                         Fail when the bundle audit reports findings.
  --bundle-audit-include-example-artifacts
                         Include generated example app artifacts in the audit.
  --require-capability-assets
                         Fail unless profile/build capability assets are valid.
  --require-mobile-runtime
                         Require the generated profile runtime target to be mobile.
  --require-runtime-target <target>
                         Require a specific generated runtime target.
  --require-format <name>
                         Require a model format; accepts comma-separated values.
  --require-feature <name>
                         Require a mobile feature; accepts comma-separated values.
  --require-linked-runtime <name>
                         Require a linked native runtime: litert or onnx.
  --require-litert-runtime
                         Require the LiteRT native runtime to be linked.
  --require-onnx-runtime
                         Require the ONNX native runtime to be linked.
  --require-android-abi <abi>
                         Require an Android ABI in the build metadata.
  --edge-model-dir <path>
                         Scan a model directory instead of AQLI_EDGE_DIR.
  --require-edge-model-dir
                         Require a configured edge model directory to exist.
  --require-edge-model-format <name>
                         Require a scanned edge model format: litert or onnx.
  --summary-json <path>  Write a machine-readable verification summary.
  --skip-example-tests   Skip the example app test suite.
  --skip-android         Skip Android debug/release APK verifiers.
  --no-offline-android   Run Android Gradle verifiers without --offline.
  -h, --help             Show this help.
''';
