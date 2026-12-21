import 'dart:convert';

import '../aqli_edge_bundle_audit.dart';

const int aqliEdgeBundleAuditOkExitCode = 0;
const int aqliEdgeBundleAuditBudgetExitCode = 2;
const int aqliEdgeBundleAuditFindingsExitCode = 3;
const int aqliEdgeBundleAuditUsageExitCode = 64;

class AqliEdgeBundleAuditCliResult {
  const AqliEdgeBundleAuditCliResult({
    required this.stdoutText,
    this.stderrText = '',
    this.exitCode = aqliEdgeBundleAuditOkExitCode,
  });

  final String stdoutText;
  final String stderrText;
  final int exitCode;
}

AqliEdgeBundleAuditCliResult runAqliEdgeBundleAuditCli(List<String> arguments) {
  final parsed = _BundleAuditCliArguments.parse(arguments);
  if (parsed.showHelp) {
    return AqliEdgeBundleAuditCliResult(
      stdoutText: _usage,
      stderrText: parsed.error == null ? '' : '${parsed.error}\n',
      exitCode: parsed.error == null
          ? aqliEdgeBundleAuditOkExitCode
          : aqliEdgeBundleAuditUsageExitCode,
    );
  }

  final report = AqliEdgeBundleAuditor(
    options: AqliEdgeBundleAuditOptions(
      pluginRoot: parsed.root,
      includeExampleArtifacts: parsed.includeExampleArtifacts,
      targetPlatform: parsed.targetPlatform,
      nativePayloadBudgetBytes: parsed.nativePayloadBudgetBytes,
      bridgeBudgetBytes: parsed.bridgeBudgetBytes,
      liteRtBudgetBytes: parsed.liteRtBudgetBytes,
      onnxBudgetBytes: parsed.onnxBudgetBytes,
    ),
  ).audit();

  final stdoutText = parsed.json
      ? const JsonEncoder.withIndent('  ').convert(report.toJson())
      : report.toMarkdown();

  return AqliEdgeBundleAuditCliResult(
    stdoutText: stdoutText,
    exitCode: _exitCode(parsed, report),
  );
}

int _exitCode(
  _BundleAuditCliArguments parsed,
  AqliEdgeBundleAuditReport report,
) {
  if (parsed.failOnBudget && report.anyBudgetExceeded) {
    return aqliEdgeBundleAuditBudgetExitCode;
  }
  if (parsed.failOnFindings && report.findings.isNotEmpty) {
    return aqliEdgeBundleAuditFindingsExitCode;
  }
  return aqliEdgeBundleAuditOkExitCode;
}

class _BundleAuditCliArguments {
  const _BundleAuditCliArguments({
    required this.root,
    required this.includeExampleArtifacts,
    required this.targetPlatform,
    required this.nativePayloadBudgetBytes,
    required this.bridgeBudgetBytes,
    required this.liteRtBudgetBytes,
    required this.onnxBudgetBytes,
    required this.json,
    required this.failOnBudget,
    required this.failOnFindings,
    required this.showHelp,
    this.error,
  });

  final String root;
  final bool includeExampleArtifacts;
  final String targetPlatform;
  final int nativePayloadBudgetBytes;
  final int bridgeBudgetBytes;
  final int liteRtBudgetBytes;
  final int onnxBudgetBytes;
  final bool json;
  final bool failOnBudget;
  final bool failOnFindings;
  final bool showHelp;
  final String? error;

