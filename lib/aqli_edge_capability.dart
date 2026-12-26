import 'aqli_edge_profile.dart';

const int aqliEdgeCapabilitySchemaVersion = 1;

class AqliEdgeBackendCapability {
  const AqliEdgeBackendCapability({
    required this.id,
    required this.linked,
    required this.packaged,
    required this.verified,
    this.version,
    this.accelerators = const [],
  });

  final String id;
  final bool linked;
  final bool packaged;
  final bool verified;
  final String? version;
  final List<String> accelerators;

  bool get available => linked && packaged;

  factory AqliEdgeBackendCapability.fromMap(Map<dynamic, dynamic> map) {
    return AqliEdgeBackendCapability(
      id: _requiredString(map, 'id'),
      linked: _requiredBool(map, 'linked'),
      packaged: _requiredBool(map, 'packaged'),
      verified: _requiredBool(map, 'verified'),
      version: _optionalString(map['version']),
      accelerators: _stringList(map['accelerators'], 'accelerators'),
    );
  }
}

class AqliEdgeOperationCapability {
  const AqliEdgeOperationCapability({
    required this.id,
    required this.declared,
    required this.available,
    required this.compatible,
    required this.runnable,
    required this.verified,
    required this.offline,
    this.streaming = false,
    this.backend,
    this.modelIds = const [],
    this.reason,
  });

  final String id;
  final bool declared;
  final bool available;
  final bool compatible;
  final bool runnable;
  final bool verified;
  final bool offline;
  final bool streaming;
  final String? backend;
  final String? reason;
  final List<String> modelIds;

  bool get isRunnable => declared && available && compatible && runnable;
  bool get isVerified => isRunnable && verified;
  bool get isOfflineCapable => isRunnable && offline;

  factory AqliEdgeOperationCapability.fromMap(Map<dynamic, dynamic> map) {
    return AqliEdgeOperationCapability(
      id: _requiredString(map, 'id'),
      declared: _requiredBool(map, 'declared'),
      available: _requiredBool(map, 'available'),
      compatible: _requiredBool(map, 'compatible'),
      runnable: _requiredBool(map, 'runnable'),
      verified: _requiredBool(map, 'verified'),
      offline: _requiredBool(map, 'offline'),
      streaming: _optionalBool(map, 'streaming', defaultValue: false),
      backend: _optionalString(map['backend']),
      modelIds: _stringList(map['modelIds'], 'modelIds'),
      reason: _optionalString(map['reason']),
    );
  }
}

class AqliEdgeModelCapabilityReadiness {
  const AqliEdgeModelCapabilityReadiness({
    required this.modelId,
    required this.operationId,
    required this.modelRegistered,
    required this.modelSupportsOperation,
    required this.targetCompatible,
    required this.formatRegistered,
    required this.backendAvailable,
    required this.operationRunnable,
    this.reason,
  });

  final String modelId;
  final String operationId;
  final bool modelRegistered;
  final bool modelSupportsOperation;
  final bool targetCompatible;
  final bool formatRegistered;
  final bool backendAvailable;
  final bool operationRunnable;
  final String? reason;

  bool get ready =>
      modelRegistered &&
      modelSupportsOperation &&
      targetCompatible &&
      formatRegistered &&
      backendAvailable &&
      operationRunnable;
}

class AqliEdgeCapabilityManifest {
  const AqliEdgeCapabilityManifest({
    required this.schemaVersion,
    required this.runtime,
    required this.target,
    required this.formats,
    required this.backends,
    required this.operations,
    this.artifacts = const [],
    this.models = const [],
    this.isLegacyFallback = false,
  });

  final int schemaVersion;
  final Map<String, Object?> runtime;
  final Map<String, Object?> target;
  final List<Map<String, Object?>> formats;
  final List<Map<String, Object?>> artifacts;
  final List<Map<String, Object?>> models;
  final List<AqliEdgeBackendCapability> backends;
  final List<AqliEdgeOperationCapability> operations;
  final bool isLegacyFallback;

