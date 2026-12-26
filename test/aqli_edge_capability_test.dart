import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_capability.dart';
import 'package:aqli_edge/aqli_edge_profile.dart';

Map<String, Object?> sample({
  int version = 1,
  bool declared = true,
  bool available = true,
  bool compatible = true,
  bool runnable = true,
  bool verified = false,
  bool offline = false,
  bool streaming = false,
  bool backendLinked = true,
  bool backendPackaged = true,
  String? backend = 'litert-lm',
}) =>
    {
      'schemaVersion': version,
      'runtime': {'name': 'aqli_edge', 'version': '1', 'origin': 'builder'},
      'target': {'platform': 'android', 'abis': ['arm64-v8a']},
      'formats': [
        {'id': 'litert', 'policy': 'execution-priority'},
      ],
      'backends': [
        {
          'id': 'litert-lm',
          'linked': backendLinked,
          'packaged': backendPackaged,
          'verified': false,
        },
      ],
      'operations': [
        {
          'id': 'text-generation',
          'declared': declared,
          'available': available,
          'compatible': compatible,
          'runnable': runnable,
          'verified': verified,
          'offline': offline,
          'streaming': streaming,
          'backend': backend,
        },
      ],
      'artifacts': [],
    };


Map<String, Object?> modelReadinessSample({
  bool backendLinked = true,
  bool backendPackaged = true,
  bool operationRunnable = true,
}) => {
  'schemaVersion': 2,
  'runtime': {'name': 'aqli_edge', 'version': '1', 'origin': 'builder'},
  'target': {'platform': 'android', 'abis': ['arm64-v8a']},
  'formats': [
    {'id': 'litert', 'policy': 'execution-priority'},
  ],
  'backends': [
    {
      'id': 'litert',
      'linked': backendLinked,
      'packaged': backendPackaged,
      'verified': false,
    },
  ],
  'operations': [
    {
      'id': 'embeddings',
      'declared': true,
      'available': operationRunnable,
      'compatible': operationRunnable,
      'runnable': operationRunnable,
      'verified': false,
      'offline': false,
      'backend': 'litert',
      'modelIds': ['embeddinggemma-litert'],
    },
  ],
  'models': [
    {
      'id': 'embeddinggemma-litert',
      'family': 'embeddinggemma',
      'format': 'litert',
      'runtime': 'litert',
      'operations': ['embeddings'],
    },
  ],
  'artifacts': [],
};

