import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_ffi.dart';
import 'package:aqli_edge/aqli_edge_method_channel.dart';
import 'package:aqli_edge/aqli_edge_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MethodChannelAqliEdge platform = MethodChannelAqliEdge();
  const MethodChannel channel = MethodChannel('aqli_edge');
  final runtimeLibrary = File('native/dist/lib/libaqli_edge_runtime.dylib');
  final canRunHostDylib = Platform.isMacOS && runtimeLibrary.existsSync();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          switch (methodCall.method) {
            case 'getPlatformVersion':
              return '42';
            case 'getCapabilityManifest':
              return {
                'schemaVersion': 1,
                'runtime': {
                  'name': 'aqli_edge',
                  'version': '0.1.0',
                  'origin': 'android-native-runtime',
                },
                'target': {
                  'platform': 'android',
                  'abis': ['arm64-v8a'],
                },
                'formats': [
                  {'id': 'litert', 'policy': 'execution-priority', 'extensions': ['.litertlm']},
                  {'id': 'onnx', 'policy': 'execution-priority', 'extensions': ['.onnx']},
                  {'id': 'safetensors', 'policy': 'import-only', 'extensions': ['.safetensors']},
                  {'id': 'gguf', 'policy': 'deferred', 'extensions': ['.gguf']},
                ],
                'backends': [
                  {'id': 'litert', 'linked': true, 'packaged': true, 'verified': false, 'version': null, 'accelerators': []},
                  {'id': 'litert-lm', 'linked': false, 'packaged': false, 'verified': false, 'version': null, 'accelerators': []},
                  {'id': 'onnx-runtime', 'linked': false, 'packaged': false, 'verified': false, 'version': null, 'accelerators': []},
                ],
                'operations': [
                  {
                    'id': 'text-generation', 'declared': true, 'available': true,
                    'compatible': false, 'runnable': false, 'verified': false,
                    'offline': false, 'streaming': false, 'backend': 'litert',
                    'modelIds': [], 'reason': 'delegate linked but not runnable',
                  },
                ],
                'artifacts': [],
              };
            case 'getRuntimeProfile':
              return {
                'runtimeTarget': 'mobile',
                'modelFormats': ['litert', 'onnx'],
                'mobileFeatures': ['text', 'speech-to-text', 'multimodal'],
              };
            case 'getNativeRuntimeInfo':
              return {
                'runtime': 'aqli_edge_native',
                'version': '0.1.0',
                'host': 'test-host',
                'buildProfile': 'snapshot',
                'libraryPath': 'native/dist/lib/libaqli_edge_runtime.dylib',
                'headerPath': 'native/dist/include/aqli_edge_runtime.h',
                'modelFormats': ['litert', 'onnx'],
                'mobileFeatures': ['text', 'speech-to-text', 'multimodal'],
                'runtimeOrigin': 'aqli-builder-native-c',
                'runtimeIntegration': 'flutter-method-channel-ffi-native-c',
                'aqliRelationship': 'generated-by-aqli-builder',
                'usesAqliCli': false,
                'usesAqliJvmRuntime': false,
                'compiled': true,
                'runtimeExportsVerified': true,
                'runtimeExportSymbolCount': 18,
                'macosDeploymentTarget': '14.0',
                'litertRuntimeLinked': true,
                'litertTextGenerationRunnable': false,
                'onnxRuntimeLinked': false,
                'onnxTextGenerationRunnable': false,
                'androidBridgeRuntimePackaged': true,
                'androidRuntimeExportsVerified': true,
                'androidRuntimeExportLibraryCount': 1,
                'androidAbis': ['arm64-v8a'],
                'androidPlatform': 'android-24',
                'androidNdkToolchainFile':
                    '/opt/android-ndk/build/cmake/android.toolchain.cmake',
                'androidLiteRtRuntimePackaged': true,
                'androidOnnxRuntimePackaged': false,
                'androidBridgeRuntimeError': '',
                'invalidNativeLibraries': [
                  {
                    'label': 'LiteRT',
                    'path': '/tmp/libtensorflowlite_c.dylib',
                    'kind': 'HTML document text',
                  },
                ],
                'optionalInvalidNativeLibraries': [
                  {
                    'label': 'LiteRT',
                    'path': '/tmp/optional-libtensorflowlite_c.dylib',
                    'kind': 'HTML document text',
                  },
                ],
              };
            case 'getNativeDelegates':
              return [
                {
                  'name': 'aqli-edge-bridge',
                  'kind': 'bridge',
                  'format': '*',
                  'linked': true,
                  'runnable': true,
                  'message': 'bridge smoke delegate is available',
                },
                {
                  'name': 'aqli-litert-native',
                  'kind': 'litert',
                  'format': 'litert',
                  'linked': false,
                  'runnable': false,
                  'message': 'LiteRT native delegate is not linked yet',
                },
                {
                  'name': 'aqli-onnx-native',
                  'kind': 'onnx',
                  'format': 'onnx',
                  'linked': 'true',
                  'runnable': 'true',
                  'message': 'ONNX native delegate is linked',
                },
              ];
            case 'probeModel':
              final arguments = methodCall.arguments as Map<Object?, Object?>;
              return {
                'ready': true,
                'status': 0,
                'code': 'AQLI_EDGE_OK',
                'message': 'mock ready',
                'modelPath': arguments['modelPath'],
                'format': arguments['format'],
                'mode': arguments['mode'],
                'requiredFeature': 'text',
                'backendLinked': false,
                'bridgeOnly': true,
                'delegateName': 'aqli-edge-bridge',
                'delegateKind': 'bridge',
                'delegateLinked': true,
                'delegateRunnable': true,
                'delegateMessage': 'bridge smoke delegate is available',
                'modelFileChecked': false,
                'modelFileReadable': false,
                'modelFileBytes': 0,
                'modelContainer': '',
                'modelRecognized': false,
                'modelNativeLoadable': false,
                'modelInspection': '',
                'modelTokenizerPath': '',
                'modelGenerationConfigPath': '',
                'modelGenerationStopTokens': '',
                'modelGenerationStopSource': '',
                'modelSegmentCount': 0,
                'modelLoadableSegmentIndex': -1,
                'modelLoadableSegmentOffset': 0,
                'modelLoadableSegmentBytes': 0,
                'modelSignatureCount': 0,
                'modelSignatures': '',
                'modelGraphCompiled': false,
                'modelGraphFullyAccelerated': false,
                'modelGraphLayout': '',
                'modelGraphSegments': '',
                'modelGraphDecodeSegmentIndex': -1,
                'modelGraphEmbedderSegmentIndex': -1,
                'modelGraphPerLayerSegmentIndex': -1,
                'modelGraphAuxiliaryCompiled': 0,
                'modelGraphAuxiliaryInvoked': 0,
                'modelGraphAuxiliaryOutputBytes': 0,
                'modelGraphAuxiliaryMessage': '',
                'modelGraphDecodeCompiled': 0,
                'modelGraphDecodeInvoked': 0,
                'modelGraphDecodeOutputBytes': 0,
                'modelGraphDecodeLogitsBytes': 0,
                'modelGraphDecodeGreedyTokenId': -1,
                'modelGraphDecodeTopTokenIds': '',
                'modelGraphDecodeTopLogits': '',
                'modelGraphDecodeTopTokenTexts': '',
                'modelGraphDecodeMessage': '',
                'modelGraphMessage': '',
                'modelGraphInputCount': 0,
                'modelGraphOutputCount': 0,
                'modelGraphKvCacheCount': 0,
                'modelGraphKvCacheInputCount': 0,
                'modelGraphKvCacheOutputCount': 0,
                'modelGraphLogitsOutput': false,
                'modelGraphTokenInputCount': 0,
                'modelGraphEmbeddingInputCount': 0,
                'modelGraphPerLayerEmbeddingInputCount': 0,
                'modelGraphPositionInputCount': 0,
                'modelGraphMaskInputCount': 0,
                'modelGraphParamInputCount': 0,
                'modelGraphInputBytes': 0,
                'modelGraphOutputBytes': 0,
                'modelGraphIoSummary': '',
                'modelGraphDecodeInputs': '',
                'modelGraphDecodeOutputs': '',
                'modelGraphInvocationPlan': '',
                'nextStep': 'Run the selected model',
              };
            case 'getAdapterDiagnostics':
              final arguments = methodCall.arguments as Map<Object?, Object?>;
              return {
                'ready': false,
                'status': 6,
                'code': 'AQLI_EDGE_DELEGATE_NOT_READY',
                'message': 'mock adapter pending',
                'modelPath': arguments['modelPath'],
                'format': arguments['format'],
                'mode': arguments['mode'],
                'requiredFeature': 'text',
                'adapterName': 'aqli-litert-native',
                'adapterKind': 'litert',
                'adapterLinked': true,
                'adapterRunnable': false,
                'adapterMessage': 'adapter pending',
                'modelFileChecked': true,
                'modelFileReadable': true,
                'modelFileBytes': 123,
                'modelContainer': 'litertlm',
                'modelRecognized': true,
                'modelNativeLoadable': true,
                'modelInspection': 'container recognized',
                'modelTokenizerPath': '/models/gemma/tokenizer.json',
                'modelGenerationConfigPath':
                    '/models/gemma/generation_config.json',
                'modelGenerationStopTokens': '106,1',
                'modelGenerationStopSource':
                    'generation-config+tokenizer-vocab',
                'modelSegmentCount': 3,
                'modelLoadableSegmentIndex': 1,
                'modelLoadableSegmentOffset': 4096,
                'modelLoadableSegmentBytes': 8192,
                'modelSignatureCount': 2,
                'modelSignatures': 'prefill_128, decode',
                'modelGraphCompiled': true,
                'modelGraphFullyAccelerated': false,
                'modelGraphLayout': 'raw-self-contained',
                'modelGraphSegments': 'embedder=0, perLayer=1, decode=8',
                'modelGraphDecodeSegmentIndex': 8,
                'modelGraphEmbedderSegmentIndex': 0,
                'modelGraphPerLayerSegmentIndex': 1,
                'modelGraphAuxiliaryCompiled': 2,
                'modelGraphAuxiliaryInvoked': 2,
                'modelGraphAuxiliaryOutputBytes': 4096,
                'modelGraphAuxiliaryMessage':
                    'LiteRT raw embedder/per-layer invocation smoke passed',
                'modelGraphDecodeCompiled': 3,
                'modelGraphDecodeInvoked': 3,
                'modelGraphDecodeOutputBytes': 295994368,
                'modelGraphDecodeLogitsBytes': 262144,
                'modelGraphDecodeGreedyTokenId': 42,
                'modelGraphDecodeTopTokenIds': '42,7,9',
                'modelGraphDecodeTopLogits': '42=12.5,7=11.0,9=10.25',
                'modelGraphDecodeTopTokenTexts': '42=hello,7=world,9=!',
                'modelGraphDecodeMessage':
                    'LiteRT raw one-token decode smoke passed',
                'modelGraphMessage': 'LiteRT C API compiled embedded graph',
                'modelGraphInputCount': 5,
                'modelGraphOutputCount': 2,
                'modelGraphKvCacheCount': 4,
                'modelGraphKvCacheInputCount': 2,
                'modelGraphKvCacheOutputCount': 2,
                'modelGraphLogitsOutput': true,
                'modelGraphTokenInputCount': 1,
                'modelGraphEmbeddingInputCount': 0,
                'modelGraphPerLayerEmbeddingInputCount': 0,
                'modelGraphPositionInputCount': 1,
                'modelGraphMaskInputCount': 1,
                'modelGraphParamInputCount': 1,
                'modelGraphInputBytes': 1024,
                'modelGraphOutputBytes': 2048,
                'modelGraphIoSummary':
                    'decode in=5 out=2 kv=4 logits=yes inBytes=1024 outBytes=2048',
                'modelGraphDecodeInputs':
                    'tokens, positions, mask, kv_cache_k, param_tensor',
                'modelGraphDecodeOutputs': 'logits, kv_cache_k_out',
                'modelGraphInvocationPlan':
                    'decode token=1 position=1 mask=1 param=1 kv_in=2 kv_out=2 logits=yes',
                'nextStep': 'Wire LiteRT-LM text generation adapter',
                'checks': {
                  'runtimeProfile': true,
                  'nativeDelegate': true,
                  'modelFile': true,
                  'modelFormat': true,
                  'modelGraph': true,
                  'modelCompile': true,
                  'modelIo': true,
                  'modelInvocationPlan': true,
                  'modelAuxiliaryInvocation': true,
                  'modelDecodeInvocation': true,
                  'adapterRunnable': false,
                },
              };
            case 'warmModel':
              return null;
            case 'releaseModelCache':
              return null;
            case 'runText':
              final arguments = methodCall.arguments as Map<Object?, Object?>;
              return 'native:${arguments['prompt']}:max=${arguments['maxGeneratedTokens']}';
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('getPlatformVersion', () async {
    expect(await platform.getPlatformVersion(), '42');
  });

  test('getCapabilityManifest reads the native target manifest', () async {
    final manifest = await platform.getCapabilityManifest();

    expect(manifest.runtime['origin'], 'android-native-runtime');
    expect(manifest.target['platform'], 'android');
    expect(manifest.target['abis'], ['arm64-v8a']);
    expect(manifest.backends.singleWhere((item) => item.id == 'litert').available, isTrue);
    expect(manifest.canRun('text-generation'), isFalse);
    expect(manifest.isVerified('text-generation'), isFalse);
    expect(manifest.isOfflineCapable('text-generation'), isFalse);
  });

  test('getRuntimeProfile', () async {
    final profile = await platform.getRuntimeProfile();

    expect(profile.runtimeTarget, 'mobile');
    expect(profile.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
    expect(profile.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
    expect(profile.supportsFeature(AqliEdgeFeature.speechToText), isTrue);
    expect(profile.supportsFeature(AqliEdgeFeature.multimodal), isTrue);
  });

  test('getRuntimeProfile falls back to mobile defaults', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);

    final profile = await platform.getRuntimeProfile();

    expect(profile.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
    expect(profile.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
    expect(profile.supportsFeature(AqliEdgeFeature.text), isTrue);
  });

  test(
    'getRuntimeProfile uses FFI metadata when channel is unavailable',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      final ffiPlatform = MethodChannelAqliEdge(
        ffi: AqliEdgeFFI(
          libraryCandidates: [runtimeLibrary.absolute.path],
          includeDefaultCandidates: false,
        ),
      );

      final profile = await ffiPlatform.getRuntimeProfile();

      expect(profile.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
      expect(profile.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
      expect(profile.supportsFeature(AqliEdgeFeature.text), isTrue);
      expect(profile.features, isNotEmpty);
    },
    skip: canRunHostDylib
        ? false
        : 'Host Aqli Edge dylib is only packaged for local macOS FFI smoke.',
  );

  test('getNativeRuntimeInfo', () async {
    final info = await platform.getNativeRuntimeInfo();

    expect(info.runtime, 'aqli_edge_native');
    expect(info.host, 'test-host');
    expect(info.runtimeOrigin, 'aqli-builder-native-c');
    expect(info.runtimeIntegration, 'flutter-method-channel-ffi-native-c');
    expect(info.aqliRelationship, 'generated-by-aqli-builder');
    expect(info.usesAqliCli, isFalse);
    expect(info.usesAqliJvmRuntime, isFalse);
    expect(
      info.runtimeExecutionMode,
      AqliEdgeRuntimeExecutionMode.nativeBridge,
    );
    expect(info.usesNativeEdgeRuntime, isTrue);
    expect(info.usesAqliHostedRuntime, isFalse);
    expect(info.nativeBridgeBlockReason, isNull);
    expect(info.nativeEdgeContract.satisfied, isTrue);
    expect(info.compiled, isTrue);
    expect(info.runtimeExportsVerified, isTrue);
    expect(info.runtimeExportSymbolCount, 18);
    expect(info.macosDeploymentTarget, '14.0');
    expect(info.litertRuntimeLinked, isFalse);
    expect(info.litertTextGenerationRunnable, isFalse);
    expect(info.onnxRuntimeLinked, isTrue);
    expect(info.onnxTextGenerationRunnable, isTrue);
    expect(info.androidBridgeRuntimePackaged, isTrue);
    expect(info.androidRuntimeExportsVerified, isTrue);
    expect(info.androidRuntimeExportLibraryCount, 1);
    expect(info.androidAbis, ['arm64-v8a']);
    expect(info.androidPlatform, 'android-24');
    expect(info.androidNdkToolchainFile, contains('android.toolchain.cmake'));
    expect(info.androidBridgeRuntimeError, isEmpty);
    expect(info.androidLiteRtRuntimePackaged, isTrue);
    expect(info.androidOnnxRuntimePackaged, isFalse);
    expect(info.runtimeLinkedForFormat(AqliEdgeModelFormat.litert), isFalse);
    expect(
      info.textGenerationRunnableForFormat(AqliEdgeModelFormat.litert),
      isFalse,
    );
    expect(info.runtimeLinkedForFormat(AqliEdgeModelFormat.onnx), isTrue);
    expect(
      info.textGenerationRunnableForFormat(AqliEdgeModelFormat.onnx),
      isTrue,
    );
    expect(
      info.androidRuntimePackagedForFormat(AqliEdgeModelFormat.litert),
      isTrue,
    );
    expect(
      info.androidRuntimePackagedForFormat(AqliEdgeModelFormat.onnx),
      isFalse,
    );
    expect(info.invalidNativeLibraries.single.label, 'LiteRT');
    expect(info.invalidNativeLibraries.single.kind, 'HTML document text');
    expect(info.hasOptionalInvalidNativeLibraries, isTrue);
    expect(info.optionalInvalidNativeLibraries.single.label, 'LiteRT');
    expect(
      info.optionalInvalidNativeLibraries.single.kind,
      'HTML document text',
    );
    expect(
      info.invalidNativeLibrariesForFormat(AqliEdgeModelFormat.litert),
      hasLength(1),
    );
    expect(
      info.optionalInvalidNativeLibrariesForFormat(AqliEdgeModelFormat.litert),
      hasLength(1),
    );
    expect(
      info.invalidNativeLibrariesForFormat(AqliEdgeModelFormat.onnx),
      isEmpty,
    );
    expect(
      info.optionalInvalidNativeLibrariesForFormat(AqliEdgeModelFormat.onnx),
      isEmpty,
    );
    expect(info.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
    expect(info.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
    expect(info.supportsFeature(AqliEdgeFeature.multimodal), isTrue);
    expect(info.ffiModelCache.hasOpenModel, isFalse);
    expect(info.ffiModelCache.hasActivity, isFalse);
  });

  test(
    'getNativeRuntimeInfo overlays stale channel metadata with FFI metadata',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
            switch (methodCall.method) {
              case 'getNativeRuntimeInfo':
                return {
                  'runtime': 'aqli_edge_native',
                  'version': 'stale',
                  'host': 'test-host',
                  'buildProfile': 'stale',
                  'libraryPath': 'native/dist/lib/libaqli_edge_runtime.dylib',
                  'headerPath': 'native/dist/include/aqli_edge_runtime.h',
                  'modelFormats': ['litert'],
                  'mobileFeatures': ['text'],
                  'runtimeOrigin': 'aqli-builder-native-c',
                  'runtimeIntegration': 'flutter-method-channel-ffi-native-c',
                  'compiled': true,
                };
              case 'getNativeDelegates':
                return null;
            }
            return null;
          });
      final ffiPlatform = MethodChannelAqliEdge(
        ffi: AqliEdgeFFI(
          libraryCandidates: [runtimeLibrary.absolute.path],
          includeDefaultCandidates: false,
        ),
      );

      var info = await ffiPlatform.getNativeRuntimeInfo();

      expect(info.version, isNot('stale'));
      expect(info.buildProfile, isNot('stale'));
      expect(info.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
      expect(info.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
      expect(info.supportsFeature(AqliEdgeFeature.text), isTrue);
      expect(info.features, isNotEmpty);
      expect(info.ffiModelCache.hasOpenModel, isFalse);

      final response = await ffiPlatform.runOperation(
        const AqliEdgeOperationRequest(prompt: 'cache overlay'),
      );
      expect(response, contains('aqli_edge native bridge accepted prompt'));

      info = await ffiPlatform.getNativeRuntimeInfo();
      expect(info.ffiModelCache.hasOpenModel, isTrue);
      expect(info.ffiModelCache.format, 'litert');
      expect(info.ffiModelCache.modelPath, 'memory://example-model');
      expect(info.ffiModelCache.openCount, 1);
      expect(info.ffiModelCache.cacheHitCount, 0);
      expect(
        info.ffiModelCache.matches('litert', 'memory://example-model'),
        isTrue,
      );
    },
    skip: canRunHostDylib
        ? false
        : 'Host Aqli Edge dylib is only packaged for local macOS FFI smoke.',
  );

  test('getNativeDelegates', () async {
    final delegates = await platform.getNativeDelegates();

    expect(delegates, hasLength(3));
    expect(delegates.first.name, 'aqli-edge-bridge');
    expect(delegates.first.linked, isTrue);
    expect(delegates.first.runnable, isTrue);
    expect(delegates.first.matchesFormat(AqliEdgeModelFormat.litert), isFalse);
    expect(delegates.first.matchesFormat(AqliEdgeModelFormat.onnx), isFalse);
    expect(delegates[1].kind, 'litert');
    expect(delegates[1].linked, isFalse);
    expect(delegates[1].runnable, isFalse);
    expect(delegates[1].matchesFormat(AqliEdgeModelFormat.litert), isTrue);
    expect(delegates[1].matchesFormat(AqliEdgeModelFormat.onnx), isFalse);
    expect(delegates.last.kind, 'onnx');
    expect(delegates.last.linked, isTrue);
    expect(delegates.last.runnable, isTrue);
    expect(delegates.last.matchesFormat(AqliEdgeModelFormat.litert), isFalse);
    expect(delegates.last.matchesFormat(AqliEdgeModelFormat.onnx), isTrue);
  });

  test('probeModel', () async {
    final probe = await platform.probeModel(
      const AqliEdgeModelProbeRequest(modelPath: 'memory://example-model'),
    );

    expect(probe.ready, isTrue);
    expect(probe.code, 'AQLI_EDGE_OK');
    expect(probe.bridgeOnly, isTrue);
    expect(probe.delegateRunnable, isTrue);
    expect(probe.modelFileChecked, isFalse);
    expect(probe.nextStep, 'Run the selected model');
  });

  test('getAdapterDiagnostics', () async {
    final diagnostics = await platform.getAdapterDiagnostics(
      const AqliEdgeModelProbeRequest(modelPath: '/models/gemma.litertlm'),
    );

    expect(diagnostics.ready, isFalse);
    expect(diagnostics.code, 'AQLI_EDGE_DELEGATE_NOT_READY');
    expect(diagnostics.adapterLinked, isTrue);
    expect(diagnostics.adapterRunnable, isFalse);
    expect(diagnostics.modelRecognized, isTrue);
    expect(diagnostics.modelNativeLoadable, isTrue);
    expect(diagnostics.modelContainer, 'litertlm');
    expect(diagnostics.modelTokenizerPath, contains('tokenizer.json'));
    expect(
      diagnostics.modelGenerationConfigPath,
      contains('generation_config.json'),
    );
    expect(diagnostics.modelGenerationStopTokens, '106,1');
    expect(
      diagnostics.modelGenerationStopSource,
      'generation-config+tokenizer-vocab',
    );
    expect(diagnostics.modelSegmentCount, 3);
    expect(diagnostics.modelLoadableSegmentIndex, 1);
    expect(diagnostics.modelSignatures, contains('decode'));
    expect(diagnostics.modelGraphCompiled, isTrue);
    expect(diagnostics.modelGraphLayout, 'raw-self-contained');
    expect(diagnostics.modelGraphSegments, contains('decode=8'));
    expect(diagnostics.modelGraphDecodeSegmentIndex, 8);
    expect(diagnostics.modelGraphEmbedderSegmentIndex, 0);
    expect(diagnostics.modelGraphPerLayerSegmentIndex, 1);
    expect(diagnostics.modelGraphAuxiliaryCompiled, 2);
    expect(diagnostics.modelGraphAuxiliaryInvoked, 2);
    expect(diagnostics.modelGraphAuxiliaryOutputBytes, 4096);
    expect(diagnostics.modelGraphAuxiliaryMessage, contains('smoke passed'));
    expect(diagnostics.modelGraphDecodeCompiled, 3);
    expect(diagnostics.modelGraphDecodeInvoked, 3);
    expect(diagnostics.modelGraphDecodeOutputBytes, 295994368);
    expect(diagnostics.modelGraphDecodeLogitsBytes, 262144);
    expect(diagnostics.modelGraphDecodeGreedyTokenId, 42);
    expect(diagnostics.modelGraphDecodeTopTokenIds, '42,7,9');
    expect(diagnostics.modelGraphDecodeTopLogits, contains('42=12.5'));
    expect(diagnostics.modelGraphDecodeTopTokenTexts, contains('42=hello'));
    expect(diagnostics.modelGraphDecodeMessage, contains('decode smoke'));
    expect(diagnostics.modelGraphMessage, contains('compiled'));
    expect(diagnostics.modelGraphInputCount, 5);
    expect(diagnostics.modelGraphOutputCount, 2);
    expect(diagnostics.modelGraphKvCacheCount, 4);
    expect(diagnostics.modelGraphKvCacheInputCount, 2);
    expect(diagnostics.modelGraphKvCacheOutputCount, 2);
    expect(diagnostics.modelGraphTokenInputCount, 1);
    expect(diagnostics.modelGraphEmbeddingInputCount, 0);
    expect(diagnostics.modelGraphPerLayerEmbeddingInputCount, 0);
    expect(diagnostics.modelGraphPositionInputCount, 1);
    expect(diagnostics.modelGraphMaskInputCount, 1);
    expect(diagnostics.modelGraphParamInputCount, 1);
    expect(diagnostics.modelGraphLogitsOutput, isTrue);
    expect(diagnostics.modelGraphIoSummary, contains('logits=yes'));
    expect(diagnostics.modelGraphDecodeInputs, contains('tokens'));
    expect(diagnostics.modelGraphDecodeOutputs, contains('logits'));
    expect(diagnostics.modelGraphInvocationPlan, contains('kv_in=2'));
    expect(diagnostics.checks['modelCompile'], isTrue);
    expect(diagnostics.checks['modelIo'], isTrue);
    expect(diagnostics.checks['modelInvocationPlan'], isTrue);
    expect(diagnostics.checks['modelAuxiliaryInvocation'], isTrue);
    expect(diagnostics.checks['modelDecodeInvocation'], isTrue);
    expect(diagnostics.checks['adapterRunnable'], isFalse);
    expect(diagnostics.nextStep, contains('LiteRT-LM'));
  });

  test(
    'probeModel and diagnostics use FFI when channel returns null',
    () async {
      final ffiPlatform = MethodChannelAqliEdge(
        ffi: AqliEdgeFFI(
          libraryCandidates: [runtimeLibrary.absolute.path],
          includeDefaultCandidates: false,
        ),
      );
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
            calls.add(methodCall);
            return null;
          });
      const request = AqliEdgeModelProbeRequest(
        modelPath: 'memory://method-channel-ffi-probe',
      );

      final probe = await ffiPlatform.probeModel(request);
      final diagnostics = await ffiPlatform.getAdapterDiagnostics(request);

      expect(probe.ready, isTrue);
      expect(probe.code, 'AQLI_EDGE_OK');
      expect(probe.bridgeOnly, isTrue);
      expect(diagnostics.ready, isTrue);
      expect(diagnostics.code, 'AQLI_EDGE_OK');
      expect(diagnostics.adapterName, 'aqli-edge-bridge');
      expect(calls.map((call) => call.method), [
        'probeModel',
        'getAdapterDiagnostics',
      ]);
    },
    skip: canRunHostDylib
        ? false
        : 'Host Aqli Edge dylib is only packaged for local macOS FFI smoke.',
  );

  test('warmModel and releaseModelCache', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          calls.add(methodCall);
          return null;
        });

    await platform.warmModel(
      const AqliEdgeModelProbeRequest(modelPath: '/models/gemma.litertlm'),
    );
    await platform.releaseModelCache();

    expect(calls.map((call) => call.method), [
      'warmModel',
      'releaseModelCache',
    ]);
    expect(
      calls.first.arguments,
      containsPair('modelPath', '/models/gemma.litertlm'),
    );
    expect(calls.first.arguments, containsPair('format', 'litert'));
    expect(calls.first.arguments, containsPair('mode', 'text'));
  });

  test('runText', () async {
    final response = await platform.runText(
      const AqliEdgeOperationRequest(prompt: 'hello mobile'),
    );

    expect(response, 'native:hello mobile:max=null');
  });

  test('runText forwards max generated tokens', () async {
    final response = await platform.runText(
      const AqliEdgeOperationRequest(
        prompt: 'hello mobile',
        maxGeneratedTokens: 6,
      ),
    );

    expect(response, 'native:hello mobile:max=6');
  });

  test('runOperation uses operation channel method', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          calls.add(methodCall);
          final arguments = methodCall.arguments as Map<Object?, Object?>;
          if (methodCall.method == 'runOperation') {
            return 'operation:${arguments['prompt']}:mode=${arguments['mode']}';
          }
          return null;
        });

    final response = await platform.runOperation(
      const AqliEdgeOperationRequest(prompt: 'hello operation', mode: 'tts'),
    );

    expect(response, 'operation:hello operation:mode=tts');
    expect(calls.map((call) => call.method), ['runOperation']);
  });

  test('runOperation forwards mobile input path prompts', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          calls.add(methodCall);
          final arguments = methodCall.arguments as Map<Object?, Object?>;
          if (methodCall.method == 'runOperation') {
            return 'operation:${arguments['prompt']}:input=${arguments['inputPath']}';
          }
          return null;
        });

    final response = await platform.runOperation(
      const AqliEdgeOperationRequest(
        prompt: 'describe',
        mode: 'vision',
        inputPath: '/tmp/frame.png',
      ),
    );

    expect(
      response,
      'operation:image: /tmp/frame.png\nprompt: describe:input=/tmp/frame.png',
    );
    expect(calls.map((call) => call.method), ['runOperation']);
  });

  test('runOperation falls back to legacy runText channel method', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          calls.add(methodCall);
          final arguments = methodCall.arguments as Map<Object?, Object?>;
          if (methodCall.method == 'runText') {
            return 'legacy:${arguments['prompt']}:mode=${arguments['mode']}';
          }
          return null;
        });

    final response = await platform.runOperation(
      const AqliEdgeOperationRequest(prompt: 'hello fallback', mode: 'stt'),
    );

    expect(response, 'legacy:hello fallback:mode=stt');
    expect(calls.map((call) => call.method), ['runOperation', 'runText']);
  });

  test(
    'runOperation uses Dart fallback when channel and FFI are unavailable',
    () async {
      final noFfiPlatform = MethodChannelAqliEdge(
        ffi: AqliEdgeFFI(includeDefaultCandidates: false),
      );
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
            calls.add(methodCall);
            return null;
          });

      final response = await noFfiPlatform.runOperation(
        const AqliEdgeOperationRequest(prompt: 'hello no ffi'),
      );

      expect(response, 'aqli_edge Dart fallback accepted prompt (12 bytes)');
      expect(calls.map((call) => call.method), ['runOperation', 'runText']);
    },
  );
}
