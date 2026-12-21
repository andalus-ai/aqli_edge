import 'dart:io';

import 'package:aqli_edge/src/aqli_edge_bundle_audit_cli.dart';

void main(List<String> arguments) {
  final result = runAqliEdgeBundleAuditCli(arguments);
  if (result.stdoutText.isNotEmpty) {
    stdout.writeln(result.stdoutText);
  }
  if (result.stderrText.isNotEmpty) {
    stderr.write(result.stderrText);
  }
  if (result.exitCode != aqliEdgeBundleAuditOkExitCode) {
    exit(result.exitCode);
  }
}
