import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/src/aqli_edge_bundle_audit_cli.dart';

void main() {
  group('runAqliEdgeBundleAuditCli', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('aqli_edge_audit_cli_');
      _writeText(root, 'pubspec.yaml', 'name: aqli_edge\n');
      Directory(_path(root, 'macos')).createSync(recursive: true);
    });

    tearDown(() {
      root.deleteSync(recursive: true);
    });

    test('prints help without running an audit', () {
      final result = runAqliEdgeBundleAuditCli(['--help']);

      expect(result.exitCode, aqliEdgeBundleAuditOkExitCode);
      expect(result.stdoutText, contains('--fail-on-findings'));
      expect(result.stdoutText, contains('--platform'));
      expect(result.stdoutText, contains('--litert-budget'));
      expect(result.stdoutText, contains('--onnx-budget'));
      expect(result.stderrText, isEmpty);
    });

    test('keeps optional ignored source notes non-blocking', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true, optionalInvalid: true);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);

      final result = runAqliEdgeBundleAuditCli([
        '--root',
        root.path,
        '--no-example-artifacts',
        '--fail-on-findings',
      ]);

      expect(result.exitCode, aqliEdgeBundleAuditOkExitCode);
      expect(result.stdoutText, contains('Findings: none'));
      expect(result.stdoutText, contains('Notes:'));
      expect(
        result.stdoutText,
        contains('Optional native library was ignored'),
      );
      expect(result.stderrText, isEmpty);
    });

    test('fails with budget exit code for budget gates', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);

      final result = runAqliEdgeBundleAuditCli([
        '--root=${root.path}',
        '--no-example-artifacts',
        '--native-budget',
        '1',
        '--fail-on-budget',
      ]);

      expect(result.exitCode, aqliEdgeBundleAuditBudgetExitCode);
      expect(result.stdoutText, contains('above the 1 B small-edge budget'));
    });

    test('fails budget gates for format-specific budgets', () {
      _writeProfile(root, formats: ['litert', 'onnx']);
      _writeBuildManifest(root, litertLinked: true, onnxLinked: true);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);
      _writeBytes(root, 'macos/Libraries/libonnxruntime.dylib', 512);

      final litertResult = runAqliEdgeBundleAuditCli([
        '--root',
        root.path,
        '--no-example-artifacts',
        '--litert-budget=1',
        '--fail-on-budget',
      ]);
      final onnxResult = runAqliEdgeBundleAuditCli([
        '--root',
        root.path,
        '--no-example-artifacts',
        '--onnx-budget',
        '1',
        '--fail-on-budget',
      ]);

      expect(litertResult.exitCode, aqliEdgeBundleAuditBudgetExitCode);
      expect(litertResult.stdoutText, contains('LiteRT budget'));
      expect(onnxResult.exitCode, aqliEdgeBundleAuditBudgetExitCode);
      expect(onnxResult.stdoutText, contains('ONNX budget'));
    });

    test('filters JSON audit by target platform', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);
      _writeBytes(root, 'android/src/main/jniLibs/arm64-v8a/libLiteRt.so', 64);

      final result = runAqliEdgeBundleAuditCli([
        '--root',
        root.path,
        '--platform=android',
        '--json',
        '--no-example-artifacts',
      ]);

      final decoded = jsonDecode(result.stdoutText) as Map<String, Object?>;
      final totals = decoded['totals'] as Map<String, Object?>;
      final targetEntries = decoded['targetEntries'] as List<Object?>;
      final targetEntriesText = jsonEncode(targetEntries);

      expect(result.exitCode, aqliEdgeBundleAuditOkExitCode);
      expect(decoded['targetPlatform'], 'android');
      expect(totals['litertBytes'], 64);
      expect(targetEntriesText, contains('android/src/main/jniLibs'));
      expect(targetEntriesText, isNot(contains('macos/Libraries')));
    });

    test('fails with findings exit code for findings gates', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);

      final result = runAqliEdgeBundleAuditCli([
        root.path,
        '--no-example-artifacts',
        '--native-budget=1',
        '--fail-on-findings',
      ]);

      expect(result.exitCode, aqliEdgeBundleAuditFindingsExitCode);
      expect(result.stdoutText, contains('Findings:'));
    });

    test('emits JSON with findings and notes', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true, optionalInvalid: true);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);

      final result = runAqliEdgeBundleAuditCli([
        '--root',
        root.path,
        '--json',
        '--no-example-artifacts',
      ]);

      final decoded = jsonDecode(result.stdoutText) as Map<String, Object?>;
      expect(result.exitCode, aqliEdgeBundleAuditOkExitCode);
      expect(decoded['findings'], isEmpty);
      expect(decoded['notes'], isA<List<Object?>>());
      expect(jsonEncode(decoded['notes']), contains('Optional native library'));
    });

    test('reports usage errors with a dedicated exit code', () {
      final result = runAqliEdgeBundleAuditCli(['--native-budget', 'fast']);

      expect(result.exitCode, aqliEdgeBundleAuditUsageExitCode);
      expect(result.stderrText, contains('Invalid byte size "fast"'));
      expect(result.stdoutText, contains('Usage:'));
    });

    test('reports invalid target platforms as usage errors', () {
      final result = runAqliEdgeBundleAuditCli(['--platform', 'windows']);

      expect(result.exitCode, aqliEdgeBundleAuditUsageExitCode);
      expect(result.stderrText, contains('Invalid platform "windows"'));
      expect(result.stdoutText, contains('Usage:'));
    });
  });
}

void _writeProfile(Directory root, {required List<String> formats}) {
  _writeJson(root, 'assets/aqli_edge_profile.json', {
    'runtimeTarget': 'mobile',
    'pluginPath': 'mobile/aqli_edge',
    'modelFormats': formats,
    'mobileFeatures': ['text', 'tts', 'vision'],
  });
}

void _writeBuildManifest(
  Directory root, {
  bool litertLinked = false,
  bool onnxLinked = false,
  bool optionalInvalid = false,
}) {
  _writeJson(root, 'assets/aqli_edge_build.json', {
    'runtime': 'aqli_edge_native',
    'version': '0.1.0',
    'host': 'test',
    'buildProfile': 'snapshot',
    'libraryPath': 'native/dist/lib/libaqli_edge_runtime.dylib',
    'headerPath': 'native/dist/include/aqli_edge_runtime.h',
    'modelFormats': ['litert', 'onnx'],
    'mobileFeatures': ['text', 'tts', 'vision'],
    'runtimeOrigin': 'aqli-builder-native-c',
    'runtimeIntegration': 'flutter-method-channel-ffi-native-c',
    'aqliRelationship': 'generated-by-aqli-builder',
    'usesAqliCli': false,
    'usesAqliJvmRuntime': false,
    'compiled': true,
    'litertRuntimeLinked': litertLinked,
    'onnxRuntimeLinked': onnxLinked,
    if (optionalInvalid)
      'optionalInvalidNativeLibraries': [
        {
          'label': 'LiteRT',
          'path': '/tmp/libtensorflowlite_c.dylib',
          'kind': 'HTML document text',
        },
      ],
  });
}

void _writeJson(Directory root, String relativePath, Object value) {
  _writeText(root, relativePath, jsonEncode(value));
}

void _writeText(Directory root, String relativePath, String value) {
  final file = File(_path(root, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(value);
}

void _writeBytes(Directory root, String relativePath, int count) {
  final file = File(_path(root, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(List.filled(count, 1));
}

String _path(Directory root, String relativePath) {
  return '${root.path}${Platform.pathSeparator}'
      '${relativePath.replaceAll('/', Platform.pathSeparator)}';
}
