// This is a basic Flutter integration test.
//
// Since integration tests run in a full Flutter application, they can interact
// with the host side of a plugin implementation, unlike Dart unit tests.
//
// For more information about Flutter integration tests, please see
// https://flutter.dev/to/integration-testing

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:aqli_edge/aqli_edge.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('getPlatformVersion test', (WidgetTester tester) async {
    final AqliEdge plugin = AqliEdge();
    final String? version = await plugin.getPlatformVersion();
    // The version string depends on the host platform running the test, so
    // just assert that some non-empty string is returned.
    expect(version?.isNotEmpty, true);
  });

  testWidgets('native runtime profile test', (WidgetTester tester) async {
    final AqliEdge plugin = AqliEdge();
    final profile = await plugin.getRuntimeProfile();
    final nativeInfo = await plugin.getNativeRuntimeInfo();
    final delegates = await plugin.getNativeDelegates();
    final probe = await plugin.probeModel(
      const AqliEdgeModelProbeRequest(modelPath: 'memory://example-model'),
    );
    await plugin.warmModel(
      const AqliEdgeModelProbeRequest(modelPath: 'memory://example-model'),
    );
    final response = await plugin.runOperation(
      const AqliEdgeOperationRequest(prompt: 'hello native edge'),
    );
    final onnxResponse = await plugin.runOperation(
      const AqliEdgeOperationRequest(
        prompt: 'hello onnx edge',
        format: AqliEdgeModelFormat.onnx,
      ),
    );

    expect(profile.supportsFormat(AqliEdgeModelFormat.litert), true);
    expect(profile.supportsFormat(AqliEdgeModelFormat.onnx), true);
    expect(nativeInfo.supportsFormat(AqliEdgeModelFormat.onnx), true);
    expect(nativeInfo.runtime, 'aqli_edge_native');
    expect(nativeInfo.aqliRelationship, 'generated-by-aqli-builder');
    expect(nativeInfo.usesAqliCli, false);
    expect(
      nativeInfo.runtimeExecutionMode,
      AqliEdgeRuntimeExecutionMode.nativeBridge,
    );
    expect(nativeInfo.usesNativeEdgeRuntime, true);
    expect(nativeInfo.nativeBridgeBlockReason, isNull);
    expect(nativeInfo.nativeEdgeContract.satisfied, true);
    expect(nativeInfo.runtimeExportsVerified, true);
    expect(nativeInfo.runtimeExportSymbolCount, greaterThanOrEqualTo(16));
    expect(nativeInfo.macosDeploymentTarget, isNotEmpty);
    expect(delegates.map((delegate) => delegate.kind), contains('bridge'));
    expect(delegates.map((delegate) => delegate.kind), contains('litert'));
    expect(delegates.map((delegate) => delegate.kind), contains('onnx'));
    final litertDelegate = delegates.firstWhere(
      (delegate) => delegate.matchesFormat(AqliEdgeModelFormat.litert),
    );
    final onnxDelegate = delegates.firstWhere(
      (delegate) => delegate.matchesFormat(AqliEdgeModelFormat.onnx),
    );
    expect(nativeInfo.litertRuntimeLinked, litertDelegate.linked);
    expect(nativeInfo.litertTextGenerationRunnable, litertDelegate.runnable);
    expect(nativeInfo.onnxRuntimeLinked, onnxDelegate.linked);
    expect(nativeInfo.onnxTextGenerationRunnable, onnxDelegate.runnable);
    expect(probe.ready, true);
    expect(probe.bridgeOnly, true);
    expect(probe.delegateName, 'aqli-edge-bridge');
    expect(response.contains('native bridge accepted prompt'), true);
    expect(response.contains('format=litert'), true);
    expect(onnxResponse.contains('native bridge accepted prompt'), true);
    expect(onnxResponse.contains('format=onnx'), true);
    await plugin.releaseModelCache();
  });

  testWidgets('native runtime reports not-ready file backends', (
    WidgetTester tester,
  ) async {
    final AqliEdge plugin = AqliEdge();
    final tempDir = await Directory.systemTemp.createTemp('aqli_edge_');
    final model = File('${tempDir.path}/model.litertlm');
    await model.writeAsString('placeholder');
    final probe = await plugin.probeModel(
      AqliEdgeModelProbeRequest(modelPath: model.path),
    );

    try {
      const notReadyCodes = {
        'AQLI_EDGE_BACKEND_NOT_LINKED',
        'AQLI_EDGE_DELEGATE_NOT_READY',
      };

      expect(probe.ready, false);
      expect(notReadyCodes, contains(probe.code));
      expect(probe.delegateKind, 'litert');
      expect(probe.delegateRunnable, false);
      expect(probe.modelFileChecked, true);
      expect(probe.modelFileReadable, true);
      await expectLater(
        plugin.runOperation(
          AqliEdgeOperationRequest(
            prompt: 'hello filesystem model',
            modelPath: model.path,
          ),
        ),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            isIn(notReadyCodes),
          ),
        ),
      );
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}