  factory AqliEdgeCapabilityManifest.fromJsonMap(Map<dynamic, dynamic> map) {
    _allowKeys(map, const {'schemaVersion', 'runtime', 'target', 'formats', 'backends', 'operations', 'artifacts', 'models'}, 'manifest');
    final version = map['schemaVersion'];
    if (version is! int || (version != 1 && version != 2)) {
      throw FormatException(
        'Unsupported Aqli Edge capability schema version: $version',
      );
    }

    final runtime = _requiredMap(map, 'runtime');
    final target = _requiredMap(map, 'target');
    if (_requiredString(runtime, 'name') != 'aqli_edge') {
      throw const FormatException('Manifest runtime name must be aqli_edge');
    }
    _requiredString(runtime, 'version');
    _requiredString(runtime, 'origin');
    const platforms = {'android', 'ios', 'macos', 'windows', 'linux', 'web', 'host'};
    if (!platforms.contains(_requiredString(target, 'platform'))) {
      throw const FormatException('Unsupported target platform');
    }
    if (!target.containsKey('abis')) throw const FormatException('Missing target.abis');
    _stringList(target['abis'], 'target.abis');
    _allowKeys(runtime, const {'name', 'version', 'origin'}, 'runtime');
    _allowKeys(target, const {'platform', 'abis', 'minimumOsVersion'}, 'target');
    if (target.containsKey('minimumOsVersion') &&
        target['minimumOsVersion'] != null &&
        target['minimumOsVersion'] is! String) {
      throw const FormatException('Invalid target.minimumOsVersion');
    }

    final formatMaps = _mapList(map['formats'], 'formats');
    for (final format in formatMaps) {
      _allowKeys(format, const {'id', 'policy', 'extensions'}, 'format');
      _requireOneOf(format, 'id', const {'litert', 'onnx', 'safetensors', 'gguf'});
      _requireOneOf(format, 'policy', const {'execution-priority', 'import-only', 'deferred'});
      _stringList(format['extensions'], 'format.extensions');
    }

    final backendMaps = _mapList(map['backends'], 'backends');
    const backendIds = {'litert', 'litert-lm', 'onnx-runtime'};
    const acceleratorIds = {
      'cpu', 'gpu', 'npu', 'nnapi', 'coreml', 'metal', 'xnnpack',
    };
    for (final backendMap in backendMaps) {
      _allowKeys(backendMap, const {
        'id', 'linked', 'packaged', 'verified', 'version', 'accelerators',
      }, 'backend');
      _requireOneOf(backendMap, 'id', backendIds);
      for (final accelerator in _stringList(backendMap['accelerators'], 'accelerators')) {
        if (!acceleratorIds.contains(accelerator)) {
          throw FormatException('Unsupported accelerator: $accelerator');
        }
      }
    }
    final backends = backendMaps
        .map(AqliEdgeBackendCapability.fromMap)
        .toList(growable: false);

    final operationMaps = _mapList(map['operations'], 'operations');
    const operationIds = {
      'text-generation', 'function-calling', 'speech-to-text', 'text-to-speech',
      'streaming-asr', 'streaming-tts', 'vad', 'vision', 'embeddings',
      'image-segmentation', 'multimodal',
    };
    for (final operationMap in operationMaps) {
      _allowKeys(operationMap, const {
        'id', 'declared', 'available', 'compatible', 'runnable', 'verified',
        'offline', 'streaming', 'backend', 'modelIds', 'reason',
      }, 'operation');
      _requireOneOf(operationMap, 'id', operationIds);
      _stringList(operationMap['modelIds'], 'operation.modelIds');
    }
    final operations = operationMaps
        .map(AqliEdgeOperationCapability.fromMap)
        .toList(growable: false);

    final artifacts = _mapList(map['artifacts'] ?? const [], 'artifacts');
    if (version == 2 && !map.containsKey('models')) {
      throw const FormatException('Schema v2 requires a models registry');
    }
    if (version == 1 && map.containsKey('models')) {
      throw const FormatException('Schema v1 does not support a models registry');
    }
    final models = version == 2
        ? _mapList(map['models'], 'models')
        : const <Map<String, Object?>>[];
    const modelFormats = {'litert', 'onnx'};
    const modelRuntimes = {'litert', 'litert-lm', 'onnx-runtime'};
    for (final model in models) {
      _allowKeys(model, const {
        'id', 'family', 'format', 'runtime', 'operations',
        'inputContract', 'outputContract', 'preprocessing', 'tokenizer',
      }, 'model');
      _requiredString(model, 'id');
      _requiredString(model, 'family');
      _requireOneOf(model, 'format', modelFormats);
      _requireOneOf(model, 'runtime', modelRuntimes);
      if (!model.containsKey('operations')) {
        throw const FormatException('Missing model.operations');
      }
      final modelOperations = _stringList(model['operations'], 'model.operations');
      if (model['format'] == 'onnx' && model['runtime'] != 'onnx-runtime') {
        throw const FormatException('ONNX models must use the onnx-runtime backend');
      }
      if (model['format'] == 'litert' &&
          !const {'litert', 'litert-lm'}.contains(model['runtime'])) {
        throw const FormatException('LiteRT models must use a LiteRT runtime');
      }
      if (modelOperations.toSet().length != modelOperations.length) {
        throw FormatException('Duplicate operation in model "${model['id']}"');
      }
      for (final operationId in modelOperations) {
        if (!operationIds.contains(operationId)) {
          throw FormatException('Unsupported model operation: $operationId');
        }
      }
      for (final key in const [
        'inputContract', 'outputContract', 'preprocessing', 'tokenizer',
      ]) {
        _optionalString(model[key]);
      }
    }

    _requireUniqueIds(formatMaps, 'formats');
    _requireUniqueIds(backends, 'backends');
    _requireUniqueIds(operations, 'operations');
    _requireUniqueIds(models, 'models');
    final formats = formatMaps;
    for (final operation in operations) {
      if (!operationIds.contains(operation.id)) {
        throw FormatException('Unsupported operation id: ${operation.id}');
      }
    }
    for (final artifact in artifacts) {
      _allowKeys(artifact, const {'id', 'packaged', 'sha256', 'relativePath'}, 'artifact');
      _requiredString(artifact, 'id');
      _requiredBool(artifact, 'packaged');
      if (!artifact.containsKey('sha256')) throw const FormatException('Missing artifact sha256');
      final hash = artifact['sha256'];
      if (hash != null &&
          (hash is! String || hash.length != 64 ||
              hash.codeUnits.any((unit) => !((unit >= 48 && unit <= 57) || (unit >= 65 && unit <= 70) || (unit >= 97 && unit <= 102))))) {
        throw const FormatException('Invalid artifact sha256');
      }
      _optionalString(artifact['relativePath']);
    }

    final backendById = {for (final backend in backends) backend.id: backend};
    for (final operation in operations) {
      final backendId = operation.backend;
      if (backendId != null && !backendById.containsKey(backendId)) {
        throw FormatException(
          'Operation "${operation.id}" references unknown backend "$backendId"',
        );
      }
      if (operation.isRunnable) {
        if (backendId == null) {
          throw FormatException(
            'Runnable operation "${operation.id}" must declare a backend',
          );
        }
        if (!backendById[backendId]!.available) {
          throw FormatException(
            'Runnable operation "${operation.id}" references backend '
            '"$backendId" that is not both linked and packaged',
          );
        }
      }
      if (operation.verified && !operation.isRunnable) {
        throw FormatException(
          'Operation "${operation.id}" cannot be verified unless runnable',
        );
      }
      if (operation.offline && !operation.isRunnable) {
        throw FormatException(
          'Operation "${operation.id}" cannot be offline-capable unless runnable',
        );
      }
      if (operation.streaming && !operation.isRunnable) {
        throw FormatException(
          'Operation "${operation.id}" cannot advertise streaming unless runnable',
        );
      }
    }

    return AqliEdgeCapabilityManifest(
      schemaVersion: version as int,
      runtime: Map<String, Object?>.from(runtime),
      target: Map<String, Object?>.from(target),
      formats: formats,
      backends: backends,
      operations: operations,
      artifacts: artifacts,
      models: models,
    );
  }