void main() {
  test('parses readiness without conflating runnable, verified and offline',
      () {
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(sample());
    expect(manifest.canRun('text-generation'), isTrue);
    expect(manifest.isVerified('text-generation'), isFalse);
    expect(manifest.isOfflineCapable('text-generation'), isFalse);
    expect(manifest.backends.single.available, isTrue);
  });

  test('accepts iOS target metadata without overstating verification', () {
    final manifestJson = sample(
      backend: 'litert',
      backendLinked: false,
      backendPackaged: false,
      available: false,
      compatible: false,
      runnable: false,
    );
    manifestJson['target'] = {
      'platform': 'ios',
      'abis': ['arm64'],
      'minimumOsVersion': '13.0',
    };
    manifestJson['backends'] = [
      {
        'id': 'litert',
        'linked': false,
        'packaged': false,
        'verified': false,
        'accelerators': <String>[],
      },
      {
        'id': 'litert-lm',
        'linked': false,
        'packaged': false,
        'verified': false,
        'accelerators': <String>[],
      },
      {
        'id': 'onnx-runtime',
        'linked': false,
        'packaged': false,
        'verified': false,
        'accelerators': <String>[],
      },
    ];
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(manifestJson);
    expect(manifest.target['platform'], 'ios');
    expect(manifest.target['minimumOsVersion'], '13.0');
    expect(manifest.canRun('text-generation'), isFalse);
    expect(manifest.isVerified('text-generation'), isFalse);
    expect(manifest.isOfflineCapable('text-generation'), isFalse);
  });

  test('fails closed unless all execution readiness states are true', () {
    for (final manifest in [
      sample(declared: false),
      sample(available: false),
      sample(compatible: false),
      sample(runnable: false),
    ]) {
      expect(
        AqliEdgeCapabilityManifest.fromJsonMap(manifest)
            .canRun('text-generation'),
        isFalse,
      );
    }
  });

  test('rejects unsupported schema versions', () {
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(sample(version: 3)),
      throwsFormatException,
    );
  });

  test('schema v1 rejects a v2 model registry field', () {
    final manifestJson = sample(version: 1);
    manifestJson['models'] = <Map<String, Object?>>[];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(manifestJson),
      throwsFormatException,
    );
  });

  test('schema v2 accepts an explicit model requirement registry', () {
    final manifestJson = sample(version: 2, runnable: false, available: false,
        compatible: false, backend: null);
    manifestJson['models'] = [
      {
        'id': 'embeddinggemma-litert',
        'family': 'embeddinggemma',
        'format': 'litert',
        'runtime': 'litert',
        'operations': ['embeddings'],
        'inputContract': 'token-ids-and-attention-mask',
        'outputContract': 'embedding-vector',
        'preprocessing': 'embeddinggemma-tokenizer',
        'tokenizer': 'sentencepiece',
      },
    ];
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(manifestJson);
    expect(manifest.schemaVersion, 2);
    expect(manifest.models.single['family'], 'embeddinggemma');
    expect(manifest.canRun('text-generation'), isFalse);
  });

  test('schema v2 requires model registry while v1 remains readable', () {
    final legacy = AqliEdgeCapabilityManifest.fromJsonMap(sample(version: 1));
    expect(legacy.schemaVersion, 1);
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(sample(version: 2)),
      throwsFormatException,
    );
  });

  test('schema v2 rejects mismatched model format and runtime', () {
    final manifestJson = sample(version: 2);
    manifestJson['models'] = [
      {
        'id': 'invalid-runtime',
        'family': 'example',
        'format': 'onnx',
        'runtime': 'litert',
        'operations': ['embeddings'],
      },
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(manifestJson),
      throwsFormatException,
    );
  });

  test('schema v2 rejects unsupported model execution formats', () {
    final manifestJson = sample(version: 2);
    manifestJson['models'] = [
      {
        'id': 'bad-model',
        'family': 'unknown',
        'format': 'ggufx',
        'runtime': 'unknown',
        'operations': <String>[],
      },
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(manifestJson),
      throwsFormatException,
    );
  });


  test('schema v2 rejects out-of-scope model formats', () {
    for (final format in ['gguf', 'safetensors']) {
      final manifestJson = sample(version: 2);
      manifestJson['models'] = [
        {
          'id': 'out-of-scope-model',
          'family': 'unknown',
          'format': format,
          'runtime': 'litert',
          'operations': <String>[],
        },
      ];
      expect(
        () => AqliEdgeCapabilityManifest.fromJsonMap(manifestJson),
        throwsFormatException,
        reason: '$format must not be accepted by the mobile edge contract',
      );
    }
  });



  test('schema v2 rejects mismatched model format and runtime pairs', () {
    final manifestJson = sample(version: 2);
    manifestJson['models'] = [
      {
        'id': 'invalid-onnx-runtime',
        'family': 'test',
        'format': 'onnx',
        'runtime': 'litert',
        'operations': <String>[],
      },
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(manifestJson),
      throwsFormatException,
    );
  });

  test('profile parser fails closed for unsupported model formats', () {
    for (final format in ['gguf', 'safetensors']) {
      expect(
        () => AqliEdgeProfile.fromMap({'modelFormats': [format]}),
        throwsFormatException,
      );
    }
    final profile = AqliEdgeProfile.fromMap({
      'modelFormats': ['litert', 'onnx'],
    });
    expect(profile.formats, {
      AqliEdgeModelFormat.litert,
      AqliEdgeModelFormat.onnx,
    });
  });

  test('unknown operation identifiers are unavailable', () {
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(sample());
    expect(manifest.canRun('future-operation'), isFalse);
    expect(manifest.operation('future-operation'), isNull);
  });

  test('legacy feature flags never imply native execution readiness', () {
    final manifest = AqliEdgeCapabilityManifest.fromLegacyProfile(
      const AqliEdgeProfile(features: {AqliEdgeFeature.speechToText}),
    );
    expect(manifest.isLegacyFallback, isTrue);
    expect(manifest.operation('speech-to-text')?.declared, isTrue);
    expect(manifest.canRun('speech-to-text'), isFalse);
  });

  test('offline capability requires a runnable operation', () {
    final invalid = sample(runnable: false, offline: true);
    invalid['operations'] = [
      {
        ...((invalid['operations'] as List).single as Map),
        'offline': true,
      },
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(invalid),
      throwsFormatException,
    );
  });

  test('rejects runnable operations without a backend', () {
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(sample(backend: null)),
      throwsFormatException,
    );
  });

  test('rejects runnable operations when backend is not packaged', () {
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(
        sample(backendPackaged: false),
      ),
      throwsFormatException,
    );
  });

  test('rejects references to unknown backends', () {
    final invalid = sample();
    invalid['operations'] = [
      {
        ...((invalid['operations'] as List).single as Map),
        'backend': 'missing-backend',
      },
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(invalid),
      throwsFormatException,
    );
  });

  test('rejects duplicate operation identifiers', () {
    final invalid = sample();
    invalid['operations'] = [
      ...(invalid['operations'] as List),
      ...((invalid['operations'] as List).toList()),
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(invalid),
      throwsFormatException,
    );
  });

  test('rejects verified state unless operation is runnable', () {
    final invalid = sample(runnable: false, verified: true);
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(invalid),
      throwsFormatException,
    );
  });

  test('rejects malformed boolean and list fields', () {
    final invalidBoolean = sample();
    invalidBoolean['operations'] = [
      {
        ...((invalidBoolean['operations'] as List).single as Map),
        'runnable': 'true',
      },
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(invalidBoolean),
      throwsFormatException,
    );

    final invalidList = sample();
    invalidList['backends'] = [
      {
        ...((invalidList['backends'] as List).single as Map),
        'accelerators': 'gpu',
      },
    ];
    expect(
      () => AqliEdgeCapabilityManifest.fromJsonMap(invalidList),
      throwsFormatException,
    );
  });

  test('allows a declared but unavailable operation without backend evidence',
      () {
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(
      sample(
        available: false,
        compatible: false,
        runnable: false,
        backend: null,
      ),
    );
    expect(manifest.canRun('text-generation'), isFalse);
  });

  test('model readiness requires registry, operation, backend and exact target', () {
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(
      modelReadinessSample(),
    );
    final readiness = manifest.evaluateModelReadiness(
      modelId: 'embeddinggemma-litert',
      operationId: 'embeddings',
      platform: 'android',
      abi: 'arm64-v8a',
    );
    expect(readiness.ready, isTrue);
    expect(readiness.reason, isNull);
  });

  test('model readiness rejects unknown model and undeclared operation', () {
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(
      modelReadinessSample(),
    );
    final unknownModel = manifest.evaluateModelReadiness(
      modelId: 'missing-model',
      operationId: 'embeddings',
      platform: 'android',
      abi: 'arm64-v8a',
    );
    final unsupportedOperation = manifest.evaluateModelReadiness(
      modelId: 'embeddinggemma-litert',
      operationId: 'speech-to-text',
      platform: 'android',
      abi: 'arm64-v8a',
    );
    expect(unknownModel.ready, isFalse);
    expect(unknownModel.reason, contains('not registered'));
    expect(unsupportedOperation.ready, isFalse);
    expect(unsupportedOperation.reason, contains('does not declare operation'));
  });

  test('model readiness rejects target ABI or platform mismatch', () {
    final manifest = AqliEdgeCapabilityManifest.fromJsonMap(
      modelReadinessSample(),
    );
    final wrongAbi = manifest.evaluateModelReadiness(
      modelId: 'embeddinggemma-litert',
      operationId: 'embeddings',
      platform: 'android',
      abi: 'x86_64',
    );
    final wrongPlatform = manifest.evaluateModelReadiness(
      modelId: 'embeddinggemma-litert',
      operationId: 'embeddings',
      platform: 'ios',
      abi: 'arm64',
    );
    expect(wrongAbi.ready, isFalse);
    expect(wrongPlatform.ready, isFalse);
  });

  test('model readiness rejects unavailable backend and non-runnable operation', () {
    final unavailableBackend = AqliEdgeCapabilityManifest.fromJsonMap(
      modelReadinessSample(backendLinked: false, backendPackaged: false),
    ).evaluateModelReadiness(
      modelId: 'embeddinggemma-litert',
      operationId: 'embeddings',
      platform: 'android',
      abi: 'arm64-v8a',
    );
    final nonRunnableOperation = AqliEdgeCapabilityManifest.fromJsonMap(
      modelReadinessSample(operationRunnable: false),
    ).evaluateModelReadiness(
      modelId: 'embeddinggemma-litert',
      operationId: 'embeddings',
      platform: 'android',
      abi: 'arm64-v8a',
    );
    expect(unavailableBackend.ready, isFalse);
    expect(unavailableBackend.reason, contains('not linked and packaged'));
    expect(nonRunnableOperation.ready, isFalse);
  });

  test('schema v1 never reports model-registry readiness', () {
    final legacy = AqliEdgeCapabilityManifest.fromJsonMap(sample());
    final readiness = legacy.evaluateModelReadiness(
      modelId: 'embeddinggemma-litert',
      operationId: 'text-generation',
      platform: 'android',
      abi: 'arm64-v8a',
    );
    expect(readiness.ready, isFalse);
    expect(readiness.modelRegistered, isFalse);
  });

}
