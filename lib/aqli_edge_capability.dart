import 'aqli_edge_profile.dart';

const int aqliEdgeCapabilitySchemaVersion = 1;

class AqliEdgeBackendCapability {
  const AqliEdgeBackendCapability({required this.id, required this.linked, required this.packaged, required this.verified, this.version, this.accelerators = const []});
  final String id;
  final bool linked, packaged, verified;
  final String? version;
  final List<String> accelerators;
  bool get available => linked && packaged;
  factory AqliEdgeBackendCapability.fromMap(Map<dynamic, dynamic> map) => AqliEdgeBackendCapability(
    id: _requiredString(map, 'id'), linked: map['linked'] == true,
    packaged: map['packaged'] == true, verified: map['verified'] == true,
    version: _optionalString(map['version']), accelerators: _strings(map['accelerators']));
}

class AqliEdgeOperationCapability {
  const AqliEdgeOperationCapability({required this.id, required this.declared, required this.available, required this.compatible, required this.runnable, required this.verified, required this.offline, this.streaming = false, this.backend, this.modelIds = const [], this.reason});
  final String id;
  final bool declared, available, compatible, runnable, verified, offline, streaming;
  final String? backend, reason;
  final List<String> modelIds;
  bool get isRunnable => declared && available && compatible && runnable;
  bool get isVerified => isRunnable && verified;
  bool get isOfflineCapable => isRunnable && offline;
  factory AqliEdgeOperationCapability.fromMap(Map<dynamic, dynamic> map) => AqliEdgeOperationCapability(
    id: _requiredString(map, 'id'), declared: map['declared'] == true,
    available: map['available'] == true, compatible: map['compatible'] == true,
    runnable: map['runnable'] == true, verified: map['verified'] == true,
    offline: map['offline'] == true, streaming: map['streaming'] == true,
    backend: _optionalString(map['backend']), modelIds: _strings(map['modelIds']),
    reason: _optionalString(map['reason']));
}

class AqliEdgeCapabilityManifest {
  const AqliEdgeCapabilityManifest({required this.schemaVersion, required this.runtime, required this.target, required this.formats, required this.backends, required this.operations, this.artifacts = const [], this.isLegacyFallback = false});
  final int schemaVersion;
  final Map<String, Object?> runtime, target;
  final List<Map<String, Object?>> formats, artifacts;
  final List<AqliEdgeBackendCapability> backends;
  final List<AqliEdgeOperationCapability> operations;
  final bool isLegacyFallback;

  factory AqliEdgeCapabilityManifest.fromJsonMap(Map<dynamic, dynamic> map) {
    final version = map['schemaVersion'] is int ? map['schemaVersion'] as int : int.tryParse('${map['schemaVersion']}') ?? -1;
    if (version != aqliEdgeCapabilitySchemaVersion) throw FormatException('Unsupported Aqli Edge capability schema version: $version');
    final runtime = map['runtime'], target = map['target'];
    if (runtime is! Map || target is! Map || map['formats'] is! List || map['backends'] is! List || map['operations'] is! List) {
      throw const FormatException('Invalid Aqli Edge capability manifest structure');
    }
    return AqliEdgeCapabilityManifest(
      schemaVersion: version, runtime: Map<String,Object?>.from(runtime), target: Map<String,Object?>.from(target),
      formats: _mapList(map['formats']),
      backends: _mapList(map['backends']).map(AqliEdgeBackendCapability.fromMap).toList(growable:false),
      operations: _mapList(map['operations']).map(AqliEdgeOperationCapability.fromMap).toList(growable:false),
      artifacts: _mapList(map['artifacts']));
  }

  factory AqliEdgeCapabilityManifest.fromLegacyProfile(AqliEdgeProfile profile) {
    final ids = <String>[
      if (profile.supportsFeature(AqliEdgeFeature.text)) 'text-generation',
      if (profile.supportsFeature(AqliEdgeFeature.speechToText) || profile.supportsFeature(AqliEdgeFeature.whisper)) 'speech-to-text',
      if (profile.supportsFeature(AqliEdgeFeature.textToSpeech)) 'text-to-speech',
      if (profile.supportsFeature(AqliEdgeFeature.vision)) 'vision',
      if (profile.supportsFeature(AqliEdgeFeature.imageSegmentation)) 'image-segmentation',
      if (profile.supportsFeature(AqliEdgeFeature.multimodal)) 'multimodal',
    ];
    return AqliEdgeCapabilityManifest(
      schemaVersion: aqliEdgeCapabilitySchemaVersion,
      runtime: const {'name':'aqli_edge','origin':'legacy-profile'},
      target: {'platform':profile.runtimeTarget,'abis':const <String>[]},
      formats: profile.formats.map((f)=>{'id':f.value,'policy':'execution-priority'}).toList(growable:false),
      backends: const [],
      operations: ids.map((id)=>AqliEdgeOperationCapability(
        id:id, declared:true, available:false, compatible:false, runnable:false,
        verified:false, offline:false,
        reason:'Legacy profile declares this feature but has no execution evidence')).toList(growable:false),
      isLegacyFallback:true);
  }
  AqliEdgeOperationCapability? operation(String id) {
    for (final item in operations) { if (item.id == id) return item; }
    return null;
  }
  bool canRun(String id) => operation(id)?.isRunnable ?? false;
  bool isVerified(String id) => operation(id)?.isVerified ?? false;
  bool isOfflineCapable(String id) => operation(id)?.isOfflineCapable ?? false;
}
String _requiredString(Map<dynamic,dynamic> map,String key) {
  final value=_optionalString(map[key]);
  if(value==null) throw FormatException('Missing required string: $key');
  return value;
}
String? _optionalString(Object? value) {
  final text=value?.toString().trim();
  return text==null || text.isEmpty ? null : text;
}
List<String> _strings(Object? value) => value is Iterable ? value.map((v)=>v.toString()).toList(growable:false) : const [];
List<Map<String,Object?>> _mapList(Object? value) => value is Iterable ? value.whereType<Map>().map((v)=>Map<String,Object?>.from(v)).toList(growable:false) : const [];