  factory AqliEdgeCapabilityManifest.fromLegacyProfile(
    AqliEdgeProfile profile,
  ) {
    final ids = <String>[
      if (profile.supportsFeature(AqliEdgeFeature.text)) 'text-generation',
      if (profile.supportsFeature(AqliEdgeFeature.speechToText) ||
          profile.supportsFeature(AqliEdgeFeature.whisper))
        'speech-to-text',
      if (profile.supportsFeature(AqliEdgeFeature.textToSpeech))
        'text-to-speech',
      if (profile.supportsFeature(AqliEdgeFeature.vision)) 'vision',
      if (profile.supportsFeature(AqliEdgeFeature.imageSegmentation))
        'image-segmentation',
      if (profile.supportsFeature(AqliEdgeFeature.multimodal)) 'multimodal',
    ];
    return AqliEdgeCapabilityManifest(
      schemaVersion: aqliEdgeCapabilitySchemaVersion,
      runtime: const {'name': 'aqli_edge', 'origin': 'legacy-profile'},
      target: {'platform': profile.runtimeTarget, 'abis': const <String>[]},
      formats: profile.formats
          .map((format) => {
                'id': format.value,
                'policy': 'execution-priority',
              })
          .toList(growable: false),
      backends: const [],
      operations: ids
          .map(
            (id) => AqliEdgeOperationCapability(
              id: id,
              declared: true,
              available: false,
              compatible: false,
              runnable: false,
              verified: false,
              offline: false,
              reason:
                  'Legacy profile declares this feature but has no execution evidence',
            ),
          )
          .toList(growable: false),
      isLegacyFallback: true,
    );
  }

