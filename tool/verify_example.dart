import 'dart:io';

import 'package:aqli_edge/src/aqli_edge_example_verifier_cli.dart';

Future<void> main(List<String> arguments) async {
  final exitStatus = await runAqliEdgeExampleVerifierCli(arguments);
  if (exitStatus != aqliEdgeExampleVerifierOkExitCode) {
    exit(exitStatus);
  }
}