  factory _BundleAuditCliArguments.parse(List<String> arguments) {
    var root = '.';
    var includeExampleArtifacts = true;
    var targetPlatform = defaultAqliEdgeBundleAuditPlatform;
    var nativePayloadBudgetBytes = defaultAqliEdgeNativePayloadBudgetBytes;
    var bridgeBudgetBytes = defaultAqliEdgeBridgeBudgetBytes;
    var liteRtBudgetBytes = defaultAqliEdgeLiteRtBudgetBytes;
    var onnxBudgetBytes = defaultAqliEdgeOnnxBudgetBytes;
    var json = false;
    var failOnBudget = false;
    var failOnFindings = false;
    var showHelp = false;
    String? error;

    for (var index = 0; index < arguments.length; index += 1) {
      final argument = arguments[index];
      switch (argument) {
        case '--help':
        case '-h':
          showHelp = true;
        case '--json':
          json = true;
        case '--fail-on-budget':
          failOnBudget = true;
        case '--fail-on-findings':
          failOnFindings = true;
        case '--no-example-artifacts':
          includeExampleArtifacts = false;
        case '--root':
          final value = _readRequiredValue(arguments, index + 1, argument);
          if (value == null) {
            error = 'Missing value for $argument';
            showHelp = true;
          } else {
            index += 1;
            root = value;
          }
        case '--platform':
          final value = _readRequiredValue(arguments, index + 1, argument);
          if (value == null) {
            error = 'Missing value for $argument';
            showHelp = true;
          } else {
            index += 1;
            final parsed = _tryParsePlatform(value);
            if (parsed == null) {
              error = _invalidPlatformMessage(value);
              showHelp = true;
            } else {
              targetPlatform = parsed;
            }
          }
        case '--native-budget':
          final value = _readRequiredValue(arguments, index + 1, argument);
          if (value == null) {
            error = 'Missing value for $argument';
            showHelp = true;
          } else {
            index += 1;
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              nativePayloadBudgetBytes = parsed;
            }
          }
        case '--bridge-budget':
          final value = _readRequiredValue(arguments, index + 1, argument);
          if (value == null) {
            error = 'Missing value for $argument';
            showHelp = true;
          } else {
            index += 1;
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              bridgeBudgetBytes = parsed;
            }
          }
        case '--litert-budget':
          final value = _readRequiredValue(arguments, index + 1, argument);
          if (value == null) {
            error = 'Missing value for $argument';
            showHelp = true;
          } else {
            index += 1;
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              liteRtBudgetBytes = parsed;
            }
          }
        case '--onnx-budget':
          final value = _readRequiredValue(arguments, index + 1, argument);
          if (value == null) {
            error = 'Missing value for $argument';
            showHelp = true;
          } else {
            index += 1;
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              onnxBudgetBytes = parsed;
            }
          }
        default:
          if (argument.startsWith('--root=')) {
            root = argument.substring('--root='.length);
          } else if (argument.startsWith('--platform=')) {
            final value = argument.substring('--platform='.length);
            final parsed = _tryParsePlatform(value);
            if (parsed == null) {
              error = _invalidPlatformMessage(value);
              showHelp = true;
            } else {
              targetPlatform = parsed;
            }
          } else if (argument.startsWith('--native-budget=')) {
            final value = argument.substring('--native-budget='.length);
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              nativePayloadBudgetBytes = parsed;
            }
          } else if (argument.startsWith('--bridge-budget=')) {
            final value = argument.substring('--bridge-budget='.length);
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              bridgeBudgetBytes = parsed;
            }
          } else if (argument.startsWith('--litert-budget=')) {
            final value = argument.substring('--litert-budget='.length);
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              liteRtBudgetBytes = parsed;
            }
          } else if (argument.startsWith('--onnx-budget=')) {
            final value = argument.substring('--onnx-budget='.length);
            final parsed = _tryParseBytes(value);
            if (parsed == null) {
              error = _invalidBytesMessage(value);
              showHelp = true;
            } else {
              onnxBudgetBytes = parsed;
            }
          } else if (!argument.startsWith('-')) {
            root = argument;
          } else {
            error = 'Unknown option: $argument';
            showHelp = true;
          }
      }

      if (error != null) {
        break;
      }
    }

    return _BundleAuditCliArguments(
      root: root,
      includeExampleArtifacts: includeExampleArtifacts,
      targetPlatform: targetPlatform,
      nativePayloadBudgetBytes: nativePayloadBudgetBytes,
      bridgeBudgetBytes: bridgeBudgetBytes,
      liteRtBudgetBytes: liteRtBudgetBytes,
      onnxBudgetBytes: onnxBudgetBytes,
      json: json,
      failOnBudget: failOnBudget,
      failOnFindings: failOnFindings,
      showHelp: showHelp,
      error: error,
    );
  }

  static String? _readRequiredValue(
    List<String> arguments,
    int index,
    String option,
  ) {
    if (index >= arguments.length) {
      return null;
    }
    final value = arguments[index];
    if (value.startsWith('-')) {
      return null;
    }
    return value;
  }

  static int? _tryParseBytes(String value) {
    final normalized = value.trim().toLowerCase();
    final match = RegExp(r'^([0-9]+)([kmgt]?i?b?)?$').firstMatch(normalized);
    if (match == null) {
      return null;
    }
    final amount = int.tryParse(match.group(1)!);
    if (amount == null) {
      return null;
    }
    final unit = match.group(2) ?? '';
    final multiplier = switch (unit) {
      'k' || 'kb' || 'kib' => 1024,
      'm' || 'mb' || 'mib' => 1024 * 1024,
      'g' || 'gb' || 'gib' => 1024 * 1024 * 1024,
      _ => 1,
    };
    return amount * multiplier;
  }

  static String? _tryParsePlatform(String value) {
    final normalized = AqliEdgeBundlePlatforms.normalize(value);
    if (!AqliEdgeBundlePlatforms.isValidTarget(normalized)) {
      return null;
    }
    return normalized;
  }

  static String _invalidBytesMessage(String value) {
    return 'Invalid byte size "$value"; expected bytes, MiB, or GiB';
  }

  static String _invalidPlatformMessage(String value) {
    return 'Invalid platform "$value"; expected all, android, ios, or macos';
  }
}

const _usage = '''
Usage: dart run tool/mobile_bundle_audit.dart [options] [plugin-root]

Options:
  --root <path>              Aqli Edge plugin root. Defaults to current dir.
  --platform <target>        Audit all, android, ios, or macos. Defaults to all.
  --json                     Print machine-readable JSON.
  --native-budget <size>     Native payload budget. Defaults to 64MiB.
  --bridge-budget <size>     Aqli bridge budget. Defaults to 2MiB.
  --litert-budget <size>     LiteRT payload budget. Defaults to 24MiB.
  --onnx-budget <size>       ONNX payload budget. Defaults to 32MiB.
  --no-example-artifacts     Skip APK/app build output size reporting.
  --fail-on-budget           Exit 2 when native payload exceeds the budget.
  --fail-on-findings         Exit 3 when audit findings are present.
  -h, --help                 Show this help.
''';