  AqliEdgeOperationCapability? operation(String id) {
    for (final item in operations) {
      if (item.id == id) return item;
    }
    return null;
  }

  AqliEdgeModelCapabilityReadiness evaluateModelReadiness({
    required String modelId,
    required String operationId,
    required String platform,
    required String abi,
  }) {
    Map<String, Object?>? model;
    for (final candidate in models) {
      if (candidate['id'] == modelId) {
        model = candidate;
        break;
      }
    }
    final operationCapability = operation(operationId);
    final registryAvailable = schemaVersion == 2 && !isLegacyFallback;
    final modelRegistered = registryAvailable && model != null;
    final modelOperations = model == null
        ? const <String>[]
        : _stringList(model['operations'], 'model.operations');
    final declaredModelIds = operationCapability?.modelIds ?? const <String>[];
    final modelSupportsOperation = modelRegistered &&
        modelOperations.contains(operationId) &&
        (declaredModelIds.isEmpty || declaredModelIds.contains(modelId));

    final targetAbis = _stringList(target['abis'], 'target.abis');
    final targetCompatible =
        target['platform'] == platform && targetAbis.contains(abi);

    final modelFormat = model?['format'];
    final modelRuntime = model?['runtime'];
    final formatRegistered = formats.any(
      (format) =>
          format['id'] == modelFormat &&
          format['policy'] == 'execution-priority',
    );
    AqliEdgeBackendCapability? backend;
    for (final candidate in backends) {
      if (candidate.id == modelRuntime) {
        backend = candidate;
        break;
      }
    }
    final backendAvailable = backend?.available ?? false;
    final operationRunnable = operationCapability?.isRunnable == true &&
        operationCapability?.backend == modelRuntime;

    String? reason;
    if (!registryAvailable) {
      reason = 'Model registry is unavailable; schema v2 is required';
    } else if (!modelRegistered) {
      reason = 'Model "$modelId" is not registered';
    } else if (!modelSupportsOperation) {
      reason = 'Model "$modelId" does not declare operation "$operationId"';
    } else if (!targetCompatible) {
      reason = 'Manifest target does not match $platform/$abi';
    } else if (!formatRegistered) {
      reason = 'Model format is not registered for execution';
    } else if (!backendAvailable) {
      reason = 'Model runtime "$modelRuntime" is not linked and packaged';
    } else if (!operationRunnable) {
      reason = 'Operation "$operationId" is not runnable on model runtime "$modelRuntime"';
    }

    return AqliEdgeModelCapabilityReadiness(
      modelId: modelId,
      operationId: operationId,
      modelRegistered: modelRegistered,
      modelSupportsOperation: modelSupportsOperation,
      targetCompatible: targetCompatible,
      formatRegistered: formatRegistered,
      backendAvailable: backendAvailable,
      operationRunnable: operationRunnable,
      reason: reason,
    );
  }

