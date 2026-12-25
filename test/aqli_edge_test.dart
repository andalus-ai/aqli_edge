import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge/aqli_edge_platform_interface.dart';
import 'package:aqli_edge/aqli_edge_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockAqliEdgePlatform
    with MockPlatformInterfaceMixin
    implements AqliEdgePlatform {
  MockAqliEdgePlatform({
    this.capabilityManifest,
    this.nativeInfo = const AqliEdgeNativeRuntimeInfo(
      runtime: 'aqli_edge_native',
      version: '0.1.0',
      host: 'test',
      buildProfile: 'snapshot',
      libraryPath: 'build/libaqli_edge_runtime.dylib',
      headerPath: 'native/include/aqli_edge_runtime.h',
      formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
      features: {AqliEdgeFeature.text, AqliEdgeFeature.imageSegmentation},
      compiled: true,
    ),
    this.nativeDelegates = const [
      AqliEdgeNativeDelegate(
        name: 'aqli-edge-bridge',
        kind: 'bridge',
        format: '*',
        linked: true,
        runnable: true,
        message: 'bridge smoke delegate is available',
      ),
    ],
  });

  final AqliEdgeCapabilityManifest? capabilityManifest;
  final AqliEdgeNativeRuntimeInfo nativeInfo;
  final List<AqliEdgeNativeDelegate> nativeDelegates;
  int probeModelCallCount = 0;
  int adapterDiagnosticsCallCount = 0;
  int warmModelCallCount = 0;
  int releaseModelCacheCallCount = 0;
  int runTextCallCount = 0;

  @override
  Future<String?> getPlatformVersion() => Future.value('42');

  @override
  Future<AqliEdgeCapabilityManifest> getCapabilityManifest() async {
    return capabilityManifest ??
        AqliEdgeCapabilityManifest.fromLegacyProfile(await getRuntimeProfile());
  }

  @override
  Future<AqliEdgeProfile> getRuntimeProfile() async {
    return const AqliEdgeProfile(
      formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
      features: {AqliEdgeFeature.imageSegmentation},
    );
  }

  @override
  Future<AqliEdgeNativeRuntimeInfo> getNativeRuntimeInfo() async {
    return nativeInfo;
  }

  @override
  Future<List<AqliEdgeNativeDelegate>> getNativeDelegates() async {
    return nativeDelegates;
  }

  @override
  Future<AqliEdgeModelProbe> probeModel(
    AqliEdgeModelProbeRequest request,
  ) async {
    probeModelCallCount += 1;
    return AqliEdgeModelProbe(
      ready: true,
      status: 0,
      code: 'AQLI_EDGE_OK',
      message: 'mock ready',
      modelPath: request.modelPath,
      format: request.format,
      mode: request.mode,
      requiredFeature: 'text',
      backendLinked: false,
      bridgeOnly: true,
      delegateName: 'aqli-edge-bridge',
      delegateKind: 'bridge',
      delegateLinked: true,
      delegateRunnable: true,
      delegateMessage: 'bridge smoke delegate is available',
    );
  }

  @override
  Future<AqliEdgeAdapterDiagnostics> getAdapterDiagnostics(
    AqliEdgeModelProbeRequest request,
  ) async {
    adapterDiagnosticsCallCount += 1;
    final probe = await probeModel(request);
    return AqliEdgeAdapterDiagnostics.fromProbe(
      probe,
      nextStep: 'mock adapter ready',
    );
  }

  @override
  Future<void> warmModel(AqliEdgeModelProbeRequest request) async {
    warmModelCallCount += 1;
  }

  @override
  Future<void> releaseModelCache() async {
    releaseModelCacheCallCount += 1;
  }

  @override
  Future<String> runText(AqliEdgeOperationRequest request) async {
    runTextCallCount += 1;
    return 'mock:${request.prompt}';
  }

  @override
  Future<String> runOperation(AqliEdgeOperationRequest request) {
    return runText(request);
  }

  @override
  Stream<String> runOperationStream(AqliEdgeOperationRequest request) async* {
    yield await runText(request);
  }
}

