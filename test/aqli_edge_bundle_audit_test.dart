import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_bundle_audit.dart';
import 'package:aqli_edge/aqli_edge_profile.dart';

void main() {
  group('AqliEdgeBundleAuditor', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('aqli_edge_audit_');
      _writeText(root, 'pubspec.yaml', 'name: aqli_edge\n');
      Directory(_path(root, 'macos')).createSync(recursive: true);
    });

    tearDown(() {
      root.deleteSync(recursive: true);
    });

    test('categorizes packaged runtimes and example artifacts', () {
      _writeProfile(root, formats: ['litert', 'onnx']);
      _writeBuildManifest(root, litertLinked: true, onnxLinked: true);
      _writeBytes(root, 'macos/Libraries/libaqli_edge_runtime.dylib', 128);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);
      _writeBytes(root, 'macos/Libraries/libonnxruntime.1.19.2.dylib', 512);
      _writeBytes(root, 'macos/Libraries/libonnxruntime.dylib', 512);
      _writeBytes(root, 'example/build/app/outputs/flutter-apk/app.apk', 1024);
      _writeBytes(
        root,
        'example/build/macos/Build/Products/Debug/Aqli.app/Contents/MacOS/Aqli',
        2048,
      );

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(
          pluginRoot: root.path,
          nativePayloadBudgetBytes: 1000,
          bridgeBudgetBytes: 64,
          liteRtBudgetBytes: 200,
          onnxBudgetBytes: 900,
        ),
      ).audit();

      expect(report.profile.supportsFormat(AqliEdgeModelFormat.litert), true);
      expect(report.profile.supportsFormat(AqliEdgeModelFormat.onnx), true);
      expect(report.packagedNativePayloadBytes, 1408);
      expect(report.bridgeBytes, 128);
      expect(report.litertBytes, 256);
      expect(report.onnxBytes, 1024);
      expect(report.exampleArtifactBytes, 3072);
      expect(report.nativePayloadBudgetExceeded, true);
      expect(report.bridgeBudgetExceeded, true);
      expect(report.liteRtBudgetExceeded, true);
      expect(report.onnxBudgetExceeded, true);
      expect(report.anyBudgetExceeded, true);
      expect(
        report.findings,
        contains(contains('Duplicate ONNX runtime aliases are packaged')),
      );
      expect(report.findings, contains(contains('small-edge budget')));
      expect(report.findings, contains(contains('bridge budget')));
      expect(report.findings, contains(contains('LiteRT budget')));
      expect(report.findings, contains(contains('ONNX budget')));
      expect(report.toJson()['entries'], isA<List<Object?>>());
      expect(report.toMarkdown(), contains('Packaged Native Runtime'));
      expect(report.toMarkdown(), contains('200 B LiteRT'));
      expect(report.toMarkdown(), contains('900 B ONNX'));
    });

    test('passes when format payloads stay within dedicated budgets', () {
      _writeProfile(root, formats: ['litert', 'onnx']);
      _writeBuildManifest(root, litertLinked: true, onnxLinked: true);
      _writeBytes(root, 'macos/Libraries/libaqli_edge_runtime.dylib', 128);
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);
      _writeBytes(root, 'macos/Libraries/libonnxruntime.1.19.2.dylib', 512);
      Link(
        _path(root, 'macos/Libraries/libonnxruntime.dylib'),
      ).createSync('libonnxruntime.1.19.2.dylib');

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(
          pluginRoot: root.path,
          nativePayloadBudgetBytes: 4096,
          bridgeBudgetBytes: 512,
          liteRtBudgetBytes: 512,
          onnxBudgetBytes: 1024,
        ),
      ).audit();

      expect(report.nativePayloadBudgetExceeded, isFalse);
      expect(report.bridgeBudgetExceeded, isFalse);
      expect(report.liteRtBudgetExceeded, isFalse);
      expect(report.onnxBudgetExceeded, isFalse);
      expect(report.anyBudgetExceeded, isFalse);
      expect(report.findings, isEmpty);
    });

    test('filters packaged payloads by target platform', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true);
      _writeBytes(root, 'macos/Libraries/libaqli_edge_runtime.dylib', 128);
      _writeBytes(root, 'macos/Libraries/libonnxruntime.dylib', 512);
      _writeBytes(
        root,
        'android/src/main/jniLibs/arm64-v8a/libaqli_edge_runtime.so',
        64,
      );
      _writeBytes(root, 'android/src/main/jniLibs/arm64-v8a/libLiteRt.so', 256);
      _writeBytes(root, 'example/build/app/outputs/flutter-apk/app.apk', 1024);
      _writeBytes(
        root,
        'example/build/macos/Build/Products/Debug/Aqli.app/Contents/MacOS/Aqli',
        2048,
      );

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(
          pluginRoot: root.path,
          targetPlatform: AqliEdgeBundlePlatforms.android,
        ),
      ).audit();
      final targetEntriesJson = report.toJson()['targetEntries'] as List;
      final targetEntriesText = jsonEncode(targetEntriesJson);

      expect(report.targetPlatform, AqliEdgeBundlePlatforms.android);
      expect(report.packagedNativePayloadBytes, 320);
      expect(report.bridgeBytes, 64);
      expect(report.litertBytes, 256);
      expect(report.onnxBytes, 0);
      expect(report.exampleArtifactBytes, 1024);
      expect(report.findings, isEmpty);
      expect(targetEntriesText, contains('arm64-v8a/libLiteRt.so'));
      expect(targetEntriesText, isNot(contains('macos/Libraries')));
      expect(report.toMarkdown(), contains('Platform: android'));
      expect(report.toMarkdown(), isNot(contains('macos/Libraries')));
    });

    test('reports missing packaged bridge for a concrete target', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true);
      _writeBytes(root, 'android/src/main/jniLibs/arm64-v8a/libLiteRt.so', 256);

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(
          pluginRoot: root.path,
          targetPlatform: AqliEdgeBundlePlatforms.android,
        ),
      ).audit();

      expect(
        report.findings,
        contains(
          'No packaged Aqli native bridge was found for android; '
          'package libaqli_edge_runtime for this target before shipping.',
        ),
      );
    });

    test('reports selected or linked formats without packaged libraries', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root, litertLinked: true);

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(pluginRoot: root.path),
      ).audit();

      expect(report.packagedNativePayloadBytes, 0);
      expect(
        report.findings,
        contains(
          'LiteRT is selected in the mobile profile, but no packaged '
          'LiteRT native library was found.',
        ),
      );
      expect(
        report.findings,
        contains(
          'Build manifest says LiteRT is linked, but the platform bundle '
          'does not contain a packaged LiteRT native library.',
        ),
      );
    });

    test('reports libraries packaged outside the selected format profile', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(root);
      _writeBytes(root, 'macos/Libraries/libonnxruntime.dylib', 512);

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(pluginRoot: root.path),
      ).audit();

      expect(
        report.findings,
        contains(
          'ONNX native libraries are packaged even though the mobile '
          'profile does not select ONNX; remove them for a smaller bundle.',
        ),
      );
    });

    test('counts symlink runtime aliases without duplicate-copy findings', () {
      _writeProfile(root, formats: ['onnx']);
      _writeBuildManifest(root, onnxLinked: true);
      _writeBytes(root, 'macos/Libraries/libonnxruntime.1.19.2.dylib', 512);
      Link(
        _path(root, 'macos/Libraries/libonnxruntime.dylib'),
      ).createSync('libonnxruntime.1.19.2.dylib');

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(pluginRoot: root.path),
      ).audit();

      expect(report.onnxEntries.length, 2);
      expect(report.onnxBytes, 512 + 'libonnxruntime.1.19.2.dylib'.length);
      expect(
        report.findings,
        isNot(contains(contains('Duplicate ONNX runtime aliases'))),
      );
    });

    test('reports optional invalid native sources as notes', () {
      _writeProfile(root, formats: ['litert']);
      _writeBuildManifest(
        root,
        litertLinked: true,
        optionalInvalidNativeLibrary: true,
      );
      _writeBytes(root, 'macos/Libraries/libLiteRt.dylib', 256);

      final report = AqliEdgeBundleAuditor(
        options: AqliEdgeBundleAuditOptions(pluginRoot: root.path),
      ).audit();

      expect(report.findings, isEmpty);
      expect(
        report.notes,
        contains(contains('Optional native library was ignored: LiteRT')),
      );
      expect(report.toJson()['notes'], isA<List<Object?>>());
      expect(report.toMarkdown(), contains('Findings: none'));
      expect(report.toMarkdown(), contains('Notes:'));
    });

    test('formats byte counts for user-facing audit output', () {
      expect(aqliEdgeFormatBytes(512), '512 B');
      expect(aqliEdgeFormatBytes(1024), '1 KiB');
      expect(aqliEdgeFormatBytes(1536), '1.5 KiB');
      expect(aqliEdgeFormatBytes(2 * 1024 * 1024), '2 MiB');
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
  bool optionalInvalidNativeLibrary = false,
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
    if (optionalInvalidNativeLibrary)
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