  bool canRun(String id) => operation(id)?.isRunnable ?? false;
  bool isVerified(String id) => operation(id)?.isVerified ?? false;
  bool isOfflineCapable(String id) =>
      operation(id)?.isOfflineCapable ?? false;
}

void _allowKeys(
  Map<dynamic, dynamic> map,
  Set<String> allowed,
  String field,
) {
  for (final key in map.keys) {
    if (key is! String || !allowed.contains(key)) {
      throw FormatException('Unknown field in $field: $key');
    }
  }
}

void _requireOneOf(
  Map<dynamic, dynamic> map,
  String key,
  Set<String> allowed,
) {
  final value = _requiredString(map, key);
  if (!allowed.contains(value)) {
    throw FormatException('Unsupported $key value: $value');
  }
}

String _requiredString(Map<dynamic, dynamic> map, String key) {
  final value = _optionalString(map[key]);
  if (value == null) throw FormatException('Missing required string: $key');
  return value;
}

bool _requiredBool(Map<dynamic, dynamic> map, String key) {
  final value = map[key];
  if (value is! bool) {
    throw FormatException('Missing or invalid boolean: $key');
  }
  return value;
}

bool _optionalBool(
  Map<dynamic, dynamic> map,
  String key, {
  required bool defaultValue,
}) {
  final value = map[key];
  if (value == null) return defaultValue;
  if (value is! bool) throw FormatException('Invalid boolean: $key');
  return value;
}

String? _optionalString(Object? value) {
  if (value == null) return null;
  if (value is! String) throw const FormatException('Expected a string');
  final text = value.trim();
  return text.isEmpty ? null : text;
}

Map<dynamic, dynamic> _requiredMap(Map<dynamic, dynamic> map, String key) {
  final value = map[key];
  if (value is! Map) throw FormatException('Missing or invalid object: $key');
  return value;
}

List<String> _stringList(Object? value, String field) {
  if (value == null) return const [];
  if (value is! List || value.any((item) => item is! String)) {
    throw FormatException('Invalid string list: $field');
  }
  return value.cast<String>().toList(growable: false);
}

List<Map<String, Object?>> _mapList(Object? value, String field) {
  if (value is! List || value.any((item) => item is! Map)) {
    throw FormatException('Invalid object list: $field');
  }
  return value
      .cast<Map>()
      .map((item) => Map<String, Object?>.from(item))
      .toList(growable: false);
}

void _requireUniqueIds<T>(List<T> items, String field) {
  final ids = <String>{};
  for (final item in items) {
    final id = switch (item) {
      AqliEdgeBackendCapability value => value.id,
      AqliEdgeOperationCapability value => value.id,
      Map<String, Object?> value => _requiredString(value, 'id'),
      _ => throw FormatException('Unsupported item in $field'),
    };
    if (!ids.add(id)) throw FormatException('Duplicate id "$id" in $field');
  }
}
