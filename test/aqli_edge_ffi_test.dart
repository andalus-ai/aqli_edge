import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_ffi.dart';
import 'package:aqli_edge/aqli_edge_profile.dart';

void main() {
  final runtimeLibrary = File('native/dist/lib/libaqli_edge_runtime.dylib');
  final canRunHostDylib = Platform.isMacOS && runtimeLibrary.existsSync();

  test('formats native status exceptions for user-facing logs', () {
    const exception = AqliEdgeFfiException(
      6,
      'LiteRT native library is packaged; text generation adapter is not wired yet',
    );

    expect(exception.code, 'AQLI_EDGE_DELEGATE_NOT_READY');
    expect(
      exception.displayMessage,
      'AQLI_EDGE_DELEGATE_NOT_READY: LiteRT native library is packaged; '
      'text generation adapter is not wired yet',
    );
    expect(exception.toString(), exception.displayMessage);
    expect(aqliEdgeStatusCodeName(404), 'AQLI_EDGE_ERROR_404');
  });

  test('reports an empty direct FFI model cache before native loading', () {
    final ffi = AqliEdgeFFI(includeDefaultCandidates: false);
    final snapshot = ffi.modelCacheSnapshot;

    expect(snapshot.hasOpenModel, isFalse);
    expect(snapshot.matches('litert', 'memory://example'), isFalse);
    expect(snapshot.toMap(), {
      'hasOpenModel': false,
      'format': null,
      'modelPath': null,
      'openCount': 0,
      'cacheHitCount': 0,
      'releaseCount': 0,
    });

    ffi.releaseModelCache();
    expect(ffi.modelCacheSnapshot.releaseCount, 0);
  });

  test(
    'runs an operation through the host native FFI bridge',
    () {
      final ffi = AqliEdgeFFI(
        libraryCandidates: [runtimeLibrary.absolute.path],
        includeDefaultCandidates: false,
      );

      expect(ffi.isLoaded, isTrue);
      expect(ffi.canRunOperation, isTrue);
      expect(ffi.canProbeModel, isTrue);
      expect(ffi.canReadAdapterDiagnostics, isTrue);
      expect(ffi.getVersion(), isNotEmpty);
      expect(ffi.getBuildProfile(), isNotEmpty);
      expect(ffi.getModelFormats(), contains('litert'));
      expect(ffi.getModelFormats(), contains('onnx'));
      expect(ffi.getMobileFeatures(), contains('text'));
      expect(ffi.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
      expect(ffi.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
      expect(ffi.supportsFeature(AqliEdgeFeature.text), isTrue);
      expect(ffi.modelCacheSnapshot.hasOpenModel, isFalse);

      final response = ffi.runOperation(
        const AqliEdgeOperationRequest(
          prompt: 'hello ffi',
          maxGeneratedTokens: 2,
        ),
      );

      expect(response, contains('aqli_edge native bridge accepted prompt'));
      expect(response, contains('mode=text'));
      var snapshot = ffi.modelCacheSnapshot;
      expect(snapshot.hasOpenModel, isTrue);
      expect(snapshot.matches('litert', 'memory://example-model'), isTrue);
      expect(snapshot.openCount, 1);
      expect(snapshot.cacheHitCount, 0);

      final cachedResponse = ffi.runOperation(
        const AqliEdgeOperationRequest(
          prompt: 'hello cached ffi',
          maxGeneratedTokens: 2,
        ),
      );

      expect(
        cachedResponse,
        contains('aqli_edge native bridge accepted prompt'),
      );
      snapshot = ffi.modelCacheSnapshot;
      expect(snapshot.hasOpenModel, isTrue);
      expect(snapshot.openCount, 1);
      expect(snapshot.cacheHitCount, 1);
      ffi.releaseModelCache();
      snapshot = ffi.modelCacheSnapshot;
      expect(snapshot.hasOpenModel, isFalse);
      expect(snapshot.openCount, 1);
      expect(snapshot.cacheHitCount, 1);
      expect(snapshot.releaseCount, 1);
    },
    skip: canRunHostDylib
        ? false
        : 'Host Aqli Edge dylib is only packaged for local macOS FFI smoke.',
  );

  test(
    'reads probe and diagnostics through the host native FFI bridge',
    () {
      final ffi = AqliEdgeFFI(
        libraryCandidates: [runtimeLibrary.absolute.path],
        includeDefaultCandidates: false,
      );
      final request = const AqliEdgeModelProbeRequest(
        modelPath: 'memory://ffi-probe-model',
      );

      final probe = ffi.probeModel(request);
      final diagnostics = ffi.getAdapterDiagnostics(request);

      expect(probe, isNotNull);
      expect(probe!.ready, isTrue);
      expect(probe.code, 'AQLI_EDGE_OK');
      expect(probe.bridgeOnly, isTrue);
      expect(probe.delegateName, 'aqli-edge-bridge');

      expect(diagnostics, isNotNull);
      expect(diagnostics!.ready, isTrue);
      expect(diagnostics.code, 'AQLI_EDGE_OK');
      expect(diagnostics.adapterName, 'aqli-edge-bridge');
      expect(diagnostics.checks['adapterRunnable'], isTrue);
    },
    skip: canRunHostDylib
        ? false
        : 'Host Aqli Edge dylib is only packaged for local macOS FFI smoke.',
  );

  test(
    'runs a streaming operation through the host native FFI bridge',
    () async {
      final ffi = AqliEdgeFFI(
        libraryCandidates: [runtimeLibrary.absolute.path],
        includeDefaultCandidates: false,
      );

      final stream = ffi.runOperationStream(
        const AqliEdgeOperationRequest(
          prompt: 'hello stream',
          maxGeneratedTokens: 2,
        ),
      );

      final tokens = await stream.toList();

      // Native mock just splits string or prints something like "aqli_edge native bridge accepted prompt"
      // Wait, native mock tokens might just be arbitrary string characters or mock tokens
      expect(tokens, isNotEmpty);
      expect(tokens.join(), equals('[mock token 0][mock token 1]'));
    },
    skip: canRunHostDylib
        ? false
        : 'Host Aqli Edge dylib is only packaged for local macOS FFI smoke.',
  );
}