void main() {
  final AqliEdgePlatform initialPlatform = AqliEdgePlatform.instance;

  test('$MethodChannelAqliEdge is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelAqliEdge>());
  });

  test('getPlatformVersion', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;

    expect(await aqliEdgePlugin.getPlatformVersion(), '42');
  });

  test('runOperation rejects operations not runnable in native manifest', () async {
    final fakePlatform = MockAqliEdgePlatform(
      capabilityManifest: AqliEdgeCapabilityManifest.fromJsonMap({
        'schemaVersion': 1,
        'runtime': {'name': 'aqli_edge', 'version': '0.1.0', 'origin': 'test'},
        'target': {'platform': 'android', 'abis': ['arm64-v8a']},
        'formats': [
          {'id': 'litert', 'policy': 'execution-priority', 'extensions': ['.litertlm']},
        ],
        'backends': [
          {'id': 'litert', 'linked': true, 'packaged': true, 'verified': false, 'version': null, 'accelerators': []},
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
      }),
    );
    AqliEdgePlatform.instance = fakePlatform;

    await expectLater(
      AqliEdge().runOperation(const AqliEdgeTextRequest(prompt: 'blocked')),
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('not runnable'))),
    );
    expect(fakePlatform.runTextCallCount, 0);
  });

  test('getRuntimeProfile', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;

    final profile = await aqliEdgePlugin.getRuntimeProfile();

    expect(profile.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
    expect(profile.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
    expect(profile.supportsFeature(AqliEdgeFeature.imageSegmentation), isTrue);
    expect(profile.modelSidecarFiles, contains('tokenizer.json'));
  });

  test('runtime profile parses mobile model sidecars', () {
    final profile = AqliEdgeProfile.fromMap({
      'runtimeTarget': 'mobile',
      'modelFormats': ['litert'],
      'mobileFeatures': ['text'],
      'modelSidecarFiles': ['tokenizer.json', 'tokenizer_config.json'],
    });
    final fallback = AqliEdgeProfile.fromMap({
      'runtimeTarget': 'mobile',
      'modelFormats': ['litert'],
      'mobileFeatures': ['text'],
    });

    expect(profile.modelSidecarFiles, [
      'tokenizer.json',
      'tokenizer_config.json',
    ]);
    expect(fallback.modelSidecarFiles, defaultAqliEdgeModelSidecarFiles);
    expect(profile.toMap()['modelSidecarFiles'], profile.modelSidecarFiles);
  });

  test('native operation modes include speech to text aliases', () {
    expect(
      AqliEdgeNativeOperationMode.fromValue('stt'),
      AqliEdgeNativeOperationMode.speechToText,
    );
    expect(
      AqliEdgeNativeOperationMode.fromValue('speech-to-text'),
      AqliEdgeNativeOperationMode.speechToText,
    );
    expect(
      AqliEdgeNativeOperationMode.speechToText.requiredFeature,
      'speech-to-text',
    );
  });

  test('native operation requests keep text request compatibility', () {
    const operation = AqliEdgeOperationRequest(
      prompt: 'Transcribe this',
      modelPath: '/tmp/voice.onnx',
      format: AqliEdgeModelFormat.onnx,
      mode: 'stt',
      inputPath: '/tmp/audio.wav',
      voice: 'en female',
      outputPath: '/tmp/out.wav',
      maxGeneratedTokens: 8,
    );
    const legacyText = AqliEdgeTextRequest(prompt: 'hello legacy');
    final preparation =
        AqliEdgeNativeModelPreparationRequest.fromOperationRequest(operation);

    expect(legacyText, isA<AqliEdgeOperationRequest>());
    expect(operation.nativePrompt, '/tmp/audio.wav');
    expect(operation.toMap(), {
      'prompt': '/tmp/audio.wav',
      'modelPath': '/tmp/voice.onnx',
      'format': 'onnx',
      'mode': 'stt',
      'inputPath': '/tmp/audio.wav',
      'voice': 'en female',
      'outputPath': '/tmp/out.wav',
      'maxGeneratedTokens': 8,
    });
    expect(preparation.modelPath, '/tmp/voice.onnx');
    expect(preparation.format, AqliEdgeModelFormat.onnx);
    expect(preparation.mode, 'stt');
    expect(preparation.toReadinessRequest(), isA<AqliEdgeOperationRequest>());
  });

  test('native operation prompts carry input paths for mobile modes', () {
    expect(
      nativeOperationPrompt(
        mode: 'vision',
        prompt: 'Describe it',
        inputPath: '/tmp/frame.png',
      ),
      'image: /tmp/frame.png\nprompt: Describe it',
    );
    expect(
      nativeOperationPrompt(
        mode: 'vision',
        prompt: '',
        inputPath: '/tmp/frame.png',
      ),
      'image: /tmp/frame.png',
    );
    expect(
      nativeOperationPrompt(
        mode: 'speech-to-text',
        prompt: 'ignored',
        inputPath: '/tmp/audio.wav',
      ),
      '/tmp/audio.wav',
    );

    const request = AqliEdgeOperationRequest(
      prompt: 'Classify this',
      mode: 'multimodal',
      inputPath: '/tmp/frame.png',
    );
    expect(request.toMap()['inputPath'], '/tmp/frame.png');
    expect(
      request.toMap()['prompt'],
      'image: /tmp/frame.png\nprompt: Classify this',
    );
  });

  test(
    'native operation request contracts gate unsupported STT features',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
        nativeInfo: const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'test',
          buildProfile: 'snapshot',
          libraryPath: 'build/libaqli_edge_runtime.dylib',
          headerPath: 'native/include/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.onnx},
          features: {AqliEdgeFeature.text},
          onnxRuntimeLinked: true,
        ),
        nativeDelegates: const [
          AqliEdgeNativeDelegate(
            name: 'aqli-onnx-native',
            kind: 'onnx',
            format: 'onnx',
            linked: true,
            runnable: true,
            message: 'ONNX native delegate is runnable',
          ),
        ],
      );
      AqliEdgePlatform.instance = fakePlatform;

      final contract = await aqliEdgePlugin.checkNativeOperationRequestRuntime(
        const AqliEdgeTextRequest(
          prompt: '/tmp/audio.wav',
          modelPath: '/tmp/whisper.onnx',
          format: AqliEdgeModelFormat.onnx,
          mode: 'stt',
        ),
      );

      expect(contract.satisfied, isFalse);
      expect(contract.mode, AqliEdgeNativeOperationMode.speechToText);
      expect(
        contract.blockReason,
        'Feature speech-to-text is not enabled in this mobile runtime profile',
      );
      expect(
        contract.nextStep,
        'Run the mobile builder with speech-to-text enabled',
      );
      expect(
        contract.toMap()['modeContract'],
        containsPair('profileSupportsFeature', false),
      );
      expect(
        aqliEdgePlugin.requireNativeOperationRequestRuntime(
          const AqliEdgeTextRequest(
            prompt: '/tmp/audio.wav',
            modelPath: '/tmp/whisper.onnx',
            format: AqliEdgeModelFormat.onnx,
            mode: 'stt',
          ),
        ),
        throwsA(
          isA<AqliEdgeRuntimeException>().having(
            (error) => error.message,
            'message',
            contains('speech-to-text'),
          ),
        ),
      );
    },
  );

  test('native operation request contracts steer TTS to ONNX', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
        features: {AqliEdgeFeature.textToSpeech},
        litertRuntimeLinked: true,
        onnxRuntimeLinked: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
        AqliEdgeNativeDelegate(
          name: 'aqli-onnx-native',
          kind: 'onnx',
          format: 'onnx',
          linked: true,
          runnable: true,
          message: 'ONNX native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final litertContract = await aqliEdgePlugin
        .checkNativeOperationRequestRuntime(
          const AqliEdgeTextRequest(
            prompt: 'hello audio',
            modelPath: '/tmp/text-model.litertlm',
            format: AqliEdgeModelFormat.litert,
            mode: 'tts',
          ),
        );
    final onnxContract = await aqliEdgePlugin
        .checkNativeOperationRequestRuntime(
          const AqliEdgeTextRequest(
            prompt: 'hello audio',
            modelPath: '/tmp/voice.onnx',
            format: AqliEdgeModelFormat.onnx,
            mode: 'tts',
          ),
        );

    expect(litertContract.satisfied, isFalse);
    expect(
      litertContract.blockReason,
      'Switch to an ONNX TTS model for audio output',
    );
    expect(litertContract.nextStep, litertContract.blockReason);
    expect(onnxContract.satisfied, isTrue);
    expect(onnxContract.mode, AqliEdgeNativeOperationMode.textToSpeech);
    expect(
      onnxContract.toMap()['modeContract'],
      containsPair('modeRequiredFeature', 'tts'),
    );
  });

  test('requireNativeEdgeRuntime returns native bridge info', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;

    final mode = await aqliEdgePlugin.getRuntimeExecutionMode();
    final contract = await aqliEdgePlugin.checkNativeEdgeRuntime();
    final info = await aqliEdgePlugin.requireNativeEdgeRuntime();

    expect(mode, AqliEdgeRuntimeExecutionMode.nativeBridge);
    expect(contract.satisfied, isTrue);
    expect(contract.blockReason, isNull);
    expect(contract.summary, 'native bridge ready');
    expect(contract.toMap()['mode'], 'native-bridge');
    expect(info.usesNativeEdgeRuntime, isTrue);
  });

  test('requireNativeEdgeRuntime rejects hosted runtime fallback', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: '',
        headerPath: '',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text, AqliEdgeFeature.textToSpeech},
        usesAqliCli: true,
      ),
    );
    AqliEdgePlatform.instance = fakePlatform;

    expect(
      aqliEdgePlugin.requireNativeEdgeRuntime(),
      throwsA(
        isA<AqliEdgeRuntimeException>()
            .having((error) => error.message, 'message', contains('Aqli CLI'))
            .having(
              (error) => error.contract.satisfied,
              'contract satisfied',
              isFalse,
            ),
      ),
    );
  });

  test('native runtime health summarizes memory bridge capability', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;

    final health = await aqliEdgePlugin.getNativeRuntimeHealth();

    expect(health.ready, isTrue);
    expect(health.nativeBridgeReady, isTrue);
    expect(health.hasBridgeSmokeDelegate, isTrue);
    expect(health.modelLifecycleReady, isFalse);
    expect(health.nativeTextReady, isFalse);
    expect(health.summary, 'Ready: memory bridge smoke');
    expect(
      health.nextStep,
      'Run a memory bridge smoke request or package a native model delegate',
    );
    expect(health.toMap()['formats'], isA<List<Object?>>());
  });

  test('native runtime health summarizes runnable native text', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        compiled: true,
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native text generation adapter is ready',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final health = await aqliEdgePlugin.getNativeRuntimeHealth();

    expect(health.ready, isTrue);
    expect(health.modelLifecycleReady, isTrue);
    expect(health.nativeTextReady, isTrue);
    expect(health.summary, 'Ready: native text runtime');
    expect(health.nextStep, 'Probe or run the selected model');
    expect(health.blockReason, isNull);
  });

  test('native runtime health reports hosted runtime blockers', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: '',
        headerPath: '',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        usesAqliCli: true,
      ),
    );
    AqliEdgePlatform.instance = fakePlatform;

    final health = await aqliEdgePlugin.getNativeRuntimeHealth();

    expect(health.ready, isFalse);
    expect(health.nativeBridgeReady, isFalse);
    expect(health.summary, contains('blocked'));
    expect(health.blockReason, contains('Aqli CLI'));
    expect(health.nextStep, contains('Rebuild mobile runtime'));
  });

  test('native smoke test runs memory bridge end to end', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;

    final smoke = await aqliEdgePlugin.smokeNativeEdge();

    expect(smoke.passed, isTrue);
    expect(smoke.runtimeReady, isTrue);
    expect(smoke.modelReady, isTrue);
    expect(smoke.runReady, isTrue);
    expect(smoke.summary, 'Passed: native runtime, model readiness, and run');
    expect(smoke.nextStep, 'Native smoke passed');
    expect(smoke.readiness?.isBridgeSmoke, isTrue);
    expect(smoke.run?.rawText, 'mock:aqli edge smoke');
    expect(smoke.toMap()['passed'], isTrue);
    expect(
      smoke.toMap()['request'],
      containsPair('modelPath', 'memory://example-model'),
    );
    expect(fakePlatform.probeModelCallCount, 0);
    expect(fakePlatform.runTextCallCount, 1);
  });

  test('native smoke test probes and runs file-backed models', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final smoke = await aqliEdgePlugin.smokeNativeEdge(
      request: const AqliEdgeTextRequest(
        prompt: 'hello model smoke',
        modelPath: '/tmp/model.litertlm',
      ),
    );

    expect(smoke.passed, isTrue);
    expect(smoke.readiness?.requiresModelReadinessCheck, isTrue);
    expect(smoke.readiness?.probe?.modelPath, '/tmp/model.litertlm');
    expect(smoke.run?.displayText, 'mock:hello model smoke');
    expect(smoke.toMap()['readiness'], isA<Map<String, Object?>>());
    expect(smoke.toMap()['run'], isA<Map<String, Object?>>());
    expect(fakePlatform.probeModelCallCount, 1);
    expect(fakePlatform.runTextCallCount, 1);
  });

  test('native smoke test reports blocked runtimes without running', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: '',
        headerPath: '',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        usesAqliCli: true,
      ),
    );
    AqliEdgePlatform.instance = fakePlatform;

    final smoke = await aqliEdgePlugin.smokeNativeEdge();

    expect(smoke.passed, isFalse);
    expect(smoke.runtimeReady, isFalse);
    expect(smoke.runReady, isFalse);
    expect(smoke.error, isNull);
    expect(smoke.readiness?.blockReason, contains('Aqli CLI'));
    expect(smoke.summary, contains('Runtime is using the Aqli CLI'));
    expect(smoke.nextStep, contains('Rebuild mobile runtime'));
    expect(smoke.toMap()['error'], isNull);
    expect(fakePlatform.probeModelCallCount, 0);
    expect(fakePlatform.runTextCallCount, 0);
  });

  test('guarded runText methods require native bridge runtime', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;
    final requestContract = await aqliEdgePlugin
        .checkNativeOperationRequestRuntime(
          const AqliEdgeTextRequest(prompt: 'hello guarded edge'),
        );

    final response = await aqliEdgePlugin.runTextOnNativeEdge(
      const AqliEdgeTextRequest(prompt: 'hello guarded edge'),
    );
    final result = await aqliEdgePlugin.runTextResultOnNativeEdge(
      const AqliEdgeTextRequest(prompt: 'hello guarded result'),
    );

    expect(requestContract.satisfied, isTrue);
    expect(requestContract.isBridgeSmoke, isTrue);
    expect(requestContract.requiresModelReadinessCheck, isFalse);
    expect(requestContract.summary, 'native bridge smoke request ready');
    expect(response, 'mock:hello guarded edge');
    expect(result.displayText, 'mock:hello guarded result');
    expect(fakePlatform.runTextCallCount, 2);
  });

  test(
    'native model readiness skips probes for memory bridge requests',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
      AqliEdgePlatform.instance = fakePlatform;

      final readiness = await aqliEdgePlugin.checkNativeModelReadiness(
        const AqliEdgeTextRequest(prompt: 'hello memory model'),
      );
      final required = await aqliEdgePlugin.requireNativeModelReadiness(
        const AqliEdgeTextRequest(prompt: 'hello memory model'),
      );

      expect(readiness.ready, isTrue);
      expect(readiness.isBridgeSmoke, isTrue);
      expect(readiness.summary, 'Ready: memory bridge smoke model');
      expect(required.ready, isTrue);
      expect(fakePlatform.probeModelCallCount, 0);
    },
  );

  test(
    'native model preparation skips lifecycle for memory bridge requests',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
      AqliEdgePlatform.instance = fakePlatform;

      final preparation = await aqliEdgePlugin.prepareModelOnNativeEdge(
        const AqliEdgeTextRequest(prompt: 'hello memory preparation'),
      );

      expect(preparation.ready, isTrue);
      expect(preparation.probe, isNull);
      expect(preparation.diagnostics, isNull);
      expect(preparation.warmed, isFalse);
      expect(
        preparation.warmSkippedReason,
        'memory bridge smoke model does not need warming',
      );
      expect(fakePlatform.probeModelCallCount, 0);
      expect(fakePlatform.adapterDiagnosticsCallCount, 0);
      expect(fakePlatform.warmModelCallCount, 0);
    },
  );

  test(
    'native model preparation exposes actionable blocked next steps',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
        nativeInfo: const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'test',
          buildProfile: 'snapshot',
          libraryPath: 'build/libaqli_edge_runtime.dylib',
          headerPath: 'native/include/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
          litertRuntimeLinked: true,
          litertTextGenerationRunnable: true,
          invalidNativeLibraries: [
            AqliEdgeInvalidNativeLibrary(
              label: 'LiteRT',
              path: '/tmp/libtensorflowlite_c.dylib',
              kind: 'HTML document text',
            ),
          ],
        ),
        nativeDelegates: const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: true,
            message: 'LiteRT native delegate is runnable',
          ),
        ],
      );
      AqliEdgePlatform.instance = fakePlatform;

      final preparation = await aqliEdgePlugin.prepareModelPathOnNativeEdge(
        modelPath: '/tmp/model.litertlm',
      );

      expect(preparation.ready, isFalse);
      expect(preparation.readiness.summary, contains('invalid LiteRT'));
      expect(
        preparation.nextStep,
        contains('rerun ./scripts/run-build-mobile.sh'),
      );
      expect(
        preparation.warmSkippedReason,
        contains('rerun ./scripts/run-build-mobile.sh'),
      );
      expect(
        preparation.actionableWarmSkippedReason,
        contains('rerun ./scripts/run-build-mobile.sh'),
      );
      expect(preparation.toMap()['nextStep'], preparation.nextStep);
      expect(
        preparation.toMap()['actionableWarmSkippedReason'],
        preparation.actionableWarmSkippedReason,
      );
      final legacyPreparation = AqliEdgeNativeModelPreparation(
        readiness: preparation.readiness,
        warmSkippedReason: 'model lifecycle unavailable',
      );
      expect(
        legacyPreparation.actionableWarmSkippedReason,
        contains('rerun ./scripts/run-build-mobile.sh'),
      );
      expect(fakePlatform.probeModelCallCount, 0);
      expect(fakePlatform.adapterDiagnosticsCallCount, 0);
      expect(fakePlatform.warmModelCallCount, 0);
    },
  );

  test('native model readiness probes file-backed requests', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final readiness = await aqliEdgePlugin.checkNativeModelReadiness(
      const AqliEdgeTextRequest(
        prompt: 'hello file model',
        modelPath: '/tmp/model.litertlm',
      ),
    );

    expect(readiness.ready, isTrue);
    expect(readiness.probe?.modelPath, '/tmp/model.litertlm');
    expect(fakePlatform.probeModelCallCount, 1);
  });

  test('native model preparation does not require text prompts', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final pathPreparation = await aqliEdgePlugin.prepareModelPathOnNativeEdge(
      modelPath: '/tmp/path-only.litertlm',
      collectDiagnostics: false,
      warmWhenReady: false,
    );
    final emptyPromptPreparation = await aqliEdgePlugin
        .prepareModelOnNativeEdge(
          const AqliEdgeTextRequest(
            prompt: '',
            modelPath: '/tmp/empty-prompt.litertlm',
          ),
          collectDiagnostics: false,
          warmWhenReady: false,
        );

    expect(pathPreparation.ready, isTrue);
    expect(pathPreparation.readiness.blockReason, isNull);
    expect(
      pathPreparation.readiness.requestContract.request.prompt,
      'aqli native model preparation',
    );
    expect(pathPreparation.toMap()['warmSkippedReason'], 'warming disabled');
    expect(emptyPromptPreparation.ready, isTrue);
    expect(emptyPromptPreparation.readiness.blockReason, isNull);
    expect(fakePlatform.probeModelCallCount, 2);
    expect(fakePlatform.adapterDiagnosticsCallCount, 0);
    expect(fakePlatform.warmModelCallCount, 0);
  });

  test('native model preparation detects format from model path', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
        features: {AqliEdgeFeature.text},
        onnxRuntimeLinked: true,
        onnxTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-onnx-native',
          kind: 'onnx',
          format: 'onnx',
          linked: true,
          runnable: true,
          message: 'ONNX native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final preparation = await aqliEdgePlugin.prepareModelPathOnNativeEdge(
      modelPath: '/tmp/moss.onnx',
      collectDiagnostics: false,
      warmWhenReady: false,
    );
    final explicit = AqliEdgeNativeModelPreparationRequest.fromPath(
      modelPath: '/tmp/mobile_actions.task',
    );

    expect(preparation.ready, isTrue);
    expect(preparation.readiness.format, AqliEdgeModelFormat.onnx);
    expect(preparation.probe?.format, AqliEdgeModelFormat.onnx);
    expect(
      preparation.readiness.requestContract.request.format,
      AqliEdgeModelFormat.onnx,
    );
    expect(explicit.format, AqliEdgeModelFormat.litert);
    expect(fakePlatform.probeModelCallCount, 1);
    expect(fakePlatform.adapterDiagnosticsCallCount, 0);
    expect(fakePlatform.warmModelCallCount, 0);
  });

  test(
    'native model preparation checks diagnostics and warms ready models',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
        nativeInfo: const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'test',
          buildProfile: 'snapshot',
          libraryPath: 'build/libaqli_edge_runtime.dylib',
          headerPath: 'native/include/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
          litertRuntimeLinked: true,
          litertTextGenerationRunnable: true,
        ),
        nativeDelegates: const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: true,
            message: 'LiteRT native delegate is runnable',
          ),
        ],
      );
      AqliEdgePlatform.instance = fakePlatform;

      final preparation = await aqliEdgePlugin.prepareModelOnNativeEdge(
        const AqliEdgeTextRequest(
          prompt: 'hello prepared model',
          modelPath: '/tmp/model.litertlm',
        ),
      );

      expect(preparation.ready, isTrue);
      expect(preparation.probe?.modelPath, '/tmp/model.litertlm');
      expect(preparation.hasDiagnostics, isTrue);
      expect(preparation.diagnostics?.nextStep, 'Run the selected model');
      expect(preparation.warmed, isTrue);
      expect(preparation.warmSkippedReason, isNull);
      expect(preparation.toMap()['readiness'], isA<Map<String, Object?>>());
      expect(preparation.toMap()['diagnostics'], isA<Map<String, Object>>());
      expect(fakePlatform.probeModelCallCount, 1);
      expect(fakePlatform.adapterDiagnosticsCallCount, 0);
      expect(fakePlatform.warmModelCallCount, 1);
    },
  );

  test(
    'native model readiness uses supplied probes without rechecking',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
        nativeInfo: const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'test',
          buildProfile: 'snapshot',
          libraryPath: 'build/libaqli_edge_runtime.dylib',
          headerPath: 'native/include/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
          litertRuntimeLinked: true,
          litertTextGenerationRunnable: false,
        ),
        nativeDelegates: const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: false,
            message: 'LiteRT native delegate can inspect models',
          ),
        ],
      );
      AqliEdgePlatform.instance = fakePlatform;

      final readiness = await aqliEdgePlugin.checkNativeModelReadiness(
        const AqliEdgeTextRequest(
          prompt: 'hello preview model',
          modelPath: '/tmp/mobile_actions.litertlm',
        ),
        probe: const AqliEdgeModelProbe(
          ready: false,
          status: 4,
          code: 'AQLI_EDGE_BACKEND_NOT_LINKED',
          message: 'full text adapter is not runnable yet',
          modelPath: '/tmp/mobile_actions.litertlm',
          format: AqliEdgeModelFormat.litert,
          mode: 'text',
          requiredFeature: 'text',
          backendLinked: true,
          bridgeOnly: false,
          delegateName: 'aqli-litert-native',
          delegateKind: 'litert',
          delegateLinked: true,
          delegateRunnable: false,
          delegateMessage: 'preview decode is available',
          modelContainer: 'litertlm',
          modelGraphLayout: 'raw-self-contained',
          modelGraphDecodeInvoked: 3,
          modelGraphDecodeLogitsBytes: 1024,
          modelGraphDecodeGreedyTokenId: 42,
        ),
      );

      expect(readiness.ready, isTrue);
      expect(readiness.canRunLiteRtNativePreview, isTrue);
      expect(fakePlatform.probeModelCallCount, 0);
    },
  );

  test(
    'native model readiness does not probe blocked hosted runtimes',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
        nativeInfo: const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'test',
          buildProfile: 'snapshot',
          libraryPath: '',
          headerPath: '',
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
          usesAqliCli: true,
        ),
      );
      AqliEdgePlatform.instance = fakePlatform;

      final readiness = await aqliEdgePlugin.checkNativeModelReadiness(
        const AqliEdgeTextRequest(
          prompt: 'hello hosted fallback',
          modelPath: '/tmp/model.litertlm',
        ),
      );

      expect(readiness.ready, isFalse);
      expect(readiness.blockReason, contains('Aqli CLI'));
      expect(fakePlatform.probeModelCallCount, 0);
    },
  );

  test('require native model readiness rejects failed probes', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    expect(
      aqliEdgePlugin.requireNativeModelReadiness(
        const AqliEdgeTextRequest(
          prompt: 'hello failed model',
          modelPath: '/tmp/broken.litertlm',
        ),
        probe: const AqliEdgeModelProbe(
          ready: false,
          status: 4,
          code: 'AQLI_EDGE_MODEL_NOT_LOADABLE',
          message: 'model graph could not be loaded',
          modelPath: '/tmp/broken.litertlm',
          format: AqliEdgeModelFormat.litert,
          mode: 'text',
          requiredFeature: 'text',
          backendLinked: true,
          bridgeOnly: false,
          delegateName: 'aqli-litert-native',
          delegateKind: 'litert',
          delegateLinked: true,
          delegateRunnable: true,
          delegateMessage: 'LiteRT native delegate is runnable',
        ),
      ),
      throwsA(
        isA<AqliEdgeRuntimeException>().having(
          (error) => error.message,
          'message',
          contains('AQLI_EDGE_MODEL_NOT_LOADABLE'),
        ),
      ),
    );
    expect(fakePlatform.probeModelCallCount, 0);
  });

  test('native run path probes file-backed models before execution', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final response = await aqliEdgePlugin.runOperationOnNativeEdge(
      const AqliEdgeTextRequest(
        prompt: 'hello checked run',
        modelPath: '/tmp/model.litertlm',
      ),
    );

    expect(response, 'mock:hello checked run');
    expect(fakePlatform.probeModelCallCount, 1);
    expect(fakePlatform.runTextCallCount, 1);
  });

  test(
    'native run path reuses supplied readiness without rechecking',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
        nativeInfo: const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'test',
          buildProfile: 'snapshot',
          libraryPath: 'build/libaqli_edge_runtime.dylib',
          headerPath: 'native/include/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
          litertRuntimeLinked: true,
          litertTextGenerationRunnable: true,
        ),
        nativeDelegates: const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: true,
            message: 'LiteRT native delegate is runnable',
          ),
        ],
      );
      AqliEdgePlatform.instance = fakePlatform;
      const request = AqliEdgeTextRequest(
        prompt: 'hello supplied readiness',
        modelPath: '/tmp/model.litertlm',
      );

      final readiness = await aqliEdgePlugin.checkNativeModelReadiness(request);
      final result = await aqliEdgePlugin.runOperationResultOnNativeEdge(
        request,
        readiness: readiness,
      );

      expect(result.displayText, 'mock:hello supplied readiness');
      expect(fakePlatform.probeModelCallCount, 1);
      expect(fakePlatform.runTextCallCount, 1);
    },
  );

  test(
    'native detailed operation run result exposes text and readiness',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
        nativeInfo: const AqliEdgeNativeRuntimeInfo(
          runtime: 'aqli_edge_native',
          version: '0.1.0',
          host: 'test',
          buildProfile: 'snapshot',
          libraryPath: 'build/libaqli_edge_runtime.dylib',
          headerPath: 'native/include/aqli_edge_runtime.h',
          formats: {AqliEdgeModelFormat.litert},
          features: {AqliEdgeFeature.text},
          litertRuntimeLinked: true,
          litertTextGenerationRunnable: true,
        ),
        nativeDelegates: const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: true,
            message: 'LiteRT native delegate is runnable',
          ),
        ],
      );
      AqliEdgePlatform.instance = fakePlatform;

      final request = const AqliEdgeTextRequest(
        prompt: 'hello detailed run',
        modelPath: '/tmp/model.litertlm',
      );
      final run = await aqliEdgePlugin
          .runOperationResultWithReadinessOnNativeEdge(request);

      expect(run.rawText, 'mock:hello detailed run');
      expect(run.displayText, 'mock:hello detailed run');
      expect(run.result.displayText, 'mock:hello detailed run');
      expect(run.readiness.ready, isTrue);
      expect(run.readiness.probe?.modelPath, '/tmp/model.litertlm');
      expect(run.toMap()['result'], isA<Map<String, Object>>());
      expect(run.toMap()['readiness'], isA<Map<String, Object?>>());
      expect(fakePlatform.probeModelCallCount, 1);
      expect(fakePlatform.runTextCallCount, 1);
    },
  );

  test('legacy detailed text run delegates to operation run result', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    // ignore: deprecated_member_use_from_same_package
    final run = await aqliEdgePlugin.runTextResultWithReadinessOnNativeEdge(
      const AqliEdgeTextRequest(
        prompt: 'hello legacy detailed run',
        modelPath: '/tmp/model.litertlm',
      ),
    );

    expect(run, isA<AqliEdgeNativeRunResult>());
    expect(run.rawText, 'mock:hello legacy detailed run');
    expect(run.readiness.ready, isTrue);
    expect(fakePlatform.probeModelCallCount, 1);
    expect(fakePlatform.runTextCallCount, 1);
  });

  test('native run path rejects failed supplied probes before execution', () {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    expect(
      aqliEdgePlugin.runOperationOnNativeEdge(
        const AqliEdgeTextRequest(
          prompt: 'hello failed run',
          modelPath: '/tmp/broken.litertlm',
        ),
        probe: const AqliEdgeModelProbe(
          ready: false,
          status: 4,
          code: 'AQLI_EDGE_MODEL_NOT_LOADABLE',
          message: 'model graph could not be loaded',
          modelPath: '/tmp/broken.litertlm',
          format: AqliEdgeModelFormat.litert,
          mode: 'text',
          requiredFeature: 'text',
          backendLinked: true,
          bridgeOnly: false,
          delegateName: 'aqli-litert-native',
          delegateKind: 'litert',
          delegateLinked: true,
          delegateRunnable: true,
          delegateMessage: 'LiteRT native delegate is runnable',
        ),
      ),
      throwsA(
        isA<AqliEdgeRuntimeException>().having(
          (error) => error.message,
          'message',
          contains('AQLI_EDGE_MODEL_NOT_LOADABLE'),
        ),
      ),
    );
    expect(fakePlatform.probeModelCallCount, 0);
    expect(fakePlatform.runTextCallCount, 0);
  });

  test('native run path rejects mismatched supplied readiness', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;
    final readiness = await aqliEdgePlugin.checkNativeModelReadiness(
      const AqliEdgeTextRequest(
        prompt: 'hello first model',
        modelPath: '/tmp/first.litertlm',
      ),
    );

    expect(
      aqliEdgePlugin.runOperationOnNativeEdge(
        const AqliEdgeTextRequest(
          prompt: 'hello second model',
          modelPath: '/tmp/second.litertlm',
        ),
        readiness: readiness,
      ),
      throwsA(
        isA<AqliEdgeRuntimeException>().having(
          (error) => error.message,
          'message',
          contains('does not match'),
        ),
      ),
    );
    expect(fakePlatform.probeModelCallCount, 1);
    expect(fakePlatform.runTextCallCount, 0);
  });

  test('guarded lifecycle methods require native bridge runtime', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;
    const request = AqliEdgeModelProbeRequest(
      modelPath: 'memory://guarded-model',
    );

    final probe = await aqliEdgePlugin.probeModelOnNativeEdge(request);
    final diagnostics = await aqliEdgePlugin.getAdapterDiagnosticsOnNativeEdge(
      request,
    );
    await aqliEdgePlugin.warmModelOnNativeEdge(request);
    await aqliEdgePlugin.releaseModelCacheOnNativeEdge();

    expect(probe.ready, isTrue);
    expect(diagnostics.ready, isTrue);
    expect(fakePlatform.probeModelCallCount, 2);
    expect(fakePlatform.adapterDiagnosticsCallCount, 1);
    expect(fakePlatform.warmModelCallCount, 1);
    expect(fakePlatform.releaseModelCacheCallCount, 1);
  });

  test('checks and requires native format runtime', () async {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text, AqliEdgeFeature.textToSpeech},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: true,
      ),
      nativeDelegates: const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    AqliEdgePlatform.instance = fakePlatform;

    final contract = await aqliEdgePlugin.checkNativeFormatRuntime(
      AqliEdgeModelFormat.litert,
    );
    final requiredContract = await aqliEdgePlugin.requireNativeFormatRuntime(
      AqliEdgeModelFormat.litert,
    );
    final textModeContract = await aqliEdgePlugin.checkNativeModeRuntime(
      AqliEdgeModelFormat.litert,
      'text',
    );
    final ttsModeContract = await aqliEdgePlugin.checkNativeModeRuntime(
      AqliEdgeModelFormat.litert,
      'tts',
    );

    expect(contract.satisfied, isTrue);
    expect(contract.delegateName, 'aqli-litert-native');
    expect(contract.toMap()['format'], 'litert');
    expect(requiredContract.satisfied, isTrue);
    expect(textModeContract.satisfied, isTrue);
    expect(textModeContract.toMap()['mode'], 'text');
    expect(ttsModeContract.satisfied, isFalse);
    expect(ttsModeContract.blockReason, contains('ONNX TTS'));
    expect(
      aqliEdgePlugin.requireNativeModeRuntime(
        AqliEdgeModelFormat.litert,
        AqliEdgeNativeOperationMode.textToSpeech,
      ),
      throwsA(isA<AqliEdgeRuntimeException>()),
    );
  });

  test('requires native format runtime rejects missing delegate', () {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;

    expect(
      aqliEdgePlugin.requireNativeFormatRuntime(AqliEdgeModelFormat.litert),
      throwsA(
        isA<AqliEdgeRuntimeException>().having(
          (error) => error.message,
          'message',
          contains('LiteRT native delegate'),
        ),
      ),
    );
  });

  test('guarded runText methods do not execute hosted runtime fallback', () {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: '',
        headerPath: '',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        usesAqliJvmRuntime: true,
      ),
    );
    AqliEdgePlatform.instance = fakePlatform;

    expect(
      aqliEdgePlugin.runTextOnNativeEdge(
        const AqliEdgeTextRequest(prompt: 'should not run'),
      ),
      throwsA(isA<AqliEdgeRuntimeException>()),
    );
    expect(fakePlatform.runTextCallCount, 0);
  });

  test('guarded runText methods reject file-backed missing delegate', () {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
    AqliEdgePlatform.instance = fakePlatform;

    expect(
      aqliEdgePlugin.runTextOnNativeEdge(
        const AqliEdgeTextRequest(
          prompt: 'should not run',
          modelPath: '/tmp/model.litertlm',
        ),
      ),
      throwsA(
        isA<AqliEdgeRuntimeException>().having(
          (error) => error.message,
          'message',
          contains('LiteRT native delegate'),
        ),
      ),
    );
    expect(fakePlatform.runTextCallCount, 0);
  });

  test('runtime info creates native operation request contracts', () {
    final info = const AqliEdgeNativeRuntimeInfo(
      runtime: 'aqli_edge_native',
      version: '0.1.0',
      host: 'test',
      buildProfile: 'snapshot',
      libraryPath: 'build/libaqli_edge_runtime.dylib',
      headerPath: 'native/include/aqli_edge_runtime.h',
      formats: {AqliEdgeModelFormat.litert},
      features: {AqliEdgeFeature.text},
      litertRuntimeLinked: true,
      litertTextGenerationRunnable: true,
    );
    final contract = info.operationRequestContractFor(
      const AqliEdgeTextRequest(
        prompt: 'hello file-backed model',
        modelPath: '/tmp/model.litertlm',
      ),
      const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );

    expect(contract.satisfied, isTrue);
    expect(contract.isBridgeSmoke, isFalse);
    expect(contract.requiresModelReadinessCheck, isTrue);
    expect(contract.toMap()['requiresModelReadinessCheck'], isTrue);
  });

  test(
    'legacy text request contract APIs delegate to operation contracts',
    () async {
      const request = AqliEdgeTextRequest(prompt: 'hello legacy bridge');
      const delegates = [
        AqliEdgeNativeDelegate(
          name: 'aqli-edge-bridge',
          kind: 'bridge',
          format: '*',
          linked: true,
          runnable: true,
          message: 'bridge smoke delegate is available',
        ),
      ];
      final info = const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        compiled: true,
      );
      final modeContract = info.modeContractFor(
        AqliEdgeModelFormat.litert,
        'text',
        delegates,
      );
      final preferredInfoContract = info.operationRequestContractFor(
        request,
        delegates,
      );
      final preferredModeContract = modeContract.operationRequestContractFor(
        request,
      );
      // ignore: deprecated_member_use_from_same_package
      final legacyInfoContract = info.textRequestContractFor(
        request,
        delegates,
      );
      // ignore: deprecated_member_use_from_same_package
      final legacyModeContract = modeContract.textRequestContractFor(request);

      expect(legacyInfoContract.toMap(), preferredInfoContract.toMap());
      expect(legacyModeContract.toMap(), preferredModeContract.toMap());

      AqliEdgePlatform.instance = MockAqliEdgePlatform(nativeInfo: info);
      final aqliEdgePlugin = AqliEdge();
      final preferredRuntimeContract = await aqliEdgePlugin
          .checkNativeOperationRequestRuntime(request);
      // ignore: deprecated_member_use_from_same_package
      final legacyRuntimeContract = await aqliEdgePlugin
          .checkNativeTextRequestRuntime(request);
      // ignore: deprecated_member_use_from_same_package
      final legacyRequiredContract = await aqliEdgePlugin
          .requireNativeTextRequestRuntime(request);

      expect(legacyRuntimeContract.toMap(), preferredRuntimeContract.toMap());
      expect(legacyRequiredContract.toMap(), preferredRuntimeContract.toMap());
    },
  );

  test('operation request readiness accepts LiteRT native preview probes', () {
    final info = const AqliEdgeNativeRuntimeInfo(
      runtime: 'aqli_edge_native',
      version: '0.1.0',
      host: 'test',
      buildProfile: 'snapshot',
      libraryPath: 'build/libaqli_edge_runtime.dylib',
      headerPath: 'native/include/aqli_edge_runtime.h',
      formats: {AqliEdgeModelFormat.litert},
      features: {AqliEdgeFeature.text},
      litertRuntimeLinked: true,
      litertTextGenerationRunnable: false,
    );
    final requestContract = info.operationRequestContractFor(
      const AqliEdgeTextRequest(
        prompt: 'hello preview model',
        modelPath: '/tmp/mobile_actions.litertlm',
      ),
      const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: false,
          message: 'LiteRT native delegate can probe preview decode',
        ),
      ],
    );
    final readiness = requestContract.readinessWithProbe(
      const AqliEdgeModelProbe(
        ready: false,
        status: 4,
        code: 'AQLI_EDGE_BACKEND_NOT_LINKED',
        message: 'full text adapter is not runnable yet',
        modelPath: '/tmp/mobile_actions.litertlm',
        format: AqliEdgeModelFormat.litert,
        mode: 'text',
        requiredFeature: 'text',
        backendLinked: true,
        bridgeOnly: false,
        delegateName: 'aqli-litert-native',
        delegateKind: 'litert',
        delegateLinked: true,
        delegateRunnable: false,
        delegateMessage: 'preview decode is available',
        modelContainer: 'litertlm',
        modelGraphLayout: 'raw-self-contained',
        modelGraphDecodeInvoked: 3,
        modelGraphDecodeLogitsBytes: 1024,
        modelGraphDecodeGreedyTokenId: 42,
      ),
    );

    expect(requestContract.satisfied, isTrue);
    expect(readiness.ready, isTrue);
    expect(readiness.canRunLiteRtNativePreview, isTrue);
    expect(readiness.blockReason, isNull);
    expect(readiness.summary, 'Ready: LiteRT native preview decode');
    expect(readiness.toMap()['canRunLiteRtNativePreview'], isTrue);
  });

  test('operation request readiness reports failed model probes', () {
    final info = const AqliEdgeNativeRuntimeInfo(
      runtime: 'aqli_edge_native',
      version: '0.1.0',
      host: 'test',
      buildProfile: 'snapshot',
      libraryPath: 'build/libaqli_edge_runtime.dylib',
      headerPath: 'native/include/aqli_edge_runtime.h',
      formats: {AqliEdgeModelFormat.litert},
      features: {AqliEdgeFeature.text},
      litertRuntimeLinked: true,
      litertTextGenerationRunnable: true,
    );
    final requestContract = info.operationRequestContractFor(
      const AqliEdgeTextRequest(
        prompt: 'hello failed model',
        modelPath: '/tmp/broken.litertlm',
      ),
      const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: true,
          message: 'LiteRT native delegate is runnable',
        ),
      ],
    );
    final readiness = requestContract.readinessWithProbe(
      const AqliEdgeModelProbe(
        ready: false,
        status: 4,
        code: 'AQLI_EDGE_MODEL_NOT_LOADABLE',
        message: 'model graph could not be loaded',
        modelPath: '/tmp/broken.litertlm',
        format: AqliEdgeModelFormat.litert,
        mode: 'text',
        requiredFeature: 'text',
        backendLinked: true,
        bridgeOnly: false,
        delegateName: 'aqli-litert-native',
        delegateKind: 'litert',
        delegateLinked: true,
        delegateRunnable: true,
        delegateMessage: 'LiteRT native delegate is runnable',
      ),
    );

    expect(readiness.ready, isFalse);
    expect(readiness.canRunLiteRtNativePreview, isFalse);
    expect(
      readiness.blockReason,
      'Model check failed: AQLI_EDGE_MODEL_NOT_LOADABLE',
    );
    expect(
      readiness.failureMessage,
      'AQLI_EDGE_MODEL_NOT_LOADABLE: model graph could not be loaded',
    );
  });

  test('operation request readiness prefers model inspection detail', () {
    final info = const AqliEdgeNativeRuntimeInfo(
      runtime: 'aqli_edge_native',
      version: '0.1.0',
      host: 'test',
      buildProfile: 'snapshot',
      libraryPath: 'build/libaqli_edge_runtime.dylib',
      headerPath: 'native/include/aqli_edge_runtime.h',
      formats: {AqliEdgeModelFormat.litert},
      features: {AqliEdgeFeature.text},
      litertRuntimeLinked: true,
      litertTextGenerationRunnable: false,
    );
    final requestContract = info.operationRequestContractFor(
      const AqliEdgeTextRequest(
        prompt: 'hello inaccessible model',
        modelPath: '/tmp/inaccessible.litertlm',
      ),
      const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: false,
          message: 'LiteRT native library is packaged',
        ),
      ],
    );
    const probe = AqliEdgeModelProbe(
      ready: false,
      status: 6,
      code: 'AQLI_EDGE_DELEGATE_NOT_READY',
      message: 'LiteRT native library is packaged',
      modelPath: '/tmp/inaccessible.litertlm',
      format: AqliEdgeModelFormat.litert,
      mode: 'text',
      requiredFeature: 'text',
      backendLinked: true,
      bridgeOnly: false,
      delegateName: 'aqli-litert-native',
      delegateKind: 'litert',
      delegateLinked: true,
      delegateRunnable: false,
      delegateMessage: 'LiteRT native library is packaged',
      modelFileChecked: true,
      modelFileReadable: true,
      modelContainer: 'litertlm',
      modelRecognized: true,
      modelInspection: 'LiteRT-LM container scan failed: open failed',
    );
    final readiness = requestContract.readinessWithProbe(probe);

    expect(probe.actionableMessage, contains('container scan failed'));
    expect(
      probe.toMap()['actionableMessage'],
      contains('container scan failed'),
    );
    expect(
      readiness.failureMessage,
      contains('LiteRT-LM container scan failed'),
    );
  });

  test(
    'operation request readiness asks for a probe when adapter is not runnable',
    () {
      final info = const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: 'build/libaqli_edge_runtime.dylib',
        headerPath: 'native/include/aqli_edge_runtime.h',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        litertRuntimeLinked: true,
        litertTextGenerationRunnable: false,
      );
      final requestContract = info.operationRequestContractFor(
        const AqliEdgeTextRequest(
          prompt: 'hello unchecked model',
          modelPath: '/tmp/mobile_actions.litertlm',
        ),
        const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: false,
            message: 'LiteRT native delegate can inspect models',
          ),
        ],
      );
      final readiness = requestContract.readinessWithProbe(null);

      expect(readiness.ready, isFalse);
      expect(
        readiness.blockReason,
        'Check model first; LiteRT adapter is linked but not runnable yet',
      );
    },
  );

  test('guarded lifecycle methods do not execute hosted runtime fallback', () {
    AqliEdge aqliEdgePlugin = AqliEdge();
    MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform(
      nativeInfo: const AqliEdgeNativeRuntimeInfo(
        runtime: 'aqli_edge_native',
        version: '0.1.0',
        host: 'test',
        buildProfile: 'snapshot',
        libraryPath: '',
        headerPath: '',
        formats: {AqliEdgeModelFormat.litert},
        features: {AqliEdgeFeature.text},
        usesAqliCli: true,
      ),
    );
    AqliEdgePlatform.instance = fakePlatform;
    const request = AqliEdgeModelProbeRequest(
      modelPath: 'memory://should-not-run',
    );

    expect(
      aqliEdgePlugin.probeModelOnNativeEdge(request),
      throwsA(isA<AqliEdgeRuntimeException>()),
    );
    expect(
      aqliEdgePlugin.warmModelOnNativeEdge(request),
      throwsA(isA<AqliEdgeRuntimeException>()),
    );
    expect(
      aqliEdgePlugin.getAdapterDiagnosticsOnNativeEdge(request),
      throwsA(isA<AqliEdgeRuntimeException>()),
    );
    expect(
      aqliEdgePlugin.releaseModelCacheOnNativeEdge(),
      throwsA(isA<AqliEdgeRuntimeException>()),
    );
    expect(fakePlatform.probeModelCallCount, 0);
    expect(fakePlatform.adapterDiagnosticsCallCount, 0);
    expect(fakePlatform.warmModelCallCount, 0);
    expect(fakePlatform.releaseModelCacheCallCount, 0);
  });

  test('detects model format from path', () {
    expect(
      AqliEdgeModelFormat.fromPath('/models/mobile_actions.litertlm'),
      AqliEdgeModelFormat.litert,
    );
    expect(
      AqliEdgeModelFormat.fromPath('/models/moss.onnx'),
      AqliEdgeModelFormat.onnx,
    );
    expect(AqliEdgeModelFormat.fromPath('/models/config.json'), isNull);
  });

  test('parses native runtime packaging diagnostics', () {
    final info = AqliEdgeNativeRuntimeInfo.fromMap({
      'runtime': 'aqli_edge_native',
      'version': '0.1.0',
      'host': 'darwin-arm64',
      'buildProfile': 'snapshot',
      'modelFormats': ['litert', 'onnx'],
      'mobileFeatures': ['text', 'tts'],
      'runtimeOrigin': 'aqli-builder-native-c',
      'runtimeIntegration': 'flutter-method-channel-ffi-native-c',
      'aqliRelationship': 'generated-by-aqli-builder',
      'usesAqliCli': false,
      'usesAqliJvmRuntime': false,
      'compiled': 'true',
      'runtimeExportsVerified': 'true',
      'runtimeExportSymbolCount': '18',
      'macosDeploymentTarget': '14.0',
      'litertRuntimeLinked': 'yes',
      'litertTextGenerationRunnable': false,
      'onnxRuntimeLinked': true,
      'onnxTextGenerationRunnable': '1',
      'androidBridgeRuntimePackaged': true,
      'androidRuntimeExportsVerified': true,
      'androidRuntimeExportLibraryCount': '1',
      'androidAbis': ['arm64-v8a'],
      'androidPlatform': 'android-24',
      'androidNdkToolchainFile':
          '/opt/android-ndk/build/cmake/android.toolchain.cmake',
      'androidLiteRtRuntimePackaged': true,
      'androidOnnxRuntimePackaged': false,
      'androidBridgeRuntimeError': '',
      'modelSidecarFiles': [
        'tokenizer.json',
        'tokenizer_config.json',
        'config.json',
      ],
      'ffiModelCache': {
        'hasOpenModel': 'true',
        'format': 'litert',
        'modelPath': 'memory://example-model',
        'openCount': '2',
        'cacheHitCount': 7,
        'releaseCount': '1',
      },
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
    });

    expect(info.compiled, isTrue);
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
    expect(info.nativeEdgeContract.summary, 'native bridge ready');
    expect(info.runtimeExportsVerified, isTrue);
    expect(info.runtimeExportSymbolCount, 18);
    expect(info.macosDeploymentTarget, '14.0');
    expect(info.litertRuntimeLinked, isTrue);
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
    expect(info.modelSidecarFiles, [
      'tokenizer.json',
      'tokenizer_config.json',
      'config.json',
    ]);
    expect(info.ffiModelCache.hasOpenModel, isTrue);
    expect(info.ffiModelCache.format, 'litert');
    expect(info.ffiModelCache.modelPath, 'memory://example-model');
    expect(info.ffiModelCache.openCount, 2);
    expect(info.ffiModelCache.cacheHitCount, 7);
    expect(info.ffiModelCache.releaseCount, 1);
    expect(info.ffiModelCache.hasActivity, isTrue);
    expect(
      info.ffiModelCache.matches('litert', 'memory://example-model'),
      isTrue,
    );
    expect(info.runtimeLinkedForFormat(AqliEdgeModelFormat.litert), isTrue);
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
    expect(info.hasInvalidNativeLibraries, isTrue);
    expect(info.hasOptionalInvalidNativeLibraries, isTrue);
    expect(info.invalidNativeLibraries.single.path, contains('tensorflowlite'));
    expect(
      info.optionalInvalidNativeLibraries.single.path,
      contains('optional-libtensorflowlite_c'),
    );
    expect(
      info.invalidNativeLibraries.single.matchesFormat(
        AqliEdgeModelFormat.litert,
      ),
      isTrue,
    );
    expect(
      info.invalidNativeLibraries.single.matchesFormat(
        AqliEdgeModelFormat.onnx,
      ),
      isFalse,
    );
    expect(
      info.hasInvalidNativeLibrariesForFormat(AqliEdgeModelFormat.litert),
      isTrue,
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
      info.hasInvalidNativeLibrariesForFormat(AqliEdgeModelFormat.onnx),
      isFalse,
    );
    expect(
      info.invalidNativeLibrariesForFormat(AqliEdgeModelFormat.onnx),
      isEmpty,
    );
    expect(
      info.optionalInvalidNativeLibrariesForFormat(AqliEdgeModelFormat.onnx),
      isEmpty,
    );
    final litertContract = info
        .formatContractFor(AqliEdgeModelFormat.litert, const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: false,
            message: 'LiteRT delegate linked',
          ),
        ]);
    final litertRequestContract = info.operationRequestContractFor(
      const AqliEdgeTextRequest(
        prompt: 'hello invalid library',
        modelPath: '/tmp/model.litertlm',
      ),
      const [
        AqliEdgeNativeDelegate(
          name: 'aqli-litert-native',
          kind: 'litert',
          format: 'litert',
          linked: true,
          runnable: false,
          message: 'LiteRT delegate linked',
        ),
      ],
    );
    final onnxContract = info
        .formatContractFor(AqliEdgeModelFormat.onnx, const [
          AqliEdgeNativeDelegate(
            name: 'aqli-onnx-native',
            kind: 'onnx',
            format: 'onnx',
            linked: true,
            runnable: true,
            message: 'ONNX delegate runnable',
          ),
        ]);
    expect(litertContract.satisfied, isFalse);
    expect(litertContract.blockReason, contains('invalid LiteRT'));
    expect(
      litertContract.nextStep,
      contains('rerun ./scripts/run-build-mobile.sh'),
    );
    expect(litertRequestContract.blockReason, contains('invalid LiteRT'));
    expect(
      litertRequestContract.nextStep,
      contains('rerun ./scripts/run-build-mobile.sh'),
    );
    expect(
      litertRequestContract.readinessWithProbe(null).nextStep,
      contains('rerun ./scripts/run-build-mobile.sh'),
    );
    expect(litertContract.summaryParts, contains('native text not runnable'));
    expect(
      litertContract
          .modeContractFor(AqliEdgeNativeOperationMode.textToSpeech)
          .summaryParts,
      contains('TTS usually needs ONNX TTS'),
    );
    expect(onnxContract.satisfied, isTrue);
    expect(onnxContract.modeContractFor('tts').satisfied, isTrue);
    expect(onnxContract.nextStep, 'Probe or run the selected model');
    expect(onnxContract.toMap()['delegateName'], 'aqli-onnx-native');
    expect(
      info.toMap()['invalidNativeLibraries'],
      isA<List<Map<String, Object>>>(),
    );
    expect(
      info.toMap()['optionalInvalidNativeLibraries'],
      isA<List<Map<String, Object>>>(),
    );
    expect(info.toMap()['usesAqliCli'], isFalse);
    expect(info.toMap()['runtimeExecutionMode'], 'native-bridge');
    expect(info.toMap()['modelSidecarFiles'], info.modelSidecarFiles);
    expect(info.toMap()['ffiModelCache'], info.ffiModelCache.toMap());
  });

  test('optional invalid native libraries do not block format contracts', () {
    final info = AqliEdgeNativeRuntimeInfo.fromMap({
      'runtime': 'aqli_edge_native',
      'version': '0.1.0',
      'host': 'darwin-arm64',
      'buildProfile': 'snapshot',
      'modelFormats': ['litert'],
      'mobileFeatures': ['text'],
      'runtimeOrigin': 'aqli-builder-native-c',
      'runtimeIntegration': 'flutter-method-channel-ffi-native-c',
      'litertRuntimeLinked': true,
      'litertTextGenerationRunnable': false,
      'optionalInvalidNativeLibraries': [
        {
          'label': 'LiteRT',
          'path': '/tmp/libtensorflowlite_c.dylib',
          'kind': 'HTML document text',
        },
      ],
    });

    final litertContract = info
        .formatContractFor(AqliEdgeModelFormat.litert, const [
          AqliEdgeNativeDelegate(
            name: 'aqli-litert-native',
            kind: 'litert',
            format: 'litert',
            linked: true,
            runnable: false,
            message: 'LiteRT delegate linked',
          ),
        ]);

    expect(info.hasInvalidNativeLibraries, isFalse);
    expect(info.hasOptionalInvalidNativeLibraries, isTrue);
    expect(litertContract.satisfied, isTrue);
    expect(litertContract.blockReason, isNull);
    expect(litertContract.nextStep, contains('adapter diagnostics'));
  });

  test('classifies non-native runtime execution modes', () {
    final cliInfo = AqliEdgeNativeRuntimeInfo.fromMap({
      'runtime': 'aqli_edge_native',
      'usesAqliCli': true,
    });
    final jvmInfo = AqliEdgeNativeRuntimeInfo.fromMap({
      'runtime': 'aqli_edge_native',
      'usesAqliJvmRuntime': true,
    });
    final unknownInfo = AqliEdgeNativeRuntimeInfo.fromMap({
      'runtime': 'custom',
      'runtimeOrigin': 'external',
      'runtimeIntegration': 'custom',
    });

    expect(cliInfo.runtimeExecutionMode, AqliEdgeRuntimeExecutionMode.cli);
    expect(cliInfo.usesNativeEdgeRuntime, isFalse);
    expect(cliInfo.usesAqliHostedRuntime, isTrue);
    expect(cliInfo.nativeBridgeBlockReason, contains('Aqli CLI'));
    expect(cliInfo.nativeEdgeContract.satisfied, isFalse);
    expect(cliInfo.nativeEdgeContract.toMap()['mode'], 'cli');
    expect(jvmInfo.runtimeExecutionMode, AqliEdgeRuntimeExecutionMode.jvm);
    expect(jvmInfo.usesNativeEdgeRuntime, isFalse);
    expect(jvmInfo.usesAqliHostedRuntime, isTrue);
    expect(jvmInfo.nativeBridgeBlockReason, contains('Aqli JVM'));
    expect(
      unknownInfo.runtimeExecutionMode,
      AqliEdgeRuntimeExecutionMode.unknown,
    );
    expect(unknownInfo.nativeBridgeBlockReason, contains('unknown'));
  });

  test('respects explicit unavailable native runtime state', () {
    final info = AqliEdgeNativeRuntimeInfo.fromMap({
      'runtime': 'aqli_edge_native',
      'host': 'android',
      'nativeLibraryName': 'libaqli_edge_runtime.so',
      'runtimeLoadError': 'dlopen failed: library not found',
      'libraryPath': 'libaqli_edge_runtime.so',
      'compiled': false,
      'runtimeExportsVerified': false,
      'runtimeExportSymbolCount': 0,
      'modelFormats': ['litert'],
      'mobileFeatures': ['text'],
    });

    expect(info.compiled, isFalse);
    expect(info.nativeLibraryName, 'libaqli_edge_runtime.so');
    expect(info.runtimeLoadError, contains('dlopen failed'));
    expect(info.hasRuntimeLoadError, isTrue);
    expect(info.nativeBridgeBlockReason, contains('library is not loaded'));
    expect(info.nativeBridgeBlockReason, contains('dlopen failed'));
    expect(info.nativeEdgeContract.satisfied, isFalse);
    expect(info.nativeEdgeContract.toMap()['compiled'], isFalse);
    expect(
      info.nativeEdgeContract.toMap()['runtimeLoadError'],
      contains('dlopen failed'),
    );
    expect(info.toMap()['nativeLibraryName'], 'libaqli_edge_runtime.so');
    expect(info.toMap()['runtimeLoadError'], contains('dlopen failed'));
    expect(info.runtimeExportsVerified, isFalse);
    expect(info.runtimeExportSymbolCount, 0);
    expect(info.litertRuntimeLinked, isFalse);
    expect(info.onnxRuntimeLinked, isFalse);
  });

  test(
    'getNativeRuntimeInfo, delegates, probeModel, and run operations',
    () async {
      AqliEdge aqliEdgePlugin = AqliEdge();
      MockAqliEdgePlatform fakePlatform = MockAqliEdgePlatform();
      AqliEdgePlatform.instance = fakePlatform;

      final info = await aqliEdgePlugin.getNativeRuntimeInfo();
      final delegates = await aqliEdgePlugin.getNativeDelegates();
      final probe = await aqliEdgePlugin.probeModel(
        const AqliEdgeModelProbeRequest(modelPath: 'memory://example-model'),
      );
      final diagnostics = await aqliEdgePlugin.getAdapterDiagnostics(
        const AqliEdgeModelProbeRequest(modelPath: 'memory://example-model'),
      );
      await aqliEdgePlugin.warmModel(
        const AqliEdgeModelProbeRequest(modelPath: 'memory://example-model'),
      );
      final response = await aqliEdgePlugin.runText(
        const AqliEdgeTextRequest(prompt: 'hello edge'),
      );
      final operationResponse = await aqliEdgePlugin.runOperation(
        const AqliEdgeOperationRequest(prompt: 'hello operation'),
      );
      final result = await aqliEdgePlugin.runTextResult(
        const AqliEdgeTextRequest(prompt: 'hello edge'),
      );
      final operationResult = await aqliEdgePlugin.runOperationResult(
        const AqliEdgeOperationRequest(prompt: 'hello operation'),
      );
      await aqliEdgePlugin.releaseModelCache();

      expect(info.compiled, isTrue);
      expect(info.supportsFormat(AqliEdgeModelFormat.litert), isTrue);
      expect(info.supportsFormat(AqliEdgeModelFormat.onnx), isTrue);
      expect(delegates.single.name, 'aqli-edge-bridge');
      expect(delegates.single.linked, isTrue);
      expect(delegates.single.runnable, isTrue);
      expect(probe.ready, isTrue);
      expect(probe.bridgeOnly, isTrue);
      expect(probe.delegateRunnable, isTrue);
      expect(diagnostics.ready, isTrue);
      expect(diagnostics.adapterRunnable, isTrue);
      expect(diagnostics.nextStep, 'mock adapter ready');
      expect(response, 'mock:hello edge');
      expect(operationResponse, 'mock:hello operation');
      expect(result.displayText, 'mock:hello edge');
      expect(operationResult.displayText, 'mock:hello operation');
      expect(fakePlatform.runTextCallCount, 4);
    },
  );

  test('parses LiteRT native text result preview', () {
    final result = AqliEdgeTextResult.parse(
      r'aqli_edge LiteRT native greedy decode completed '
      r'(promptBytes=18, inputPath=/tmp/frame.png, '
      r'inputPrompt=describe this, inputKind=image, inputReadable=true, '
      r'inputBytes=4, inputMessage=readable, generatedTokenCount=4, '
      r'promptTokenCount=16, promptTokenLimit=16, promptTruncated=true, '
      r'promptTokens=2,105,2364,1298,563,4242,106,105,4368, '
      r'promptTokenTexts=2=<bos>,105=<|turn>,2364=▁where,1298=▁is,'
      r'563=▁Indonesia,4242=?,106=<turn|>,105=<|turn>,4368=model, '
      r'promptTextPreview=where is Indonesia, '
      r'promptFormat=gemma4-chat-preview, '
      r'compiled=3, invoked=60, decodeCache=hit, sessionPrepares=2, '
      r'sessionCacheHits=1, decodeMillis=18450, '
      r'decodeSetupMillis=2200, decodeLoopMillis=16250, '
      r'decodeSteps=20, promptDecodeSteps=16, generatedDecodeSteps=4, '
      r'decodeMillisPerStep=922.50, decodeStepsPerSecond=1.08, '
      r'decodeLoopMillisPerStep=812.50, decodeLoopStepsPerSecond=1.23, '
      r'generatedTokensPerSecond=0.22, generatedLoopTokensPerSecond=0.25, '
      r'requestedGeneratedTokens=6, generationStopTokens=106,1, '
      r'generationStopSource=generation-config+tokenizer-vocab, '
      r'generatedTokens=236881,38475,106,107, '
      r'generatedTokenTexts=236881=?,38475=▁Hungary,106=<turn|>,107=
, '
      r'generatedTextPreview=? Hungary
, generatedTextStatus=text, '
      r'generatedStopped=true, '
      r'generatedStopToken=106, generatedStopTokenText=<turn|>, '
      r'nextGreedyToken=1018, '
      r'nextTopTokens=1018,38475,106, '
      r'nextTopTokenTexts=1018=▁Indonesia,38475=▁Hungary,106=<turn|>, '
      r'topLogits=1018=27.5,38475=26.125,106=-1.25, '
      r'logitsBytes=1048576, outputBytes=295994368, '
      r'tokenizer=/models/gemma/tokenizer.json, tokenizerStatus=ready, '
      r'tokenizerMode=companion-json, '
      r'generationConfig=/models/gemma/generation_config.json, '
      r'textFileCache=hits:5/misses:3/owned:0/evictions:1/invalidations:0/slots:3/pinned:0/stale:0/bytes:2048, '
      r'tokenLookupCache=hits:10/misses:7/stores:7/evictions:1/slots:7, '
      r'tokenTextCache=hits:8/misses:6/stores:6/evictions:1/slots:6, '
      r'tokenizerIndexCache=hits:12/misses:2/builds:2/evictions:0/slots:2/entries:524288/truncated:0, '
      r'note=bounded greedy native continuation)',
    );

    expect(result.hasNativeDiagnostics, isTrue);
    expect(result.promptTokenCount, 16);
    expect(result.promptTokenLimit, 16);
    expect(result.promptTruncated, isTrue);
    expect(result.promptTextPreview, 'where is Indonesia');
    expect(result.promptTokenIds, [
      2,
      105,
      2364,
      1298,
      563,
      4242,
      106,
      105,
      4368,
    ]);
    expect(result.promptTokenTextEntries.map((entry) => entry.tokenId), [
      2,
      105,
      2364,
      1298,
      563,
      4242,
      106,
      105,
      4368,
    ]);
    expect(result.promptTokenTextEntries.map((entry) => entry.text), [
      '<bos>',
      '<|turn>',
      '▁where',
      '▁is',
      '▁Indonesia',
      '?',
      '<turn|>',
      '<|turn>',
      'model',
    ]);
    expect(
      result.promptTokenTextEntries.where((entry) => entry.tokenId == 105),
      hasLength(2),
    );
    expect(result.nextGreedyTokenId, 1018);
    expect(result.nextTopTokenIds, [1018, 38475, 106]);
    expect(result.nextTopTokenTextEntries.map((entry) => entry.text), [
      '▁Indonesia',
      '▁Hungary',
      '<turn|>',
    ]);
    expect(result.topLogitEntries.map((entry) => entry.logit), [
      27.5,
      26.125,
      -1.25,
    ]);
    expect(result.generatedTokenCount, 4);
    expect(result.requestedGeneratedTokens, 6);
    expect(result.generationStopTokenIds, [106, 1]);
    expect(result.generationStopSource, 'generation-config+tokenizer-vocab');
    expect(result.generationConfigPath, '/models/gemma/generation_config.json');
    expect(
      result.textFileCache,
      'hits:5/misses:3/owned:0/evictions:1/invalidations:0/slots:3/pinned:0/stale:0/bytes:2048',
    );
    expect(result.textFileCacheMetrics.hits, 5);
    expect(result.textFileCacheMetrics.misses, 3);
    expect(result.textFileCacheMetrics.ownedReads, 0);
    expect(result.textFileCacheMetrics.evictions, 1);
    expect(result.textFileCacheMetrics.invalidations, 0);
    expect(result.textFileCacheMetrics.activeSlots, 3);
    expect(result.textFileCacheMetrics.pinnedSlots, 0);
    expect(result.textFileCacheMetrics.staleSlots, 0);
    expect(result.textFileCacheMetrics.activeBytes, 2048);
    expect(result.textFileCacheMetrics.reads, 8);
    expect(
      result.tokenLookupCache,
      'hits:10/misses:7/stores:7/evictions:1/slots:7',
    );
    expect(result.tokenLookupCacheMetrics.hits, 10);
    expect(result.tokenLookupCacheMetrics.misses, 7);
    expect(result.tokenLookupCacheMetrics.stores, 7);
    expect(result.tokenLookupCacheMetrics.evictions, 1);
    expect(result.tokenLookupCacheMetrics.activeSlots, 7);
    expect(result.tokenLookupCacheMetrics.lookups, 17);
    expect(
      result.tokenTextCache,
      'hits:8/misses:6/stores:6/evictions:1/slots:6',
    );
    expect(result.tokenTextCacheMetrics.hits, 8);
    expect(result.tokenTextCacheMetrics.misses, 6);
    expect(result.tokenTextCacheMetrics.stores, 6);
    expect(result.tokenTextCacheMetrics.evictions, 1);
    expect(result.tokenTextCacheMetrics.activeSlots, 6);
    expect(result.tokenTextCacheMetrics.lookups, 14);
    expect(
      result.tokenizerIndexCache,
      'hits:12/misses:2/builds:2/evictions:0/slots:2/entries:524288/truncated:0',
    );
    expect(result.tokenizerIndexCacheMetrics.hits, 12);
    expect(result.tokenizerIndexCacheMetrics.misses, 2);
    expect(result.tokenizerIndexCacheMetrics.builds, 2);
    expect(result.tokenizerIndexCacheMetrics.evictions, 0);
    expect(result.tokenizerIndexCacheMetrics.activeSlots, 2);
    expect(result.tokenizerIndexCacheMetrics.activeEntries, 524288);
    expect(result.tokenizerIndexCacheMetrics.truncatedSlots, 0);
    expect(result.tokenizerIndexCacheMetrics.lookups, 14);
    expect(result.promptBytes, 18);
    expect(result.inputPath, '/tmp/frame.png');
    expect(result.inputPrompt, 'describe this');
    expect(result.inputKind, 'image');
    expect(result.inputReadable, isTrue);
    expect(result.inputBytes, 4);
    expect(result.inputMessage, 'readable');
    expect(result.nativeCompiledCount, 3);
    expect(result.nativeInvokedCount, 60);
    expect(result.decodeCacheStatus, 'hit');
    expect(result.decodeSessionPrepareCount, 2);
    expect(result.decodeSessionCacheHitCount, 1);
    expect(result.decodeMillis, 18450);
    expect(result.decodeSetupMillis, 2200);
    expect(result.decodeLoopMillis, 16250);
    expect(result.decodeSteps, 20);
    expect(result.promptDecodeSteps, 16);
    expect(result.generatedDecodeSteps, 4);
    expect(result.decodeMillisPerStep, 922.5);
    expect(result.decodeStepsPerSecond, 1.08);
    expect(result.decodeLoopMillisPerStep, 812.5);
    expect(result.decodeLoopStepsPerSecond, 1.23);
    expect(result.generatedTokensPerSecond, 0.22);
    expect(result.generatedLoopTokensPerSecond, 0.25);
    expect(result.logitsBytes, 1048576);
    expect(result.outputBytes, 295994368);
    expect(result.generatedTokenIds, [236881, 38475, 106, 107]);
    expect(result.generatedTokenTextEntries.map((entry) => entry.text), [
      '?',
      '▁Hungary',
      '<turn|>',
      '"',
    ]);
    expect(result.generatedStopped, isTrue);
    expect(result.generatedStopTokenId, 106);
    expect(result.generatedStopTokenText, '<turn|>');
    expect(result.generatedTextPreview, '? Hungary');
    expect(result.generatedTextStatus, 'text');
    expect(result.hasGeneratedTextPreview, isTrue);
    expect(result.displayText, '? Hungary');
    expect(result.generatedTokenTexts, contains('<turn|>'));
    expect(result.fields['promptFormat'], 'gemma4-chat-preview');
    expect(result.promptFormat, 'gemma4-chat-preview');
    expect(result.tokenizerPath, '/models/gemma/tokenizer.json');
    expect(result.tokenizerStatus, 'ready');
    expect(result.tokenizerMode, 'companion-json');
    expect(result.tokenizerReady, isTrue);
    expect(result.nativePreviewNeedsTokenizer, isFalse);
    expect(result.toMap()['promptTokenIds'], result.promptTokenIds);
    expect(result.toMap()['nextTopTokenIds'], result.nextTopTokenIds);
    expect(result.toMap()['nextGreedyTokenId'], result.nextGreedyTokenId);
    expect(
      result.toMap()['promptTokenTextEntries'],
      result.promptTokenTextEntries.map((entry) => entry.toMap()).toList(),
    );
    expect(
      result.toMap()['generatedTokenTextEntries'],
      result.generatedTokenTextEntries.map((entry) => entry.toMap()).toList(),
    );
    expect(
      result.toMap()['nextTopTokenTextEntries'],
      result.nextTopTokenTextEntries.map((entry) => entry.toMap()).toList(),
    );
    expect(
      result.toMap()['topLogitEntries'],
      result.topLogitEntries.map((entry) => entry.toMap()).toList(),
    );
    expect(result.toMap()['generatedStopped'], isTrue);
    expect(result.toMap()['generatedStopTokenId'], 106);
    expect(result.toMap()['generatedStopTokenText'], '<turn|>');
    expect(result.toMap()['generationStopTokenIds'], [106, 1]);
    expect(
      result.toMap()['generationStopSource'],
      'generation-config+tokenizer-vocab',
    );
    expect(
      result.toMap()['generationConfigPath'],
      '/models/gemma/generation_config.json',
    );
    expect(
      result.toMap()['textFileCache'],
      'hits:5/misses:3/owned:0/evictions:1/invalidations:0/slots:3/pinned:0/stale:0/bytes:2048',
    );
    expect(result.toMap()['textFileCacheMetrics'], {
      'hits': 5,
      'misses': 3,
      'ownedReads': 0,
      'evictions': 1,
      'invalidations': 0,
      'activeSlots': 3,
      'pinnedSlots': 0,
      'staleSlots': 0,
      'activeBytes': 2048,
      'reads': 8,
    });
    expect(
      result.toMap()['tokenLookupCache'],
      'hits:10/misses:7/stores:7/evictions:1/slots:7',
    );
    expect(result.toMap()['tokenLookupCacheMetrics'], {
      'hits': 10,
      'misses': 7,
      'stores': 7,
      'evictions': 1,
      'activeSlots': 7,
      'lookups': 17,
    });
    expect(
      result.toMap()['tokenTextCache'],
      'hits:8/misses:6/stores:6/evictions:1/slots:6',
    );
    expect(result.toMap()['tokenTextCacheMetrics'], {
      'hits': 8,
      'misses': 6,
      'stores': 6,
      'evictions': 1,
      'activeSlots': 6,
      'lookups': 14,
    });
    expect(
      result.toMap()['tokenizerIndexCache'],
      'hits:12/misses:2/builds:2/evictions:0/slots:2/entries:524288/truncated:0',
    );
    expect(result.toMap()['tokenizerIndexCacheMetrics'], {
      'hits': 12,
      'misses': 2,
      'builds': 2,
      'evictions': 0,
      'activeSlots': 2,
      'activeEntries': 524288,
      'truncatedSlots': 0,
      'lookups': 14,
    });
    expect(result.toMap()['promptBytes'], 18);
    expect(result.toMap()['inputPath'], '/tmp/frame.png');
    expect(result.toMap()['inputPrompt'], 'describe this');
    expect(result.toMap()['inputKind'], 'image');
    expect(result.toMap()['inputReadable'], isTrue);
    expect(result.toMap()['inputBytes'], 4);
    expect(result.toMap()['inputMessage'], 'readable');
    expect(result.toMap()['nativeCompiledCount'], 3);
    expect(result.toMap()['nativeInvokedCount'], 60);
    expect(result.toMap()['decodeCacheStatus'], 'hit');
    expect(result.toMap()['decodeSessionPrepareCount'], 2);
    expect(result.toMap()['decodeSessionCacheHitCount'], 1);
    expect(result.toMap()['decodeMillis'], 18450);
    expect(result.toMap()['decodeSetupMillis'], 2200);
    expect(result.toMap()['decodeLoopMillis'], 16250);
    expect(result.toMap()['decodeSteps'], 20);
    expect(result.toMap()['promptDecodeSteps'], 16);
    expect(result.toMap()['generatedDecodeSteps'], 4);
    expect(result.toMap()['decodeMillisPerStep'], 922.5);
    expect(result.toMap()['decodeStepsPerSecond'], 1.08);
    expect(result.toMap()['decodeLoopMillisPerStep'], 812.5);
    expect(result.toMap()['decodeLoopStepsPerSecond'], 1.23);
    expect(result.toMap()['generatedTokensPerSecond'], 0.22);
    expect(result.toMap()['generatedLoopTokensPerSecond'], 0.25);
    expect(result.toMap()['logitsBytes'], 1048576);
    expect(result.toMap()['outputBytes'], 295994368);
    expect(result.toMap()['promptFormat'], 'gemma4-chat-preview');
    expect(result.toMap()['tokenizerPath'], '/models/gemma/tokenizer.json');
    expect(result.toMap()['tokenizerStatus'], 'ready');
    expect(result.toMap()['tokenizerMode'], 'companion-json');
    expect(result.toMap()['tokenizerReady'], isTrue);
    expect(result.toMap()['nativePreviewNeedsTokenizer'], isFalse);
    expect(result.toMap()['generatedTextStatus'], 'text');
    expect(result.toMap()['hasGeneratedTextPreview'], isTrue);
  });

  test('parses generic native bridge input diagnostics', () {
    final result = AqliEdgeTextResult.parse(
      r'aqli_edge native bridge accepted prompt '
      r'(promptBytes=42, format=litert, mode=vision, '
      r'inputPath=/tmp/frame.png, inputPrompt=describe, '
      r'inputKind=image, inputReadable=false, inputBytes=0, '
      r'inputMessage=open failed: Operation not permitted, voice=none, '
      r'output=none, model=/models/gemma.litertlm, '
      r'delegate=aqli-litert, profile=snapshot)',
    );

    expect(result.hasNativeDiagnostics, isTrue);
    expect(result.promptBytes, 42);
    expect(result.fields['format'], 'litert');
    expect(result.fields['mode'], 'vision');
    expect(result.inputPath, '/tmp/frame.png');
    expect(result.inputPrompt, 'describe');
    expect(result.inputKind, 'image');
    expect(result.inputReadable, isFalse);
    expect(result.inputBytes, 0);
    expect(result.inputMessage, 'open failed: Operation not permitted');
  });

  test('detects native previews that still need a tokenizer', () {
    final result = AqliEdgeTextResult.parse(
      r'aqli_edge LiteRT native greedy decode completed '
      r'(generatedTextPreview=unresolved, '
      r'generatedTextStatus=tokenizer-unresolved, '
      r'promptTokens=unresolved, generatedTokenTexts=unresolved, '
      r'tokenizer=unresolved, tokenizerStatus=unresolved, '
      r'tokenizerMode=unresolved, generationConfig=unresolved)',
    );

    expect(result.tokenizerReady, isFalse);
    expect(result.nativePreviewNeedsTokenizer, isTrue);
    expect(result.toMap()['nativePreviewNeedsTokenizer'], isTrue);
  });

  test('does not display unresolved native preview as assistant text', () {
    final result = AqliEdgeTextResult.parse(
      r'aqli_edge LiteRT native greedy decode completed '
      r'(generatedTextPreview=unresolved, generatedTextStatus=none, '
      r'generatedTokenCount=0, '
      r'requestedGeneratedTokens=4, generatedTokens=none)',
    );

    expect(result.generatedTextPreview, 'unresolved');
    expect(result.generatedTextStatus, 'none');
    expect(result.hasGeneratedTextPreview, isFalse);
    expect(result.displayText, startsWith('aqli_edge LiteRT native'));
  });
}
