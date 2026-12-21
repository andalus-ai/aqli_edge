import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/src/aqli_edge_example_verifier_cli.dart';

void main() {
  group('AqliEdgeExampleVerifierPlan', () {
    late Directory pluginRoot;

    setUp(() {
      pluginRoot = Directory.systemTemp.createTempSync(
        'aqli_edge_verify_plan_',
      );
      Directory(
        _path(pluginRoot, 'example/android'),
      ).createSync(recursive: true);
    });

    tearDown(() {
      pluginRoot.deleteSync(recursive: true);
    });

    test('builds the default non-Android verification plan', () {
      _writePackageConfig(pluginRoot);
      final options = AqliEdgeExampleVerifierOptions.parse(['--skip-android']);

      final plan = AqliEdgeExampleVerifierPlan.build(
        pluginRoot: pluginRoot,
        options: options,
        environment: const {'AQLI_EDGE_FLUTTER_BIN': '/toolchains/flutter'},
        dartExecutable: '/toolchains/dart',
      );

      expect(plan.steps.map((step) => step.label), const [
        'Flutter analyzer',
        'Plugin focused tests',
        'Mobile bundle audit',
        'Example tests',
      ]);
      expect(plan.steps[0].executable, '/toolchains/flutter');
      expect(plan.steps[1].arguments, contains('test/aqli_edge_ffi_test.dart'));
      expect(
        plan.steps[1].arguments,
        contains('test/aqli_edge_example_verifier_cli_test.dart'),
      );

      final audit = plan.steps[2];
      expect(audit.executable, '/toolchains/dart');
      expect(
        audit.arguments,
        contains(
          '--packages=${_path(pluginRoot, '.dart_tool/package_config.json')}',
        ),
      );
      expect(
        audit.arguments,
        contains(_path(pluginRoot, 'tool/mobile_bundle_audit.dart')),
      );
      expect(audit.arguments, contains('--no-example-artifacts'));
    });

    test('forwards bundle audit gates and example artifact selection', () {
      _writePackageConfig(pluginRoot);
      final options = AqliEdgeExampleVerifierOptions.parse([
        '--skip-analyze',
        '--skip-plugin-tests',
        '--skip-example-tests',
        '--skip-android',
        '--bundle-audit-fail-on-budget',
        '--bundle-audit-fail-on-findings',
        '--bundle-audit-include-example-artifacts',
      ]);

      final plan = AqliEdgeExampleVerifierPlan.build(
        pluginRoot: pluginRoot,
        options: options,
        environment: const {},
        dartExecutable: '/toolchains/dart',
      );

      expect(plan.steps.map((step) => step.label), const [
        'Mobile bundle audit',
      ]);
      final auditArguments = plan.steps.single.arguments;
      expect(auditArguments, contains('--fail-on-budget'));
      expect(auditArguments, contains('--fail-on-findings'));
      expect(auditArguments, isNot(contains('--no-example-artifacts')));
    });

    test(
      'falls back to dart run when direct Dart verification is disabled',
      () {
        _writePackageConfig(pluginRoot);
        final options = AqliEdgeExampleVerifierOptions.parse([
          '--skip-analyze',
          '--skip-plugin-tests',
          '--skip-example-tests',
          '--skip-android',
        ]);

        final plan = AqliEdgeExampleVerifierPlan.build(
          pluginRoot: pluginRoot,
          options: options,
          environment: const {'AQLI_EDGE_VERIFY_DIRECT_DART': 'false'},
          dartExecutable: '/toolchains/dart',
        );

        expect(plan.steps.single.arguments, const [
          'run',
          'tool/mobile_bundle_audit.dart',
          '--no-example-artifacts',
        ]);
      },
    );
  });

  group('AqliEdgeExampleVerifierOptions', () {
    test('reports usage errors without throwing', () {
      final stderr = StringBuffer();
      final options = AqliEdgeExampleVerifierOptions.parse([
        '--unknown',
      ], stderrSink: stderr);

      expect(options.usageError, isTrue);
      expect(stderr.toString(), contains('Unknown option: --unknown'));
      expect(stderr.toString(), contains('--skip-bundle-audit'));
    });

    test('requires a summary JSON path value', () {
      final stderr = StringBuffer();
      final options = AqliEdgeExampleVerifierOptions.parse([
        '--summary-json',
      ], stderrSink: stderr);

      expect(options.usageError, isTrue);
      expect(stderr.toString(), contains('Missing value for --summary-json'));
    });

    test('parses capability gates with comma-separated values', () {
      final options = AqliEdgeExampleVerifierOptions.parse([
        '--require-capability-assets',
        '--require-mobile-runtime',
        '--require-format=litert,onnx',
        '--require-format',
        'safetensor',
        '--require-feature=text,vision',
        '--require-linked-runtime',
        'litert,onnx',
        '--require-android-abi=arm64-v8a',
        '--edge-model-dir',
        '/tmp/aqli-edge-models',
        '--require-edge-model-dir',
        '--require-edge-model-format=litert,onnx',
      ]);

      expect(options.usageError, isFalse);
      expect(options.hasCapabilityRequirements, isTrue);
      expect(options.requireCapabilityAssets, isTrue);
      expect(options.requiredRuntimeTarget, 'mobile');
      expect(options.requiredFormats, ['litert', 'onnx', 'safetensor']);
      expect(options.requiredFeatures, ['text', 'vision']);
      expect(options.requiredLinkedRuntimes, ['litert', 'onnx']);
      expect(options.requiredAndroidAbis, ['arm64-v8a']);
      expect(options.edgeModelDirectoryPath, '/tmp/aqli-edge-models');
      expect(options.requireEdgeModelDirectory, isTrue);
      expect(options.requiredEdgeModelFormats, ['litert', 'onnx']);
    });

    test('requires values for capability gates', () {
      final stderr = StringBuffer();
      final options = AqliEdgeExampleVerifierOptions.parse([
        '--require-format=',
      ], stderrSink: stderr);

      expect(options.usageError, isTrue);
      expect(stderr.toString(), contains('Missing value for --require-format'));
    });
  });

  group('runAqliEdgeExampleVerifierCli', () {
    late Directory pluginRoot;

    setUp(() {
      pluginRoot = Directory.systemTemp.createTempSync('aqli_edge_verify_cli_');
      Directory(_path(pluginRoot, 'tool')).createSync(recursive: true);
      Directory(
        _path(pluginRoot, 'example/android'),
      ).createSync(recursive: true);
      File(
        _path(pluginRoot, 'tool/verify_example.dart'),
      ).writeAsStringSync('void main() {}\n');
      _writePackageConfig(pluginRoot);
    });

    tearDown(() {
      pluginRoot.deleteSync(recursive: true);
    });

    test('writes a dry-run summary JSON artifact', () async {
      final summaryFile = File(_path(pluginRoot, 'build/verify-summary.json'));
      final edgeModelDirectory = Directory(_path(pluginRoot, 'edge-models'));
      final stdout = StringBuffer();
      final stderr = StringBuffer();
      Directory(
        _path(pluginRoot, 'edge-models/nested'),
      ).createSync(recursive: true);
      File(
        _path(pluginRoot, 'edge-models/nested/mobile.litertlm'),
      ).writeAsStringSync('litert');
      File(
        _path(pluginRoot, 'edge-models/voice.onnx'),
      ).writeAsStringSync('onnx');
      Directory(_path(pluginRoot, 'edge-models/build')).createSync();
      File(
        _path(pluginRoot, 'edge-models/build/ignored.onnx'),
      ).writeAsStringSync('ignored');
      _writeJson(pluginRoot, 'assets/aqli_edge_profile.json', {
        'runtimeTarget': 'mobile',
        'profile': 'snapshot',
        'modelFormats': ['litert', 'onnx'],
        'mobileFeatures': ['text', 'speech-to-text'],
        'modelSidecarFiles': ['tokenizer.model'],
      });
      _writeJson(pluginRoot, 'assets/aqli_edge_build.json', {
        'runtime': 'aqli_edge_native',
        'version': '0.1.0',
        'buildProfile': 'release',
        'compiled': true,
        'runtimeExportsVerified': true,
        'runtimeExportSymbolCount': 18,
        'usesAqliCli': false,
        'usesAqliJvmRuntime': false,
        'modelFormats': ['litert', 'onnx', 'safetensor'],
        'mobileFeatures': ['text', 'vision'],
        'modelSidecarFiles': ['tokenizer.json'],
        'litertRuntimeLinked': true,
        'litertTextGenerationRunnable': false,
        'onnxRuntimeLinked': true,
        'onnxTextGenerationRunnable': true,
        'androidBridgeRuntimePackaged': true,
        'androidRuntimeExportsVerified': true,
        'androidRuntimeExportLibraryCount': 1,
        'androidAbis': ['arm64-v8a'],
        'androidPlatform': 'android',
        'androidLiteRtRuntimePackaged': false,
        'androidOnnxRuntimePackaged': true,
        'invalidNativeLibraries': [],
        'optionalInvalidNativeLibraries': [
          {'path': '/tmp/libtensorflowlite_c.dylib'},
        ],
      });

      final exitCode = await runAqliEdgeExampleVerifierCli(
        [
          '--dry-run',
          '--skip-android',
          '--require-capability-assets',
          '--require-mobile-runtime',
          '--require-format',
          'litert,onnx',
          '--require-format=safetensor',
          '--require-feature=text,vision',
          '--require-linked-runtime',
          'litert,onnx',
          '--require-android-abi',
          'arm64-v8a',
          '--edge-model-dir',
          edgeModelDirectory.path,
          '--require-edge-model-dir',
          '--require-edge-model-format',
          'litert,onnx',
          '--summary-json',
          summaryFile.path,
        ],
        scriptUri: Uri.file(_path(pluginRoot, 'tool/verify_example.dart')),
        environment: const {'AQLI_EDGE_FLUTTER_BIN': '/toolchains/flutter'},
        dartExecutable: '/toolchains/dart',
        stdoutSink: stdout,
        stderrSink: stderr,
      );

      expect(exitCode, aqliEdgeExampleVerifierOkExitCode);
      expect(stderr.toString(), isEmpty);
      expect(stdout.toString(), contains('Verification summary'));

      final decoded =
          jsonDecode(summaryFile.readAsStringSync()) as Map<String, Object?>;
      final requirements =
          decoded['capabilityRequirements'] as Map<String, Object?>;
      final capabilities = decoded['capabilities'] as Map<String, Object?>;
      final edgeDirectory =
          decoded['edgeModelDirectory'] as Map<String, Object?>;
      final findings = decoded['capabilityFindings'] as List<Object?>;
      final source = capabilities['source'] as Map<String, Object?>;
      final native = capabilities['native'] as Map<String, Object?>;
      final android = capabilities['android'] as Map<String, Object?>;
      final steps = decoded['steps'] as List<Object?>;
      final stepLabels = [
        for (final step in steps)
          (step as Map<String, Object?>)['label'] as String,
      ];

      expect(decoded['dryRun'], isTrue);
      expect(decoded['exitCode'], aqliEdgeExampleVerifierOkExitCode);
      expect(requirements['requireCapabilityAssets'], isTrue);
      expect(requirements['runtimeTarget'], 'mobile');
      expect(requirements['formats'], ['litert', 'onnx', 'safetensor']);
      expect(requirements['features'], ['text', 'vision']);
      expect(requirements['linkedRuntimes'], ['litert', 'onnx']);
      expect(requirements['androidAbis'], ['arm64-v8a']);
      expect(requirements['edgeModelDirectoryRequired'], isTrue);
      expect(requirements['edgeModelFormats'], ['litert', 'onnx']);
      expect(findings, isEmpty);
      expect(edgeDirectory['configured'], isTrue);
      expect(edgeDirectory['source'], 'option');
      expect(edgeDirectory['exists'], isTrue);
      expect(edgeDirectory['modelCount'], 2);
      expect(edgeDirectory['checkedFiles'], 2);
      expect(edgeDirectory['skippedDirectories'], 1);
      expect(edgeDirectory['formats'], ['litert', 'onnx']);
      expect(edgeDirectory['formatCounts'], {'litert': 1, 'onnx': 1});
      expect(jsonEncode(edgeDirectory['models']), contains('mobile.litertlm'));
      expect(jsonEncode(edgeDirectory['models']), contains('voice.onnx'));
      expect(source['profileAvailable'], isTrue);
      expect(source['buildAvailable'], isTrue);
      expect(capabilities['runtimeTarget'], 'mobile');
      expect(capabilities['runtime'], 'aqli_edge_native');
      expect(capabilities['version'], '0.1.0');
      expect(capabilities['buildProfile'], 'release');
      expect(capabilities['compiled'], isTrue);
      expect(capabilities['runtimeExportsVerified'], isTrue);
      expect(capabilities['runtimeExportSymbolCount'], 18);
      expect(capabilities['usesAqliCli'], isFalse);
      expect(capabilities['usesAqliJvmRuntime'], isFalse);
      expect(capabilities['modelFormats'], ['litert', 'onnx', 'safetensor']);
      expect(capabilities['mobileFeatures'], [
        'text',
        'vision',
        'speech-to-text',
      ]);
      expect(capabilities['modelSidecarFiles'], [
        'tokenizer.json',
        'tokenizer.model',
      ]);
      expect(native['litertRuntimeLinked'], isTrue);
      expect(native['litertTextGenerationRunnable'], isFalse);
      expect(native['onnxRuntimeLinked'], isTrue);
      expect(native['onnxTextGenerationRunnable'], isTrue);
      expect(android['bridgeRuntimePackaged'], isTrue);
      expect(android['runtimeExportsVerified'], isTrue);
      expect(android['runtimeExportLibraryCount'], 1);
      expect(android['abis'], ['arm64-v8a']);
      expect(android['platform'], 'android');
      expect(android['litertRuntimePackaged'], isFalse);
      expect(android['onnxRuntimePackaged'], isTrue);
      expect(capabilities['invalidNativeLibraryCount'], 0);
      expect(capabilities['optionalInvalidNativeLibraryCount'], 1);
      expect(stepLabels, const [
        'Flutter analyzer',
        'Plugin focused tests',
        'Mobile bundle audit',
        'Example tests',
      ]);
      expect(jsonEncode(steps), contains('/toolchains/flutter analyze'));
      expect(jsonEncode(steps), contains('/toolchains/dart'));
    });

    test('fails fast when capability gates are not met', () async {
      final summaryFile = File(_path(pluginRoot, 'build/gated-summary.json'));
      final stdout = StringBuffer();
      final stderr = StringBuffer();
      _writeJson(pluginRoot, 'assets/aqli_edge_profile.json', {
        'runtimeTarget': 'backend',
        'modelFormats': ['litert'],
        'mobileFeatures': ['text'],
      });
      _writeJson(pluginRoot, 'assets/aqli_edge_build.json', {
        'modelFormats': ['litert'],
        'mobileFeatures': ['text'],
        'litertRuntimeLinked': false,
        'onnxRuntimeLinked': false,
        'androidAbis': ['x86_64'],
      });

      final exitCode = await runAqliEdgeExampleVerifierCli(
        [
          '--skip-analyze',
          '--skip-plugin-tests',
          '--skip-bundle-audit',
          '--skip-example-tests',
          '--skip-android',
          '--require-capability-assets',
          '--require-mobile-runtime',
          '--require-format',
          'litert,onnx',
          '--require-feature',
          'vision',
          '--require-litert-runtime',
          '--require-onnx-runtime',
          '--require-android-abi',
          'arm64-v8a',
          '--require-edge-model-dir',
          '--require-edge-model-format',
          'onnx',
          '--summary-json',
          summaryFile.path,
        ],
        scriptUri: Uri.file(_path(pluginRoot, 'tool/verify_example.dart')),
        stdoutSink: stdout,
        stderrSink: stderr,
      );

      expect(exitCode, aqliEdgeExampleVerifierCapabilityExitCode);
      expect(stdout.toString(), contains('No verification steps selected.'));
      expect(stdout.toString(), contains('Capability gates'));
      expect(stdout.toString(), contains('[FAIL] runtime-target:mobile'));
      expect(stderr.toString(), contains('Capability verification failed.'));

      final decoded =
          jsonDecode(summaryFile.readAsStringSync()) as Map<String, Object?>;
      final findings = decoded['capabilityFindings'] as List<Object?>;
      final findingText = jsonEncode(findings);

      expect(decoded['exitCode'], aqliEdgeExampleVerifierCapabilityExitCode);
      expect(findingText, contains('runtime-target:mobile'));
      expect(findingText, contains('format:onnx'));
      expect(findingText, contains('feature:vision'));
      expect(findingText, contains('linked-runtime:litert'));
      expect(findingText, contains('linked-runtime:onnx'));
      expect(findingText, contains('android-abi:arm64-v8a'));
      expect(findingText, contains('edge-model-dir'));
      expect(findingText, contains('edge-model-format:onnx'));
    });

    test(
      'writes a failure summary JSON artifact',
      () async {
        final fakeFlutter = File(_path(pluginRoot, 'bin/fake-flutter'));
        final summaryFile = File(
          _path(pluginRoot, 'build/failure-summary.json'),
        );
        _writeExecutable(fakeFlutter, '''
#!/usr/bin/env bash
printf 'fake analyzer failed\\n' >&2
exit 7
''');
        final stdout = StringBuffer();
        final stderr = StringBuffer();

        final exitCode = await runAqliEdgeExampleVerifierCli(
          [
            '--skip-plugin-tests',
            '--skip-bundle-audit',
            '--skip-example-tests',
            '--skip-android',
            '--summary-json',
            summaryFile.path,
          ],
          scriptUri: Uri.file(_path(pluginRoot, 'tool/verify_example.dart')),
          environment: {'AQLI_EDGE_FLUTTER_BIN': fakeFlutter.path},
          stdoutSink: stdout,
          stderrSink: stderr,
        );

        expect(exitCode, 7);
        expect(stdout.toString(), contains('[FAIL] Flutter analyzer'));
        expect(stderr.toString(), contains('fake analyzer failed'));
        expect(
          stderr.toString(),
          contains('Verification failed at: Flutter analyzer'),
        );

        final decoded =
            jsonDecode(summaryFile.readAsStringSync()) as Map<String, Object?>;
        final steps = decoded['steps'] as List<Object?>;
        final firstStep = steps.single as Map<String, Object?>;

        expect(decoded['exitCode'], 7);
        expect(firstStep['label'], 'Flutter analyzer');
        expect(firstStep['exitCode'], 7);
        expect(firstStep['passed'], isFalse);
        expect(firstStep['commandLine'], contains(fakeFlutter.path));
      },
      skip: Platform.isWindows
          ? 'Fake shell executable uses a POSIX shebang for this verifier test.'
          : false,
    );
  });
}

void _writePackageConfig(Directory root) {
  final dartTool = Directory(_path(root, '.dart_tool'));
  dartTool.createSync(recursive: true);
  File(
    _path(root, '.dart_tool/package_config.json'),
  ).writeAsStringSync('{"configVersion":2,"packages":[]}\n');
}

void _writeJson(
  Directory root,
  String relativePath,
  Map<String, Object?> contents,
) {
  final file = File(_path(root, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync('${jsonEncode(contents)}\n');
}

String _path(Directory root, String relativePath) {
  return [root.path, ...relativePath.split('/')].join(Platform.pathSeparator);
}

void _writeExecutable(File file, String contents) {
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(contents);
  final chmod = Process.runSync('chmod', ['+x', file.path]);
  if (chmod.exitCode != 0) {
    throw StateError('Failed to chmod ${file.path}: ${chmod.stderr}');
  }
}
