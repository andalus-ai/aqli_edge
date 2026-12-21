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

class AqliEdgeCapabilityManifest {
  const AqliEdgeCapabilityManifest({
    required this.schemaVersion,
    required this.runtime,
    required this.target,
    required this.formats,
    required this.backends,
    required this.operations,
    this.artifacts = const [],
    this.isLegacyFallback = false,
  });

  final int schemaVersion;
  final Map<String, Object?> runtime;
  final Map<String, Object?> target;
  final List<Map<String, Object?>> formats;
  final List<Map<String, Object?>> artifacts;
  final List<AqliEdgeBackendCapability> backends;
  final List<AqliEdgeOperationCapability> operations;
  final bool isLegacyFallback;

  factory AqliEdgeCapabilityManifest.fromJsonMap(Map<dynamic, dynamic> map) {
    final version = map['schemaVersion'];
    if (version != aqliEdgeCapabilitySchemaVersion) {
      throw FormatException(
        'Unsupported Aqli Edge capability schema version: $version',
      );
    }

    final runtime = _requiredMap(map, 'runtime');
    final target = _requiredMap(map, 'target');
    _requiredString(runtime, 'name');
    _requiredString(target, 'platform');

    final formats = _mapList(map['formats'], 'formats');
    final backends = _mapList(map['backends'], 'backends')
        .map(AqliEdgeBackendCapability.fromMap)
        .toList(growable: false);
    final operations = _mapList(map['operations'], 'operations')
        .map(AqliEdgeOperationCapability.fromMap)
        .toList(growable: false);
    final artifacts = _mapList(map['artifacts'] ?? const [], 'artifacts');

    _requireUniqueIds(formats, 'formats');
    _requireUniqueIds(backends, 'backends');
    _requireUniqueIds(operations, 'operations');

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

  bool canRun(String id) => operation(id)?.isRunnable ?? false;
  bool isVerified(String id) => operation(id)?.isVerified ?? false;
  bool isOfflineCapable(String id) =>
      operation(id)?.isOfflineCapable ?? false;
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
