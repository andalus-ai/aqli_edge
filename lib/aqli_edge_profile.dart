enum AqliEdgeModelFormat {
  litert('litert'),
  onnx('onnx');

  const AqliEdgeModelFormat(this.value);

  final String value;

  static AqliEdgeModelFormat? fromValue(Object? value) {
    final normalized = value?.toString().trim().toLowerCase();
    for (final format in values) {
      if (format.value == normalized) {
        return format;
      }
    }
    return null;
  }

  static AqliEdgeModelFormat? fromPath(String path) {
    final lower = path.trim().toLowerCase();
    if (lower.endsWith('.onnx')) {
      return onnx;
    }
    if (lower.endsWith('.litertlm') ||
        lower.endsWith('.litert') ||
        lower.endsWith('.tflite') ||
        lower.endsWith('.task')) {
      return litert;
    }
    return null;
  }
}

const List<String> defaultAqliEdgeModelSidecarFiles = [
  'tokenizer.json',
  'tokenizer_config.json',
  'special_tokens_map.json',
  'generation_config.json',
  'config.json',
];

enum AqliEdgeFeature {
  text('text'),
  nlp('nlp'),
  ml('ml'),
  speechToText('speech-to-text'),
  whisper('whisper'),
  textToSpeech('tts'),
  imageSegmentation('image-segmentation'),
  videoSegmentation('video-segmentation'),
  vision('vision'),
  multimodal('multimodal');

  const AqliEdgeFeature(this.value);

  final String value;

  static AqliEdgeFeature? fromValue(Object? value) {
    final normalized = value?.toString().trim().toLowerCase();
    for (final feature in values) {
      if (feature.value == normalized) {
        return feature;
      }
    }
    return null;
  }
}

enum AqliEdgeRuntimeExecutionMode {
  nativeBridge('native-bridge'),
  cli('cli'),
  jvm('jvm'),
  unknown('unknown');

  const AqliEdgeRuntimeExecutionMode(this.value);

  final String value;
}

enum AqliEdgeNativeOperationMode {
  text('text'),
  textToSpeech('tts'),
  speechToText('stt'),
  vision('vision'),
  imageSegmentation('image-segmentation');

  const AqliEdgeNativeOperationMode(this.value);

  final String value;

  static AqliEdgeNativeOperationMode fromValue(Object? value) {
    if (value is AqliEdgeNativeOperationMode) {
      return value;
    }
    final normalized = value?.toString().trim().toLowerCase();
    switch (normalized) {
      case 'tts':
      case 'text-to-speech':
      case 'speech':
      case 'audio':
        return textToSpeech;
      case 'stt':
      case 'speech-to-text':
      case 'transcribe':
      case 'transcription':
      case 'whisper':
        return speechToText;
      case 'vision':
      case 'image':
      case 'image-understanding':
      case 'image-to-text':
        return vision;
      case 'image-segmentation':
      case 'segmentation':
      case 'segment-image':
      case 'image-segment':
        return imageSegmentation;
      default:
        return text;
    }
  }

  String get label {
    return switch (this) {
      AqliEdgeNativeOperationMode.text => 'text',
      AqliEdgeNativeOperationMode.textToSpeech => 'tts',
      AqliEdgeNativeOperationMode.speechToText => 'stt',
      AqliEdgeNativeOperationMode.vision => 'vision',
      AqliEdgeNativeOperationMode.imageSegmentation => 'image segmentation',
    };
  }

  String get requiredFeature {
    return switch (this) {
      AqliEdgeNativeOperationMode.text => 'text',
      AqliEdgeNativeOperationMode.textToSpeech => 'tts',
      AqliEdgeNativeOperationMode.speechToText => 'speech-to-text',
      AqliEdgeNativeOperationMode.vision => 'vision',
      AqliEdgeNativeOperationMode.imageSegmentation => 'image-segmentation',
    };
  }
}

class AqliEdgeProfile {
  const AqliEdgeProfile({
    this.runtimeTarget = 'mobile',
    this.pluginPath = '.',
    this.formats = const {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
    this.features = const {
      AqliEdgeFeature.text,
      AqliEdgeFeature.speechToText,
      AqliEdgeFeature.vision,
    },
    this.modelSidecarFiles = defaultAqliEdgeModelSidecarFiles,
  });

  factory AqliEdgeProfile.fromMap(Map<dynamic, dynamic> map) {
    return AqliEdgeProfile(
      runtimeTarget: map['runtimeTarget']?.toString() ?? 'mobile',
      pluginPath: map['pluginPath']?.toString() ?? '.',
      formats: _parseFormats(map['formats'] ?? map['modelFormats']),
      features: _parseFeatures(map['features'] ?? map['mobileFeatures']),
      modelSidecarFiles: _parseModelSidecarFiles(map['modelSidecarFiles']),
    );
  }

  static const mobileDefault = AqliEdgeProfile();

  final String runtimeTarget;
  final String pluginPath;
  final Set<AqliEdgeModelFormat> formats;
  final Set<AqliEdgeFeature> features;
  final List<String> modelSidecarFiles;

  bool supportsFormat(AqliEdgeModelFormat format) => formats.contains(format);

  bool supportsFeature(AqliEdgeFeature feature) => features.contains(feature);

  Map<String, Object> toMap() {
    return {
      'runtimeTarget': runtimeTarget,
      'pluginPath': pluginPath,
      'modelFormats': formats.map((format) => format.value).toList(),
      'mobileFeatures': features.map((feature) => feature.value).toList(),
      'modelSidecarFiles': modelSidecarFiles,
    };
  }

  static Set<AqliEdgeModelFormat> _parseFormats(Object? value) {
    final values = _parseValues(value).toList(growable: false);
    if (values.isEmpty) {
      return mobileDefault.formats;
    }
    final formats = values
        .map(AqliEdgeModelFormat.fromValue)
        .toList(growable: false);
    if (formats.any((format) => format == null)) {
      throw FormatException('Profile contains an unsupported model format');
    }
    return Set.unmodifiable(formats.cast<AqliEdgeModelFormat>());
  }

  static Set<AqliEdgeFeature> _parseFeatures(Object? value) {
    final features = _parseValues(
      value,
    ).map(AqliEdgeFeature.fromValue).whereType<AqliEdgeFeature>().toSet();
    if (features.isEmpty) {
      return mobileDefault.features;
    }
    return Set.unmodifiable(features);
  }

  static List<String> _parseModelSidecarFiles(Object? value) {
    final files = _parseValues(value)
        .map((file) => file.toString().trim())
        .where((file) => file.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (files.isEmpty) {
      return defaultAqliEdgeModelSidecarFiles;
    }
    return List.unmodifiable(files);
  }

  static Iterable<Object?> _parseValues(Object? value) {
    if (value is Iterable) {
      return value;
    }
    if (value is String) {
      return value
          .split(',')
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty);
    }
    return const [];
  }
}

class AqliEdgeInvalidNativeLibrary {
  const AqliEdgeInvalidNativeLibrary({
    required this.label,
    required this.path,
    required this.kind,
  });

  factory AqliEdgeInvalidNativeLibrary.fromMap(Map<dynamic, dynamic> map) {
    return AqliEdgeInvalidNativeLibrary(
      label: map['label']?.toString() ?? 'native',
      path: map['path']?.toString() ?? '',
      kind: map['kind']?.toString() ?? 'unknown',
    );
  }

  final String label;
  final String path;
  final String kind;

  bool matchesFormat(AqliEdgeModelFormat format) {
    final haystack = '$label $path'.toLowerCase();
    final needles = switch (format) {
      AqliEdgeModelFormat.litert => const [
        'litert',
        'tensorflowlite',
        'tflite',
      ],
      AqliEdgeModelFormat.onnx => const ['onnx'],
    };
    return needles.any(haystack.contains);
  }

  Map<String, Object> toMap() {
    return {'label': label, 'path': path, 'kind': kind};
  }
}

/// Describes the direct Dart FFI model cache used by host and desktop fallback paths.
class AqliEdgeNativeModelCacheInfo {
  const AqliEdgeNativeModelCacheInfo({
    this.hasOpenModel = false,
    this.format,
    this.modelPath,
    this.openCount = 0,
    this.cacheHitCount = 0,
    this.releaseCount = 0,
  });

  factory AqliEdgeNativeModelCacheInfo.fromMap(Object? source) {
    if (source is! Map) {
      return const AqliEdgeNativeModelCacheInfo();
    }
    return AqliEdgeNativeModelCacheInfo(
      hasOpenModel: _parseBool(source['hasOpenModel']),
      format: _parseNullableString(source['format']),
      modelPath: _parseNullableString(source['modelPath']),
      openCount: _parseInt(source['openCount']),
      cacheHitCount: _parseInt(source['cacheHitCount']),
      releaseCount: _parseInt(source['releaseCount']),
    );
  }

  final bool hasOpenModel;
  final String? format;
  final String? modelPath;
  final int openCount;
  final int cacheHitCount;
  final int releaseCount;

  bool get hasActivity =>
      hasOpenModel || openCount > 0 || cacheHitCount > 0 || releaseCount > 0;

  bool matches(String format, String modelPath) {
    return hasOpenModel && this.format == format && this.modelPath == modelPath;
  }

  Map<String, Object?> toMap() {
    return {
      'hasOpenModel': hasOpenModel,
      'format': format,
      'modelPath': modelPath,
      'openCount': openCount,
      'cacheHitCount': cacheHitCount,
      'releaseCount': releaseCount,
    };
  }

  static bool _parseBool(Object? value) {
    if (value is bool) {
      return value;
    }
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }

  static int _parseInt(Object? value) {
    if (value is int) {
      return value;
    }
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String? _parseNullableString(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) {
      return null;
    }
    return text;
  }
}

class AqliEdgeNativeRuntimeInfo {
  const AqliEdgeNativeRuntimeInfo({
    required this.runtime,
    required this.version,
    required this.host,
    required this.buildProfile,
    required this.libraryPath,
    required this.headerPath,
    required this.formats,
    required this.features,
    this.runtimeOrigin = 'aqli-builder-native-c',
    this.runtimeIntegration = 'flutter-method-channel-ffi-native-c',
    this.aqliRelationship = 'generated-by-aqli-builder',
    this.usesAqliCli = false,
    this.usesAqliJvmRuntime = false,
    this.nativeLibraryName = '',
    this.runtimeLoadError = '',
    this.compiled = false,
    this.runtimeExportsVerified = false,
    this.runtimeExportSymbolCount = 0,
    this.macosDeploymentTarget = '',
    this.litertRuntimeLinked = false,
    this.litertTextGenerationRunnable = false,
    this.onnxRuntimeLinked = false,
    this.onnxTextGenerationRunnable = false,
    this.androidBridgeRuntimePackaged = false,
    this.androidRuntimeExportsVerified = false,
    this.androidRuntimeExportLibraryCount = 0,
    this.androidAbis = const [],
    this.androidPlatform = '',
    this.androidNdkToolchainFile = '',
    this.androidBridgeRuntimeError = '',
    this.androidLiteRtRuntimePackaged = false,
    this.androidOnnxRuntimePackaged = false,
    this.invalidNativeLibraries = const [],
    this.optionalInvalidNativeLibraries = const [],
    this.modelSidecarFiles = defaultAqliEdgeModelSidecarFiles,
    this.ffiModelCache = const AqliEdgeNativeModelCacheInfo(),
  });

  factory AqliEdgeNativeRuntimeInfo.fromMap(Map<dynamic, dynamic> map) {
    final formats = AqliEdgeProfile.fromMap({
      'modelFormats': map['modelFormats'] ?? map['formats'],
    }).formats;
    final features = AqliEdgeProfile.fromMap({
      'mobileFeatures': map['mobileFeatures'] ?? map['features'],
    }).features;

    return AqliEdgeNativeRuntimeInfo(
      runtime: map['runtime']?.toString() ?? 'aqli_edge_native',
      version: map['version']?.toString() ?? '0.1.0',
      host: map['host']?.toString() ?? 'unknown',
      buildProfile: map['buildProfile']?.toString() ?? 'snapshot',
      libraryPath: map['libraryPath']?.toString() ?? '',
      headerPath: map['headerPath']?.toString() ?? '',
      formats: formats,
      features: features,
      runtimeOrigin:
          map['runtimeOrigin']?.toString() ?? 'aqli-builder-native-c',
      runtimeIntegration:
          map['runtimeIntegration']?.toString() ??
          'flutter-method-channel-ffi-native-c',
      aqliRelationship:
          map['aqliRelationship']?.toString() ?? 'generated-by-aqli-builder',
      usesAqliCli: _parseBool(map['usesAqliCli']),
      usesAqliJvmRuntime: _parseBool(map['usesAqliJvmRuntime']),
      nativeLibraryName: map['nativeLibraryName']?.toString() ?? '',
      runtimeLoadError: map['runtimeLoadError']?.toString() ?? '',
      compiled: map.containsKey('compiled')
          ? _parseBool(map['compiled'])
          : (map['libraryPath']?.toString().isNotEmpty ?? false),
      runtimeExportsVerified: _parseBool(map['runtimeExportsVerified']),
      runtimeExportSymbolCount: _parseInt(map['runtimeExportSymbolCount']),
      macosDeploymentTarget: map['macosDeploymentTarget']?.toString() ?? '',
      litertRuntimeLinked: _parseBool(map['litertRuntimeLinked']),
      litertTextGenerationRunnable: _parseBool(
        map['litertTextGenerationRunnable'],
      ),
      onnxRuntimeLinked: _parseBool(map['onnxRuntimeLinked']),
      onnxTextGenerationRunnable: _parseBool(map['onnxTextGenerationRunnable']),
      androidBridgeRuntimePackaged: _parseBool(
        map['androidBridgeRuntimePackaged'],
      ),
      androidRuntimeExportsVerified: _parseBool(
        map['androidRuntimeExportsVerified'],
      ),
      androidRuntimeExportLibraryCount: _parseInt(
        map['androidRuntimeExportLibraryCount'],
      ),
      androidAbis: _parseStringList(map['androidAbis']),
      androidPlatform: map['androidPlatform']?.toString() ?? '',
      androidNdkToolchainFile: map['androidNdkToolchainFile']?.toString() ?? '',
      androidBridgeRuntimeError:
          map['androidBridgeRuntimeError']?.toString() ?? '',
      androidLiteRtRuntimePackaged: _parseBool(
        map['androidLiteRtRuntimePackaged'],
      ),
      androidOnnxRuntimePackaged: _parseBool(map['androidOnnxRuntimePackaged']),
      invalidNativeLibraries: _parseInvalidNativeLibraries(
        map['invalidNativeLibraries'],
      ),
      optionalInvalidNativeLibraries: _parseInvalidNativeLibraries(
        map['optionalInvalidNativeLibraries'],
      ),
      modelSidecarFiles: AqliEdgeProfile._parseModelSidecarFiles(
        map['modelSidecarFiles'],
      ),
      ffiModelCache: AqliEdgeNativeModelCacheInfo.fromMap(map['ffiModelCache']),
    );
  }

  final String runtime;
  final String version;
  final String host;
  final String buildProfile;
  final String libraryPath;
  final String headerPath;
  final Set<AqliEdgeModelFormat> formats;
  final Set<AqliEdgeFeature> features;
  final String runtimeOrigin;
  final String runtimeIntegration;
  final String aqliRelationship;
  final bool usesAqliCli;
  final bool usesAqliJvmRuntime;
  final String nativeLibraryName;
  final String runtimeLoadError;
  final bool compiled;
  final bool runtimeExportsVerified;
  final int runtimeExportSymbolCount;
  final String macosDeploymentTarget;
  final bool litertRuntimeLinked;
  final bool litertTextGenerationRunnable;
  final bool onnxRuntimeLinked;
  final bool onnxTextGenerationRunnable;
  final bool androidBridgeRuntimePackaged;
  final bool androidRuntimeExportsVerified;
  final int androidRuntimeExportLibraryCount;
  final List<String> androidAbis;
  final String androidPlatform;
  final String androidNdkToolchainFile;
  final String androidBridgeRuntimeError;
  final bool androidLiteRtRuntimePackaged;
  final bool androidOnnxRuntimePackaged;
  final List<AqliEdgeInvalidNativeLibrary> invalidNativeLibraries;
  final List<AqliEdgeInvalidNativeLibrary> optionalInvalidNativeLibraries;
  final List<String> modelSidecarFiles;
  final AqliEdgeNativeModelCacheInfo ffiModelCache;

  bool get hasInvalidNativeLibraries => invalidNativeLibraries.isNotEmpty;

  bool get hasOptionalInvalidNativeLibraries =>
      optionalInvalidNativeLibraries.isNotEmpty;

  bool get hasRuntimeLoadError => runtimeLoadError.trim().isNotEmpty;

  bool supportsFormat(AqliEdgeModelFormat format) => formats.contains(format);

  bool supportsFeature(AqliEdgeFeature feature) => features.contains(feature);

  AqliEdgeRuntimeExecutionMode get runtimeExecutionMode {
    if (usesAqliCli) {
      return AqliEdgeRuntimeExecutionMode.cli;
    }
    if (usesAqliJvmRuntime) {
      return AqliEdgeRuntimeExecutionMode.jvm;
    }

    final origin = runtimeOrigin.toLowerCase();
    final integration = runtimeIntegration.toLowerCase();
    if (origin.contains('native') || integration.contains('native')) {
      return AqliEdgeRuntimeExecutionMode.nativeBridge;
    }
    return AqliEdgeRuntimeExecutionMode.unknown;
  }

  bool get usesNativeEdgeRuntime =>
      runtimeExecutionMode == AqliEdgeRuntimeExecutionMode.nativeBridge;

  bool get usesAqliHostedRuntime =>
      runtimeExecutionMode == AqliEdgeRuntimeExecutionMode.cli ||
      runtimeExecutionMode == AqliEdgeRuntimeExecutionMode.jvm;

  String? get nativeBridgeBlockReason {
    switch (runtimeExecutionMode) {
      case AqliEdgeRuntimeExecutionMode.nativeBridge:
        if (!compiled && hasRuntimeLoadError) {
          final detail = runtimeLoadError.trim();
          return 'Native runtime library is not loaded: $detail';
        }
        return null;
      case AqliEdgeRuntimeExecutionMode.cli:
        return 'Runtime is using the Aqli CLI instead of the native edge bridge';
      case AqliEdgeRuntimeExecutionMode.jvm:
        return 'Runtime is using the Aqli JVM runtime instead of the native edge bridge';
      case AqliEdgeRuntimeExecutionMode.unknown:
        return 'Runtime execution mode is unknown';
    }
  }

  AqliEdgeNativeRuntimeContract get nativeEdgeContract {
    return AqliEdgeNativeRuntimeContract(info: this);
  }

  AqliEdgeNativeFormatContract formatContractFor(
    AqliEdgeModelFormat format,
    Iterable<AqliEdgeNativeDelegate> delegates,
  ) {
    return AqliEdgeNativeFormatContract(
      info: this,
      format: format,
      delegates: delegates.toList(growable: false),
    );
  }

  AqliEdgeNativeModeContract modeContractFor(
    AqliEdgeModelFormat format,
    Object? mode,
    Iterable<AqliEdgeNativeDelegate> delegates,
  ) {
    return formatContractFor(format, delegates).modeContractFor(mode);
  }

  AqliEdgeNativeOperationRequestContract operationRequestContractFor(
    AqliEdgeOperationRequest request,
    Iterable<AqliEdgeNativeDelegate> delegates,
  ) {
    return modeContractFor(
      request.format,
      request.mode,
      delegates,
    ).operationRequestContractFor(request);
  }

  @Deprecated(
    'Use operationRequestContractFor; native requests now cover text, TTS, and STT.',
  )
  AqliEdgeNativeTextRequestContract textRequestContractFor(
    AqliEdgeOperationRequest request,
    Iterable<AqliEdgeNativeDelegate> delegates,
  ) {
    return operationRequestContractFor(request, delegates);
  }

  bool hasInvalidNativeLibrariesForFormat(AqliEdgeModelFormat format) {
    return invalidNativeLibrariesForFormat(format).isNotEmpty;
  }

  List<AqliEdgeInvalidNativeLibrary> invalidNativeLibrariesForFormat(
    AqliEdgeModelFormat format,
  ) {
    if (invalidNativeLibraries.isEmpty) {
      return const [];
    }
    return invalidNativeLibraries
        .where((library) => library.matchesFormat(format))
        .toList(growable: false);
  }

  List<AqliEdgeInvalidNativeLibrary> optionalInvalidNativeLibrariesForFormat(
    AqliEdgeModelFormat format,
  ) {
    if (optionalInvalidNativeLibraries.isEmpty) {
      return const [];
    }
    return optionalInvalidNativeLibraries
        .where((library) => library.matchesFormat(format))
        .toList(growable: false);
  }

  bool runtimeLinkedForFormat(AqliEdgeModelFormat format) {
    switch (format) {
      case AqliEdgeModelFormat.litert:
        return litertRuntimeLinked;
      case AqliEdgeModelFormat.onnx:
        return onnxRuntimeLinked;
    }
  }

  bool textGenerationRunnableForFormat(AqliEdgeModelFormat format) {
    switch (format) {
      case AqliEdgeModelFormat.litert:
        return litertTextGenerationRunnable;
      case AqliEdgeModelFormat.onnx:
        return onnxTextGenerationRunnable;
    }
  }

  bool androidRuntimePackagedForFormat(AqliEdgeModelFormat format) {
    switch (format) {
      case AqliEdgeModelFormat.litert:
        return androidLiteRtRuntimePackaged;
      case AqliEdgeModelFormat.onnx:
        return androidOnnxRuntimePackaged;
    }
  }

  Map<String, Object> toMap() {
    return {
      'runtime': runtime,
      'version': version,
      'host': host,
      'buildProfile': buildProfile,
      'libraryPath': libraryPath,
      'headerPath': headerPath,
      'modelFormats': formats.map((format) => format.value).toList(),
      'mobileFeatures': features.map((feature) => feature.value).toList(),
      'runtimeOrigin': runtimeOrigin,
      'runtimeIntegration': runtimeIntegration,
      'aqliRelationship': aqliRelationship,
      'runtimeExecutionMode': runtimeExecutionMode.value,
      'usesAqliCli': usesAqliCli,
      'usesAqliJvmRuntime': usesAqliJvmRuntime,
      'nativeLibraryName': nativeLibraryName,
      'runtimeLoadError': runtimeLoadError,
      'compiled': compiled,
      'runtimeExportsVerified': runtimeExportsVerified,
      'runtimeExportSymbolCount': runtimeExportSymbolCount,
      'macosDeploymentTarget': macosDeploymentTarget,
      'litertRuntimeLinked': litertRuntimeLinked,
      'litertTextGenerationRunnable': litertTextGenerationRunnable,
      'onnxRuntimeLinked': onnxRuntimeLinked,
      'onnxTextGenerationRunnable': onnxTextGenerationRunnable,
      'androidBridgeRuntimePackaged': androidBridgeRuntimePackaged,
      'androidRuntimeExportsVerified': androidRuntimeExportsVerified,
      'androidRuntimeExportLibraryCount': androidRuntimeExportLibraryCount,
      'androidAbis': androidAbis,
      'androidPlatform': androidPlatform,
      'androidNdkToolchainFile': androidNdkToolchainFile,
      'androidBridgeRuntimeError': androidBridgeRuntimeError,
      'androidLiteRtRuntimePackaged': androidLiteRtRuntimePackaged,
      'androidOnnxRuntimePackaged': androidOnnxRuntimePackaged,
      'invalidNativeLibraries': invalidNativeLibraries
          .map((library) => library.toMap())
          .toList(),
      'optionalInvalidNativeLibraries': optionalInvalidNativeLibraries
          .map((library) => library.toMap())
          .toList(),
      'modelSidecarFiles': modelSidecarFiles,
      'ffiModelCache': ffiModelCache.toMap(),
    };
  }

  static bool _parseBool(Object? value) {
    if (value is bool) {
      return value;
    }
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }

  static int _parseInt(Object? value) {
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static List<String> _parseStringList(Object? value) {
    if (value is Iterable) {
      return List.unmodifiable(
        value
            .map((entry) => entry.toString().trim())
            .where((entry) => entry.isNotEmpty),
      );
    }
    final raw = value?.toString().trim();
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    return List.unmodifiable(
      raw
          .split(',')
          .map((entry) => entry.trim())
          .where((entry) => entry.isNotEmpty),
    );
  }

  static List<AqliEdgeInvalidNativeLibrary> _parseInvalidNativeLibraries(
    Object? value,
  ) {
    if (value is! Iterable) {
      return const [];
    }
    return List.unmodifiable(
      value
          .whereType<Map>()
          .map(AqliEdgeInvalidNativeLibrary.fromMap)
          .where((library) => library.path.isNotEmpty),
    );
  }
}

class AqliEdgeNativeRuntimeContract {
  const AqliEdgeNativeRuntimeContract({required this.info});

  final AqliEdgeNativeRuntimeInfo info;

  AqliEdgeRuntimeExecutionMode get mode => info.runtimeExecutionMode;

  bool get satisfied => info.nativeBridgeBlockReason == null;

  String? get blockReason => info.nativeBridgeBlockReason;

  String get summary {
    final reason = blockReason;
    if (reason == null) {
      return 'native bridge ready';
    }
    return 'blocked: $reason';
  }

  Map<String, Object?> toMap() {
    return {
      'satisfied': satisfied,
      'mode': mode.value,
      'blockReason': blockReason,
      'summary': summary,
      'runtime': info.runtime,
      'version': info.version,
      'host': info.host,
      'buildProfile': info.buildProfile,
      'runtimeOrigin': info.runtimeOrigin,
      'runtimeIntegration': info.runtimeIntegration,
      'aqliRelationship': info.aqliRelationship,
      'usesAqliCli': info.usesAqliCli,
      'usesAqliJvmRuntime': info.usesAqliJvmRuntime,
      'compiled': info.compiled,
      'nativeLibraryName': info.nativeLibraryName,
      'runtimeLoadError': info.runtimeLoadError,
    };
  }
}

class AqliEdgeNativeFormatContract {
  const AqliEdgeNativeFormatContract({
    required this.info,
    required this.format,
    this.delegates = const [],
  });

  final AqliEdgeNativeRuntimeInfo info;
  final AqliEdgeModelFormat format;
  final List<AqliEdgeNativeDelegate> delegates;

  String get label {
    switch (format) {
      case AqliEdgeModelFormat.litert:
        return 'LiteRT';
      case AqliEdgeModelFormat.onnx:
        return 'ONNX';
    }
  }

  AqliEdgeNativeRuntimeContract get runtimeContract => info.nativeEdgeContract;

  AqliEdgeNativeDelegate? get delegate {
    for (final delegate in delegates) {
      if (delegate.matchesFormat(format)) {
        return delegate;
      }
    }
    return null;
  }

  bool get profileSupportsFormat => info.supportsFormat(format);

  bool get runtimeLinked => info.runtimeLinkedForFormat(format);

  bool get textGenerationRunnable =>
      info.textGenerationRunnableForFormat(format);

  bool get androidRuntimePackaged =>
      info.androidRuntimePackagedForFormat(format);

  List<AqliEdgeInvalidNativeLibrary> get invalidNativeLibraries {
    return info.invalidNativeLibrariesForFormat(format);
  }

  bool get hasInvalidNativeLibraries => invalidNativeLibraries.isNotEmpty;

  bool get delegateReported => delegate != null;

  String get delegateName => delegate?.name ?? '';

  bool get delegateLinked => delegate?.linked ?? false;

  bool get delegateRunnable => delegate?.runnable ?? false;

  bool get satisfied => blockReason == null;

  AqliEdgeNativeModeContract modeContractFor(Object? mode) {
    return AqliEdgeNativeModeContract(
      formatContract: this,
      mode: AqliEdgeNativeOperationMode.fromValue(mode),
    );
  }

  String? get blockReason {
    final runtimeBlockReason = runtimeContract.blockReason;
    if (runtimeBlockReason != null) {
      return runtimeBlockReason;
    }
    if (!profileSupportsFormat) {
      return 'Format ${format.value} is not enabled in this mobile runtime profile';
    }
    if (invalidNativeLibraries.isNotEmpty) {
      final library = invalidNativeLibraries.first;
      return 'Replace invalid $label native library ${_fileName(library.path)}';
    }
    final currentDelegate = delegate;
    if (currentDelegate == null) {
      return '$label native delegate was not reported';
    }
    if (!runtimeLinked || !currentDelegate.linked) {
      return '$label native runtime is not linked';
    }
    return null;
  }

  String? get textGenerationBlockReason {
    final baseBlockReason = blockReason;
    if (baseBlockReason != null) {
      return baseBlockReason;
    }
    if (!textGenerationRunnable) {
      return 'Native $label text generation is not runnable yet';
    }
    return null;
  }

  List<String> get summaryParts {
    final currentDelegate = delegate;
    return [
      '$label ${profileSupportsFormat ? 'supported' : 'not in profile'}',
      'runtime ${_linkedLabel(runtimeLinked)}',
      if (currentDelegate == null)
        'delegate not reported'
      else
        'delegate ${_delegateState(currentDelegate)}',
      'native text ${_runnableLabel(textGenerationRunnable)}',
      if (invalidNativeLibraries.isNotEmpty)
        'invalid ${_fileName(invalidNativeLibraries.first.path)}',
    ];
  }

  String get summary {
    final reason = blockReason;
    if (reason != null) {
      return 'blocked: $reason';
    }
    return summaryParts.join(', ');
  }

  String get nextStep {
    final runtimeBlockReason = runtimeContract.blockReason;
    if (runtimeBlockReason != null) {
      return '$runtimeBlockReason. Rebuild mobile runtime and reload the Flutter plugin.';
    }
    if (!profileSupportsFormat) {
      return 'Run the mobile builder with ${format.value} enabled';
    }
    if (invalidNativeLibraries.isNotEmpty) {
      final fileName = _fileName(invalidNativeLibraries.first.path);
      return 'Replace invalid $label native library $fileName, then rerun ./scripts/run-build-mobile.sh';
    }
    if (delegate == null) {
      return 'Rebuild mobile runtime; $label delegate was not reported';
    }
    if (!runtimeLinked || !delegateLinked) {
      return 'Package and link the $label native runtime, then rerun ./scripts/run-build-mobile.sh';
    }
    if (!delegateRunnable) {
      return 'Probe a model; adapter diagnostics will show the remaining $label work';
    }
    if (!textGenerationRunnable) {
      return 'Native $label runtime is linked; text generation still needs adapter work';
    }
    return 'Probe or run the selected model';
  }

  Map<String, Object?> toMap() {
    return {
      'satisfied': satisfied,
      'format': format.value,
      'label': label,
      'blockReason': blockReason,
      'textGenerationBlockReason': textGenerationBlockReason,
      'summary': summary,
      'nextStep': nextStep,
      'profileSupportsFormat': profileSupportsFormat,
      'runtimeLinked': runtimeLinked,
      'textGenerationRunnable': textGenerationRunnable,
      'androidRuntimePackaged': androidRuntimePackaged,
      'delegateReported': delegateReported,
      'delegateLinked': delegateLinked,
      'delegateRunnable': delegateRunnable,
      'delegateName': delegate?.name,
      'invalidNativeLibraries': invalidNativeLibraries
          .map((library) => library.toMap())
          .toList(),
      'runtimeContract': runtimeContract.toMap(),
    };
  }

  static String _delegateState(AqliEdgeNativeDelegate delegate) {
    if (delegate.runnable) {
      return 'runnable';
    }
    if (delegate.linked) {
      return 'linked/not runnable';
    }
    return 'missing';
  }

  static String _fileName(String path) {
    if (path.isEmpty) {
      return 'unknown';
    }
    return path.split(RegExp(r'[/\\]')).last;
  }

  static String _linkedLabel(bool linked) => linked ? 'linked' : 'missing';

  static String _runnableLabel(bool runnable) =>
      runnable ? 'runnable' : 'not runnable';
}

class AqliEdgeNativeModeContract {
  const AqliEdgeNativeModeContract({
    required this.formatContract,
    required this.mode,
  });

  final AqliEdgeNativeFormatContract formatContract;
  final AqliEdgeNativeOperationMode mode;

  AqliEdgeNativeRuntimeInfo get info => formatContract.info;

  AqliEdgeModelFormat get format => formatContract.format;

  String get label => formatContract.label;

  bool get isText => mode == AqliEdgeNativeOperationMode.text;

  bool get isTextToSpeech => mode == AqliEdgeNativeOperationMode.textToSpeech;

  bool get isSpeechToText => mode == AqliEdgeNativeOperationMode.speechToText;

  bool get isVision => mode == AqliEdgeNativeOperationMode.vision;

  bool get isImageSegmentation =>
      mode == AqliEdgeNativeOperationMode.imageSegmentation;

  bool get requiresRunnableDelegate => !isText;

  bool get profileSupportsFeature {
    final feature = AqliEdgeFeature.fromValue(mode.requiredFeature);
    return feature != null && info.supportsFeature(feature);
  }

  bool get satisfied => blockReason == null;

  AqliEdgeNativeOperationRequestContract operationRequestContractFor(
    AqliEdgeOperationRequest request,
  ) {
    return AqliEdgeNativeOperationRequestContract(
      modeContract: this,
      request: request,
    );
  }

  @Deprecated(
    'Use operationRequestContractFor; native requests now cover text, TTS, and STT.',
  )
  AqliEdgeNativeTextRequestContract textRequestContractFor(
    AqliEdgeOperationRequest request,
  ) {
    return operationRequestContractFor(request);
  }

  String? get blockReason {
    final formatBlockReason = formatContract.blockReason;
    if (formatBlockReason != null) {
      return formatBlockReason;
    }
    if (!profileSupportsFeature) {
      return 'Feature ${mode.requiredFeature} is not enabled in this mobile runtime profile';
    }
    if (isTextToSpeech && format != AqliEdgeModelFormat.onnx) {
      return 'Switch to an ONNX TTS model for audio output';
    }
    if (requiresRunnableDelegate && !formatContract.delegateRunnable) {
      return 'Native $label ${mode.label} adapter is not runnable yet';
    }
    return null;
  }

  String? get textGenerationBlockReason {
    final baseBlockReason = blockReason;
    if (baseBlockReason != null) {
      return baseBlockReason;
    }
    if (isText && !formatContract.textGenerationRunnable) {
      return 'Native $label text generation is not runnable yet';
    }
    return null;
  }

  List<String> get summaryParts {
    final parts = [...formatContract.summaryParts];
    if (isTextToSpeech && format != AqliEdgeModelFormat.onnx) {
      parts.add('TTS usually needs ONNX TTS');
    }
    if (isVision) {
      parts.add('vision feature enabled');
    }
    if (isImageSegmentation) {
      parts.add('image segmentation feature enabled');
    }
    return parts;
  }

  String get summary {
    final reason = blockReason;
    if (reason != null) {
      return 'blocked: $reason';
    }
    return summaryParts.join(', ');
  }

  String get nextStep {
    final reason = blockReason;
    if (reason != null) {
      if (!profileSupportsFeature) {
        return 'Run the mobile builder with ${mode.requiredFeature} enabled';
      }
      if (isTextToSpeech && format != AqliEdgeModelFormat.onnx) {
        return reason;
      }
      if (requiresRunnableDelegate && !formatContract.delegateRunnable) {
        return 'Probe a model; adapter diagnostics will show the remaining $label ${mode.label} work';
      }
      return formatContract.nextStep;
    }
    return formatContract.nextStep;
  }

  Map<String, Object?> toMap() {
    return {
      'satisfied': satisfied,
      'mode': mode.value,
      'modeRequiredFeature': mode.requiredFeature,
      'format': format.value,
      'label': label,
      'blockReason': blockReason,
      'textGenerationBlockReason': textGenerationBlockReason,
      'summary': summary,
      'nextStep': nextStep,
      'profileSupportsFeature': profileSupportsFeature,
      'formatContract': formatContract.toMap(),
    };
  }
}

class AqliEdgeNativeOperationRequestContract {
  const AqliEdgeNativeOperationRequestContract({
    required this.modeContract,
    required this.request,
  });

  final AqliEdgeNativeModeContract modeContract;
  final AqliEdgeOperationRequest request;

  AqliEdgeNativeRuntimeInfo get info => modeContract.info;

  AqliEdgeModelFormat get format => request.format;

  AqliEdgeNativeOperationMode get mode => modeContract.mode;

  bool get isMemoryModelPath {
    final normalized = request.modelPath.trim();
    return normalized.isEmpty || normalized.startsWith('memory://');
  }

  bool get isBridgeSmoke => isMemoryModelPath;

  bool get requiresModelReadinessCheck => !isBridgeSmoke;

  bool get satisfied => blockReason == null;

  AqliEdgeNativeModelReadinessContract readinessWithProbe(
    AqliEdgeModelProbe? probe,
  ) {
    return AqliEdgeNativeModelReadinessContract(
      requestContract: this,
      probe: probe,
    );
  }

  String? get blockReason {
    final runtimeBlockReason =
        modeContract.formatContract.runtimeContract.blockReason;
    if (runtimeBlockReason != null) {
      return runtimeBlockReason;
    }
    if (request.prompt.trim().isEmpty) {
      if (mode == AqliEdgeNativeOperationMode.speechToText) {
        return 'Choose an audio file';
      }
      return 'Enter a prompt';
    }
    if (isBridgeSmoke) {
      return null;
    }
    return modeContract.blockReason;
  }

  String get summary {
    final reason = blockReason;
    if (reason != null) {
      return 'blocked: $reason';
    }
    if (isBridgeSmoke) {
      return 'native bridge smoke request ready';
    }
    return modeContract.summary;
  }

  String get nextStep {
    final runtimeBlockReason =
        modeContract.formatContract.runtimeContract.blockReason;
    if (runtimeBlockReason != null) {
      return modeContract.nextStep;
    }
    if (request.prompt.trim().isEmpty) {
      if (mode == AqliEdgeNativeOperationMode.speechToText) {
        return 'Choose an audio file to transcribe';
      }
      return 'Enter a prompt';
    }
    if (isBridgeSmoke) {
      return 'Run the memory bridge smoke request';
    }
    return modeContract.nextStep;
  }

  Map<String, Object?> toMap() {
    return {
      'satisfied': satisfied,
      'format': format.value,
      'mode': mode.value,
      'modelPath': request.modelPath,
      'isBridgeSmoke': isBridgeSmoke,
      'requiresModelReadinessCheck': requiresModelReadinessCheck,
      'blockReason': blockReason,
      'summary': summary,
      'nextStep': nextStep,
      'modeContract': modeContract.toMap(),
    };
  }
}

class AqliEdgeNativeModelReadinessContract {
  const AqliEdgeNativeModelReadinessContract({
    required this.requestContract,
    required this.probe,
  });

  final AqliEdgeNativeOperationRequestContract requestContract;
  final AqliEdgeModelProbe? probe;

  AqliEdgeNativeRuntimeInfo get info => requestContract.info;

  AqliEdgeModelFormat get format => requestContract.format;

  AqliEdgeNativeOperationMode get mode => requestContract.mode;

  bool get isBridgeSmoke => requestContract.isBridgeSmoke;

  bool get requiresModelReadinessCheck =>
      requestContract.requiresModelReadinessCheck;

  bool get canRunLiteRtNativePreview {
    final checkedProbe = probe;
    return format == AqliEdgeModelFormat.litert &&
        mode == AqliEdgeNativeOperationMode.text &&
        checkedProbe != null &&
        checkedProbe.modelContainer == 'litertlm' &&
        checkedProbe.modelGraphLayout == 'raw-self-contained' &&
        checkedProbe.modelGraphDecodeInvoked >= 3 &&
        checkedProbe.modelGraphDecodeLogitsBytes > 0 &&
        checkedProbe.modelGraphDecodeGreedyTokenId >= 0;
  }

  bool get ready {
    if (blockReason != null) {
      return false;
    }
    if (isBridgeSmoke) {
      return true;
    }
    final checkedProbe = probe;
    if (checkedProbe == null) {
      return true;
    }
    return checkedProbe.ready || canRunLiteRtNativePreview;
  }

  String? get blockReason {
    final requestBlockReason = requestContract.blockReason;
    if (requestBlockReason != null) {
      return requestBlockReason;
    }
    if (!requiresModelReadinessCheck) {
      return null;
    }

    final checkedProbe = probe;
    final formatContract = requestContract.modeContract.formatContract;
    if (checkedProbe != null) {
      if (checkedProbe.ready || canRunLiteRtNativePreview) {
        return null;
      }
      return 'Model check failed: ${checkedProbe.code}';
    }
    if (formatContract.delegate?.runnable != true) {
      return 'Check model first; ${formatContract.label} adapter is linked but not runnable yet';
    }
    if (mode == AqliEdgeNativeOperationMode.text &&
        requestContract.modeContract.textGenerationBlockReason != null) {
      return 'Check model first; ${formatContract.label} text adapter still needs diagnostics';
    }
    return null;
  }

  String? get failureMessage {
    final checkedProbe = probe;
    if (checkedProbe != null &&
        !checkedProbe.ready &&
        !canRunLiteRtNativePreview) {
      return '${checkedProbe.code}: ${checkedProbe.actionableMessage}';
    }
    return blockReason;
  }

  String get nextStep {
    if (ready) {
      if (isBridgeSmoke) {
        return 'Run the memory bridge smoke request';
      }
      if (canRunLiteRtNativePreview) {
        return 'Run the LiteRT native preview path';
      }
      return 'Run the selected model';
    }
    final checkedProbe = probe;
    if (checkedProbe != null &&
        !checkedProbe.ready &&
        !canRunLiteRtNativePreview) {
      return failureMessage ?? requestContract.nextStep;
    }
    return requestContract.nextStep;
  }

  String get summary {
    final reason = blockReason;
    if (reason != null) {
      return reason;
    }
    if (isBridgeSmoke) {
      return 'Ready: memory bridge smoke model';
    }
    final checkedProbe = probe;
    if (checkedProbe != null &&
        !checkedProbe.ready &&
        canRunLiteRtNativePreview) {
      return 'Ready: LiteRT native preview decode';
    }
    if (checkedProbe != null && checkedProbe.ready) {
      return 'Ready: native ${mode.label}';
    }
    return 'Ready: will check model before running';
  }

  Map<String, Object?> toMap() {
    return {
      'ready': ready,
      'format': format.value,
      'mode': mode.value,
      'modelPath': requestContract.request.modelPath,
      'requiresModelReadinessCheck': requiresModelReadinessCheck,
      'isBridgeSmoke': isBridgeSmoke,
      'canRunLiteRtNativePreview': canRunLiteRtNativePreview,
      'blockReason': blockReason,
      'failureMessage': failureMessage,
      'nextStep': nextStep,
      'summary': summary,
      'requestContract': requestContract.toMap(),
      if (probe != null) 'probe': probe!.toMap(),
    };
  }
}

@Deprecated(
  'Use AqliEdgeNativeOperationRequestContract; native requests now cover text, TTS, and STT.',
)
typedef AqliEdgeNativeTextRequestContract =
    AqliEdgeNativeOperationRequestContract;

class AqliEdgeNativeDelegate {
  const AqliEdgeNativeDelegate({
    required this.name,
    required this.kind,
    required this.format,
    required this.linked,
    required this.runnable,
    required this.message,
  });

  factory AqliEdgeNativeDelegate.fromMap(Map<dynamic, dynamic> map) {
    final linked = _parseBool(map['linked']);
    return AqliEdgeNativeDelegate(
      name: map['name']?.toString() ?? 'unknown',
      kind: map['kind']?.toString() ?? 'unknown',
      format: map['format']?.toString() ?? '',
      linked: linked,
      runnable: map.containsKey('runnable')
          ? _parseBool(map['runnable'])
          : linked && map['kind']?.toString() == 'bridge',
      message: map['message']?.toString() ?? '',
    );
  }

  final String name;
  final String kind;
  final String format;
  final bool linked;
  final bool runnable;
  final String message;

  bool matchesFormat(AqliEdgeModelFormat format) {
    return this.format == format.value || kind == format.value;
  }

  Map<String, Object> toMap() {
    return {
      'name': name,
      'kind': kind,
      'format': format,
      'linked': linked,
      'runnable': runnable,
      'message': message,
    };
  }

  static bool _parseBool(Object? value) {
    if (value is bool) {
      return value;
    }
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }
}

class AqliEdgeModelProbeRequest {
  const AqliEdgeModelProbeRequest({
    required this.modelPath,
    this.format = AqliEdgeModelFormat.litert,
    this.mode = 'text',
  });

  final String modelPath;
  final AqliEdgeModelFormat format;
  final String mode;

  Map<String, Object> toMap() {
    return {'modelPath': modelPath, 'format': format.value, 'mode': mode};
  }
}

class AqliEdgeModelProbe {
  const AqliEdgeModelProbe({
    required this.ready,
    required this.status,
    required this.code,
    required this.message,
    required this.modelPath,
    required this.format,
    required this.mode,
    required this.requiredFeature,
    required this.backendLinked,
    required this.bridgeOnly,
    required this.delegateName,
    required this.delegateKind,
    required this.delegateLinked,
    required this.delegateRunnable,
    required this.delegateMessage,
    this.modelFileChecked = false,
    this.modelFileReadable = false,
    this.modelFileBytes = 0,
    this.modelContainer = '',
    this.modelRecognized = false,
    this.modelNativeLoadable = false,
    this.modelInspection = '',
    this.modelTokenizerPath = '',
    this.modelGenerationConfigPath = '',
    this.modelGenerationStopTokens = '',
    this.modelGenerationStopSource = '',
    this.modelSegmentCount = 0,
    this.modelLoadableSegmentIndex = -1,
    this.modelLoadableSegmentOffset = 0,
    this.modelLoadableSegmentBytes = 0,
    this.modelSignatureCount = 0,
    this.modelSignatures = '',
    this.modelGraphCompiled = false,
    this.modelGraphFullyAccelerated = false,
    this.modelGraphLayout = '',
    this.modelGraphSegments = '',
    this.modelGraphDecodeSegmentIndex = -1,
    this.modelGraphEmbedderSegmentIndex = -1,
    this.modelGraphPerLayerSegmentIndex = -1,
    this.modelGraphAuxiliaryCompiled = 0,
    this.modelGraphAuxiliaryInvoked = 0,
    this.modelGraphAuxiliaryOutputBytes = 0,
    this.modelGraphAuxiliaryMessage = '',
    this.modelGraphDecodeCompiled = 0,
    this.modelGraphDecodeInvoked = 0,
    this.modelGraphDecodeOutputBytes = 0,
    this.modelGraphDecodeLogitsBytes = 0,
    this.modelGraphDecodeGreedyTokenId = -1,
    this.modelGraphDecodeTopTokenIds = '',
    this.modelGraphDecodeTopLogits = '',
    this.modelGraphDecodeTopTokenTexts = '',
    this.modelGraphDecodeMessage = '',
    this.modelGraphMessage = '',
    this.modelGraphInputCount = 0,
    this.modelGraphOutputCount = 0,
    this.modelGraphKvCacheCount = 0,
    this.modelGraphKvCacheInputCount = 0,
    this.modelGraphKvCacheOutputCount = 0,
    this.modelGraphLogitsOutput = false,
    this.modelGraphTokenInputCount = 0,
    this.modelGraphEmbeddingInputCount = 0,
    this.modelGraphPerLayerEmbeddingInputCount = 0,
    this.modelGraphPositionInputCount = 0,
    this.modelGraphMaskInputCount = 0,
    this.modelGraphParamInputCount = 0,
    this.modelGraphInputBytes = 0,
    this.modelGraphOutputBytes = 0,
    this.modelGraphIoSummary = '',
    this.modelGraphDecodeInputs = '',
    this.modelGraphDecodeOutputs = '',
    this.modelGraphInvocationPlan = '',
    this.nextStep = '',
  });

  factory AqliEdgeModelProbe.fromMap(Map<dynamic, dynamic> map) {
    return AqliEdgeModelProbe(
      ready: map['ready'] == true,
      status: int.tryParse(map['status']?.toString() ?? '') ?? 0,
      code: map['code']?.toString() ?? 'AQLI_EDGE_OK',
      message: map['message']?.toString() ?? '',
      modelPath: map['modelPath']?.toString() ?? '',
      format:
          AqliEdgeModelFormat.fromValue(map['format']) ??
          AqliEdgeModelFormat.litert,
      mode: map['mode']?.toString() ?? 'text',
      requiredFeature: map['requiredFeature']?.toString() ?? 'text',
      backendLinked: map['backendLinked'] == true,
      bridgeOnly: map['bridgeOnly'] == true,
      delegateName: map['delegateName']?.toString() ?? 'none',
      delegateKind: map['delegateKind']?.toString() ?? 'none',
      delegateLinked: map['delegateLinked'] == true,
      delegateRunnable: map.containsKey('delegateRunnable')
          ? map['delegateRunnable'] == true
          : map['ready'] == true,
      delegateMessage: map['delegateMessage']?.toString() ?? '',
      modelFileChecked: map['modelFileChecked'] == true,
      modelFileReadable: map['modelFileReadable'] == true,
      modelFileBytes:
          int.tryParse(map['modelFileBytes']?.toString() ?? '') ?? 0,
      modelContainer: map['modelContainer']?.toString() ?? '',
      modelRecognized: map['modelRecognized'] == true,
      modelNativeLoadable: map['modelNativeLoadable'] == true,
      modelInspection: map['modelInspection']?.toString() ?? '',
      modelTokenizerPath: map['modelTokenizerPath']?.toString() ?? '',
      modelGenerationConfigPath:
          map['modelGenerationConfigPath']?.toString() ?? '',
      modelGenerationStopTokens:
          map['modelGenerationStopTokens']?.toString() ?? '',
      modelGenerationStopSource:
          map['modelGenerationStopSource']?.toString() ?? '',
      modelSegmentCount:
          int.tryParse(map['modelSegmentCount']?.toString() ?? '') ?? 0,
      modelLoadableSegmentIndex:
          int.tryParse(map['modelLoadableSegmentIndex']?.toString() ?? '') ??
          -1,
      modelLoadableSegmentOffset:
          int.tryParse(map['modelLoadableSegmentOffset']?.toString() ?? '') ??
          0,
      modelLoadableSegmentBytes:
          int.tryParse(map['modelLoadableSegmentBytes']?.toString() ?? '') ?? 0,
      modelSignatureCount:
          int.tryParse(map['modelSignatureCount']?.toString() ?? '') ?? 0,
      modelSignatures: map['modelSignatures']?.toString() ?? '',
      modelGraphCompiled: map['modelGraphCompiled'] == true,
      modelGraphFullyAccelerated: map['modelGraphFullyAccelerated'] == true,
      modelGraphLayout: map['modelGraphLayout']?.toString() ?? '',
      modelGraphSegments: map['modelGraphSegments']?.toString() ?? '',
      modelGraphDecodeSegmentIndex:
          int.tryParse(map['modelGraphDecodeSegmentIndex']?.toString() ?? '') ??
          -1,
      modelGraphEmbedderSegmentIndex:
          int.tryParse(
            map['modelGraphEmbedderSegmentIndex']?.toString() ?? '',
          ) ??
          -1,
      modelGraphPerLayerSegmentIndex:
          int.tryParse(
            map['modelGraphPerLayerSegmentIndex']?.toString() ?? '',
          ) ??
          -1,
      modelGraphAuxiliaryCompiled:
          int.tryParse(map['modelGraphAuxiliaryCompiled']?.toString() ?? '') ??
          0,
      modelGraphAuxiliaryInvoked:
          int.tryParse(map['modelGraphAuxiliaryInvoked']?.toString() ?? '') ??
          0,
      modelGraphAuxiliaryOutputBytes:
          int.tryParse(
            map['modelGraphAuxiliaryOutputBytes']?.toString() ?? '',
          ) ??
          0,
      modelGraphAuxiliaryMessage:
          map['modelGraphAuxiliaryMessage']?.toString() ?? '',
      modelGraphDecodeCompiled:
          int.tryParse(map['modelGraphDecodeCompiled']?.toString() ?? '') ?? 0,
      modelGraphDecodeInvoked:
          int.tryParse(map['modelGraphDecodeInvoked']?.toString() ?? '') ?? 0,
      modelGraphDecodeOutputBytes:
          int.tryParse(map['modelGraphDecodeOutputBytes']?.toString() ?? '') ??
          0,
      modelGraphDecodeLogitsBytes:
          int.tryParse(map['modelGraphDecodeLogitsBytes']?.toString() ?? '') ??
          0,
      modelGraphDecodeGreedyTokenId:
          int.tryParse(
            map['modelGraphDecodeGreedyTokenId']?.toString() ?? '',
          ) ??
          -1,
      modelGraphDecodeTopTokenIds:
          map['modelGraphDecodeTopTokenIds']?.toString() ?? '',
      modelGraphDecodeTopLogits:
          map['modelGraphDecodeTopLogits']?.toString() ?? '',
      modelGraphDecodeTopTokenTexts:
          map['modelGraphDecodeTopTokenTexts']?.toString() ?? '',
      modelGraphDecodeMessage: map['modelGraphDecodeMessage']?.toString() ?? '',
      modelGraphMessage: map['modelGraphMessage']?.toString() ?? '',
      modelGraphInputCount:
          int.tryParse(map['modelGraphInputCount']?.toString() ?? '') ?? 0,
      modelGraphOutputCount:
          int.tryParse(map['modelGraphOutputCount']?.toString() ?? '') ?? 0,
      modelGraphKvCacheCount:
          int.tryParse(map['modelGraphKvCacheCount']?.toString() ?? '') ?? 0,
      modelGraphKvCacheInputCount:
          int.tryParse(map['modelGraphKvCacheInputCount']?.toString() ?? '') ??
          0,
      modelGraphKvCacheOutputCount:
          int.tryParse(map['modelGraphKvCacheOutputCount']?.toString() ?? '') ??
          0,
      modelGraphLogitsOutput: map['modelGraphLogitsOutput'] == true,
      modelGraphTokenInputCount:
          int.tryParse(map['modelGraphTokenInputCount']?.toString() ?? '') ?? 0,
      modelGraphEmbeddingInputCount:
          int.tryParse(
            map['modelGraphEmbeddingInputCount']?.toString() ?? '',
          ) ??
          0,
      modelGraphPerLayerEmbeddingInputCount:
          int.tryParse(
            map['modelGraphPerLayerEmbeddingInputCount']?.toString() ?? '',
          ) ??
          0,
      modelGraphPositionInputCount:
          int.tryParse(map['modelGraphPositionInputCount']?.toString() ?? '') ??
          0,
      modelGraphMaskInputCount:
          int.tryParse(map['modelGraphMaskInputCount']?.toString() ?? '') ?? 0,
      modelGraphParamInputCount:
          int.tryParse(map['modelGraphParamInputCount']?.toString() ?? '') ?? 0,
      modelGraphInputBytes:
          int.tryParse(map['modelGraphInputBytes']?.toString() ?? '') ?? 0,
      modelGraphOutputBytes:
          int.tryParse(map['modelGraphOutputBytes']?.toString() ?? '') ?? 0,
      modelGraphIoSummary: map['modelGraphIoSummary']?.toString() ?? '',
      modelGraphDecodeInputs: map['modelGraphDecodeInputs']?.toString() ?? '',
      modelGraphDecodeOutputs: map['modelGraphDecodeOutputs']?.toString() ?? '',
      modelGraphInvocationPlan:
          map['modelGraphInvocationPlan']?.toString() ?? '',
      nextStep: map['nextStep']?.toString() ?? '',
    );
  }

  factory AqliEdgeModelProbe.fallback(
    AqliEdgeModelProbeRequest request,
    AqliEdgeProfile profile,
  ) {
    final requiredFeature = AqliEdgeNativeOperationMode.fromValue(
      request.mode,
    ).requiredFeature;
    final supportsFormat = profile.supportsFormat(request.format);
    final supportsFeature = profile.features.any(
      (feature) => feature.value == requiredFeature,
    );
    final bridgeOnly = request.modelPath.startsWith('memory://');
    final ready = supportsFormat && supportsFeature && bridgeOnly;
    final code = !supportsFormat
        ? 'AQLI_EDGE_UNSUPPORTED_FORMAT'
        : !supportsFeature
        ? 'AQLI_EDGE_UNSUPPORTED_FEATURE'
        : ready
        ? 'AQLI_EDGE_OK'
        : 'AQLI_EDGE_BACKEND_NOT_LINKED';
    return AqliEdgeModelProbe(
      ready: ready,
      status: code == 'AQLI_EDGE_OK'
          ? 0
          : code == 'AQLI_EDGE_UNSUPPORTED_FORMAT'
          ? 2
          : code == 'AQLI_EDGE_BACKEND_NOT_LINKED'
          ? 4
          : 5,
      code: code,
      message: ready
          ? 'bridge smoke model is ready'
          : 'native backend delegate is not linked into this runtime yet',
      modelPath: request.modelPath,
      format: request.format,
      mode: request.mode,
      requiredFeature: requiredFeature,
      backendLinked: false,
      bridgeOnly: bridgeOnly,
      delegateName: bridgeOnly
          ? 'aqli-edge-bridge'
          : '${request.format.value}-native',
      delegateKind: bridgeOnly ? 'bridge' : request.format.value,
      delegateLinked: bridgeOnly,
      delegateRunnable: ready,
      delegateMessage: ready
          ? 'bridge smoke delegate is available'
          : 'native backend delegate is not linked into this runtime yet',
    );
  }

  final bool ready;
  final int status;
  final String code;
  final String message;
  final String modelPath;
  final AqliEdgeModelFormat format;
  final String mode;
  final String requiredFeature;
  final bool backendLinked;
  final bool bridgeOnly;
  final String delegateName;
  final String delegateKind;
  final bool delegateLinked;
  final bool delegateRunnable;
  final String delegateMessage;
  final bool modelFileChecked;
  final bool modelFileReadable;
  final int modelFileBytes;
  final String modelContainer;
  final bool modelRecognized;
  final bool modelNativeLoadable;
  final String modelInspection;
  final String modelTokenizerPath;
  final String modelGenerationConfigPath;
  final String modelGenerationStopTokens;
  final String modelGenerationStopSource;
  final int modelSegmentCount;
  final int modelLoadableSegmentIndex;
  final int modelLoadableSegmentOffset;
  final int modelLoadableSegmentBytes;
  final int modelSignatureCount;
  final String modelSignatures;
  final bool modelGraphCompiled;
  final bool modelGraphFullyAccelerated;
  final String modelGraphLayout;
  final String modelGraphSegments;
  final int modelGraphDecodeSegmentIndex;
  final int modelGraphEmbedderSegmentIndex;
  final int modelGraphPerLayerSegmentIndex;
  final int modelGraphAuxiliaryCompiled;
  final int modelGraphAuxiliaryInvoked;
  final int modelGraphAuxiliaryOutputBytes;
  final String modelGraphAuxiliaryMessage;
  final int modelGraphDecodeCompiled;
  final int modelGraphDecodeInvoked;
  final int modelGraphDecodeOutputBytes;
  final int modelGraphDecodeLogitsBytes;
  final int modelGraphDecodeGreedyTokenId;
  final String modelGraphDecodeTopTokenIds;
  final String modelGraphDecodeTopLogits;
  final String modelGraphDecodeTopTokenTexts;
  final String modelGraphDecodeMessage;
  final String modelGraphMessage;
  final int modelGraphInputCount;
  final int modelGraphOutputCount;
  final int modelGraphKvCacheCount;
  final int modelGraphKvCacheInputCount;
  final int modelGraphKvCacheOutputCount;
  final bool modelGraphLogitsOutput;
  final int modelGraphTokenInputCount;
  final int modelGraphEmbeddingInputCount;
  final int modelGraphPerLayerEmbeddingInputCount;
  final int modelGraphPositionInputCount;
  final int modelGraphMaskInputCount;
  final int modelGraphParamInputCount;
  final int modelGraphInputBytes;
  final int modelGraphOutputBytes;
  final String modelGraphIoSummary;
  final String modelGraphDecodeInputs;
  final String modelGraphDecodeOutputs;
  final String modelGraphInvocationPlan;
  final String nextStep;

  String get actionableMessage {
    if (code == 'AQLI_EDGE_DELEGATE_NOT_READY' &&
        modelInspection.isNotEmpty &&
        !modelNativeLoadable) {
      return modelInspection;
    }
    return message;
  }

  Map<String, Object> toMap() {
    return {
      'ready': ready,
      'status': status,
      'code': code,
      'message': message,
      'actionableMessage': actionableMessage,
      'modelPath': modelPath,
      'format': format.value,
      'mode': mode,
      'requiredFeature': requiredFeature,
      'backendLinked': backendLinked,
      'bridgeOnly': bridgeOnly,
      'delegateName': delegateName,
      'delegateKind': delegateKind,
      'delegateLinked': delegateLinked,
      'delegateRunnable': delegateRunnable,
      'delegateMessage': delegateMessage,
      'modelFileChecked': modelFileChecked,
      'modelFileReadable': modelFileReadable,
      'modelFileBytes': modelFileBytes,
      'modelContainer': modelContainer,
      'modelRecognized': modelRecognized,
      'modelNativeLoadable': modelNativeLoadable,
      'modelInspection': modelInspection,
      'modelTokenizerPath': modelTokenizerPath,
      'modelGenerationConfigPath': modelGenerationConfigPath,
      'modelGenerationStopTokens': modelGenerationStopTokens,
      'modelGenerationStopSource': modelGenerationStopSource,
      'modelSegmentCount': modelSegmentCount,
      'modelLoadableSegmentIndex': modelLoadableSegmentIndex,
      'modelLoadableSegmentOffset': modelLoadableSegmentOffset,
      'modelLoadableSegmentBytes': modelLoadableSegmentBytes,
      'modelSignatureCount': modelSignatureCount,
      'modelSignatures': modelSignatures,
      'modelGraphCompiled': modelGraphCompiled,
      'modelGraphFullyAccelerated': modelGraphFullyAccelerated,
      'modelGraphLayout': modelGraphLayout,
      'modelGraphSegments': modelGraphSegments,
      'modelGraphDecodeSegmentIndex': modelGraphDecodeSegmentIndex,
      'modelGraphEmbedderSegmentIndex': modelGraphEmbedderSegmentIndex,
      'modelGraphPerLayerSegmentIndex': modelGraphPerLayerSegmentIndex,
      'modelGraphAuxiliaryCompiled': modelGraphAuxiliaryCompiled,
      'modelGraphAuxiliaryInvoked': modelGraphAuxiliaryInvoked,
      'modelGraphAuxiliaryOutputBytes': modelGraphAuxiliaryOutputBytes,
      'modelGraphAuxiliaryMessage': modelGraphAuxiliaryMessage,
      'modelGraphDecodeCompiled': modelGraphDecodeCompiled,
      'modelGraphDecodeInvoked': modelGraphDecodeInvoked,
      'modelGraphDecodeOutputBytes': modelGraphDecodeOutputBytes,
      'modelGraphDecodeLogitsBytes': modelGraphDecodeLogitsBytes,
      'modelGraphDecodeGreedyTokenId': modelGraphDecodeGreedyTokenId,
      'modelGraphDecodeTopTokenIds': modelGraphDecodeTopTokenIds,
      'modelGraphDecodeTopLogits': modelGraphDecodeTopLogits,
      'modelGraphDecodeTopTokenTexts': modelGraphDecodeTopTokenTexts,
      'modelGraphDecodeMessage': modelGraphDecodeMessage,
      'modelGraphMessage': modelGraphMessage,
      'modelGraphInputCount': modelGraphInputCount,
      'modelGraphOutputCount': modelGraphOutputCount,
      'modelGraphKvCacheCount': modelGraphKvCacheCount,
      'modelGraphKvCacheInputCount': modelGraphKvCacheInputCount,
      'modelGraphKvCacheOutputCount': modelGraphKvCacheOutputCount,
      'modelGraphLogitsOutput': modelGraphLogitsOutput,
      'modelGraphTokenInputCount': modelGraphTokenInputCount,
      'modelGraphEmbeddingInputCount': modelGraphEmbeddingInputCount,
      'modelGraphPerLayerEmbeddingInputCount':
          modelGraphPerLayerEmbeddingInputCount,
      'modelGraphPositionInputCount': modelGraphPositionInputCount,
      'modelGraphMaskInputCount': modelGraphMaskInputCount,
      'modelGraphParamInputCount': modelGraphParamInputCount,
      'modelGraphInputBytes': modelGraphInputBytes,
      'modelGraphOutputBytes': modelGraphOutputBytes,
      'modelGraphIoSummary': modelGraphIoSummary,
      'modelGraphDecodeInputs': modelGraphDecodeInputs,
      'modelGraphDecodeOutputs': modelGraphDecodeOutputs,
      'modelGraphInvocationPlan': modelGraphInvocationPlan,
      'nextStep': nextStep,
    };
  }
}

class AqliEdgeAdapterDiagnostics {
  const AqliEdgeAdapterDiagnostics({
    required this.ready,
    required this.status,
    required this.code,
    required this.message,
    required this.modelPath,
    required this.format,
    required this.mode,
    required this.requiredFeature,
    required this.adapterName,
    required this.adapterKind,
    required this.adapterLinked,
    required this.adapterRunnable,
    required this.adapterMessage,
    required this.nextStep,
    this.modelFileChecked = false,
    this.modelFileReadable = false,
    this.modelFileBytes = 0,
    this.modelContainer = '',
    this.modelRecognized = false,
    this.modelNativeLoadable = false,
    this.modelInspection = '',
    this.modelTokenizerPath = '',
    this.modelGenerationConfigPath = '',
    this.modelGenerationStopTokens = '',
    this.modelGenerationStopSource = '',
    this.modelSegmentCount = 0,
    this.modelLoadableSegmentIndex = -1,
    this.modelLoadableSegmentOffset = 0,
    this.modelLoadableSegmentBytes = 0,
    this.modelSignatureCount = 0,
    this.modelSignatures = '',
    this.modelGraphCompiled = false,
    this.modelGraphFullyAccelerated = false,
    this.modelGraphLayout = '',
    this.modelGraphSegments = '',
    this.modelGraphDecodeSegmentIndex = -1,
    this.modelGraphEmbedderSegmentIndex = -1,
    this.modelGraphPerLayerSegmentIndex = -1,
    this.modelGraphAuxiliaryCompiled = 0,
    this.modelGraphAuxiliaryInvoked = 0,
    this.modelGraphAuxiliaryOutputBytes = 0,
    this.modelGraphAuxiliaryMessage = '',
    this.modelGraphDecodeCompiled = 0,
    this.modelGraphDecodeInvoked = 0,
    this.modelGraphDecodeOutputBytes = 0,
    this.modelGraphDecodeLogitsBytes = 0,
    this.modelGraphDecodeGreedyTokenId = -1,
    this.modelGraphDecodeTopTokenIds = '',
    this.modelGraphDecodeTopLogits = '',
    this.modelGraphDecodeTopTokenTexts = '',
    this.modelGraphDecodeMessage = '',
    this.modelGraphMessage = '',
    this.modelGraphInputCount = 0,
    this.modelGraphOutputCount = 0,
    this.modelGraphKvCacheCount = 0,
    this.modelGraphKvCacheInputCount = 0,
    this.modelGraphKvCacheOutputCount = 0,
    this.modelGraphLogitsOutput = false,
    this.modelGraphTokenInputCount = 0,
    this.modelGraphEmbeddingInputCount = 0,
    this.modelGraphPerLayerEmbeddingInputCount = 0,
    this.modelGraphPositionInputCount = 0,
    this.modelGraphMaskInputCount = 0,
    this.modelGraphParamInputCount = 0,
    this.modelGraphInputBytes = 0,
    this.modelGraphOutputBytes = 0,
    this.modelGraphIoSummary = '',
    this.modelGraphDecodeInputs = '',
    this.modelGraphDecodeOutputs = '',
    this.modelGraphInvocationPlan = '',
    this.checks = const {},
  });

  factory AqliEdgeAdapterDiagnostics.fromMap(Map<dynamic, dynamic> map) {
    return AqliEdgeAdapterDiagnostics(
      ready: map['ready'] == true,
      status: int.tryParse(map['status']?.toString() ?? '') ?? 0,
      code: map['code']?.toString() ?? 'AQLI_EDGE_OK',
      message: map['message']?.toString() ?? '',
      modelPath: map['modelPath']?.toString() ?? '',
      format:
          AqliEdgeModelFormat.fromValue(map['format']) ??
          AqliEdgeModelFormat.litert,
      mode: map['mode']?.toString() ?? 'text',
      requiredFeature: map['requiredFeature']?.toString() ?? 'text',
      adapterName: map['adapterName']?.toString() ?? 'none',
      adapterKind: map['adapterKind']?.toString() ?? 'none',
      adapterLinked: map['adapterLinked'] == true,
      adapterRunnable: map['adapterRunnable'] == true,
      adapterMessage: map['adapterMessage']?.toString() ?? '',
      modelFileChecked: map['modelFileChecked'] == true,
      modelFileReadable: map['modelFileReadable'] == true,
      modelFileBytes:
          int.tryParse(map['modelFileBytes']?.toString() ?? '') ?? 0,
      modelContainer: map['modelContainer']?.toString() ?? '',
      modelRecognized: map['modelRecognized'] == true,
      modelNativeLoadable: map['modelNativeLoadable'] == true,
      modelInspection: map['modelInspection']?.toString() ?? '',
      modelTokenizerPath: map['modelTokenizerPath']?.toString() ?? '',
      modelGenerationConfigPath:
          map['modelGenerationConfigPath']?.toString() ?? '',
      modelGenerationStopTokens:
          map['modelGenerationStopTokens']?.toString() ?? '',
      modelGenerationStopSource:
          map['modelGenerationStopSource']?.toString() ?? '',
      modelSegmentCount:
          int.tryParse(map['modelSegmentCount']?.toString() ?? '') ?? 0,
      modelLoadableSegmentIndex:
          int.tryParse(map['modelLoadableSegmentIndex']?.toString() ?? '') ??
          -1,
      modelLoadableSegmentOffset:
          int.tryParse(map['modelLoadableSegmentOffset']?.toString() ?? '') ??
          0,
      modelLoadableSegmentBytes:
          int.tryParse(map['modelLoadableSegmentBytes']?.toString() ?? '') ?? 0,
      modelSignatureCount:
          int.tryParse(map['modelSignatureCount']?.toString() ?? '') ?? 0,
      modelSignatures: map['modelSignatures']?.toString() ?? '',
      modelGraphCompiled: map['modelGraphCompiled'] == true,
      modelGraphFullyAccelerated: map['modelGraphFullyAccelerated'] == true,
      modelGraphLayout: map['modelGraphLayout']?.toString() ?? '',
      modelGraphSegments: map['modelGraphSegments']?.toString() ?? '',
      modelGraphDecodeSegmentIndex:
          int.tryParse(map['modelGraphDecodeSegmentIndex']?.toString() ?? '') ??
          -1,
      modelGraphEmbedderSegmentIndex:
          int.tryParse(
            map['modelGraphEmbedderSegmentIndex']?.toString() ?? '',
          ) ??
          -1,
      modelGraphPerLayerSegmentIndex:
          int.tryParse(
            map['modelGraphPerLayerSegmentIndex']?.toString() ?? '',
          ) ??
          -1,
      modelGraphAuxiliaryCompiled:
          int.tryParse(map['modelGraphAuxiliaryCompiled']?.toString() ?? '') ??
          0,
      modelGraphAuxiliaryInvoked:
          int.tryParse(map['modelGraphAuxiliaryInvoked']?.toString() ?? '') ??
          0,
      modelGraphAuxiliaryOutputBytes:
          int.tryParse(
            map['modelGraphAuxiliaryOutputBytes']?.toString() ?? '',
          ) ??
          0,
      modelGraphAuxiliaryMessage:
          map['modelGraphAuxiliaryMessage']?.toString() ?? '',
      modelGraphDecodeCompiled:
          int.tryParse(map['modelGraphDecodeCompiled']?.toString() ?? '') ?? 0,
      modelGraphDecodeInvoked:
          int.tryParse(map['modelGraphDecodeInvoked']?.toString() ?? '') ?? 0,
      modelGraphDecodeOutputBytes:
          int.tryParse(map['modelGraphDecodeOutputBytes']?.toString() ?? '') ??
          0,
      modelGraphDecodeLogitsBytes:
          int.tryParse(map['modelGraphDecodeLogitsBytes']?.toString() ?? '') ??
          0,
      modelGraphDecodeGreedyTokenId:
          int.tryParse(
            map['modelGraphDecodeGreedyTokenId']?.toString() ?? '',
          ) ??
          -1,
      modelGraphDecodeTopTokenIds:
          map['modelGraphDecodeTopTokenIds']?.toString() ?? '',
      modelGraphDecodeTopLogits:
          map['modelGraphDecodeTopLogits']?.toString() ?? '',
      modelGraphDecodeTopTokenTexts:
          map['modelGraphDecodeTopTokenTexts']?.toString() ?? '',
      modelGraphDecodeMessage: map['modelGraphDecodeMessage']?.toString() ?? '',
      modelGraphMessage: map['modelGraphMessage']?.toString() ?? '',
      modelGraphInputCount:
          int.tryParse(map['modelGraphInputCount']?.toString() ?? '') ?? 0,
      modelGraphOutputCount:
          int.tryParse(map['modelGraphOutputCount']?.toString() ?? '') ?? 0,
      modelGraphKvCacheCount:
          int.tryParse(map['modelGraphKvCacheCount']?.toString() ?? '') ?? 0,
      modelGraphKvCacheInputCount:
          int.tryParse(map['modelGraphKvCacheInputCount']?.toString() ?? '') ??
          0,
      modelGraphKvCacheOutputCount:
          int.tryParse(map['modelGraphKvCacheOutputCount']?.toString() ?? '') ??
          0,
      modelGraphLogitsOutput: map['modelGraphLogitsOutput'] == true,
      modelGraphTokenInputCount:
          int.tryParse(map['modelGraphTokenInputCount']?.toString() ?? '') ?? 0,
      modelGraphEmbeddingInputCount:
          int.tryParse(
            map['modelGraphEmbeddingInputCount']?.toString() ?? '',
          ) ??
          0,
      modelGraphPerLayerEmbeddingInputCount:
          int.tryParse(
            map['modelGraphPerLayerEmbeddingInputCount']?.toString() ?? '',
          ) ??
          0,
      modelGraphPositionInputCount:
          int.tryParse(map['modelGraphPositionInputCount']?.toString() ?? '') ??
          0,
      modelGraphMaskInputCount:
          int.tryParse(map['modelGraphMaskInputCount']?.toString() ?? '') ?? 0,
      modelGraphParamInputCount:
          int.tryParse(map['modelGraphParamInputCount']?.toString() ?? '') ?? 0,
      modelGraphInputBytes:
          int.tryParse(map['modelGraphInputBytes']?.toString() ?? '') ?? 0,
      modelGraphOutputBytes:
          int.tryParse(map['modelGraphOutputBytes']?.toString() ?? '') ?? 0,
      modelGraphIoSummary: map['modelGraphIoSummary']?.toString() ?? '',
      modelGraphDecodeInputs: map['modelGraphDecodeInputs']?.toString() ?? '',
      modelGraphDecodeOutputs: map['modelGraphDecodeOutputs']?.toString() ?? '',
      modelGraphInvocationPlan:
          map['modelGraphInvocationPlan']?.toString() ?? '',
      nextStep: map['nextStep']?.toString() ?? '',
      checks: _parseChecks(map['checks']),
    );
  }

  factory AqliEdgeAdapterDiagnostics.fromProbe(
    AqliEdgeModelProbe probe, {
    String? nextStep,
  }) {
    return AqliEdgeAdapterDiagnostics(
      ready: probe.ready,
      status: probe.status,
      code: probe.code,
      message: probe.message,
      modelPath: probe.modelPath,
      format: probe.format,
      mode: probe.mode,
      requiredFeature: probe.requiredFeature,
      adapterName: probe.delegateName,
      adapterKind: probe.delegateKind,
      adapterLinked: probe.delegateLinked,
      adapterRunnable: probe.delegateRunnable,
      adapterMessage: probe.delegateMessage,
      modelFileChecked: probe.modelFileChecked,
      modelFileReadable: probe.modelFileReadable,
      modelFileBytes: probe.modelFileBytes,
      modelContainer: probe.modelContainer,
      modelRecognized: probe.modelRecognized,
      modelNativeLoadable: probe.modelNativeLoadable,
      modelInspection: probe.modelInspection,
      modelTokenizerPath: probe.modelTokenizerPath,
      modelGenerationConfigPath: probe.modelGenerationConfigPath,
      modelGenerationStopTokens: probe.modelGenerationStopTokens,
      modelGenerationStopSource: probe.modelGenerationStopSource,
      modelSegmentCount: probe.modelSegmentCount,
      modelLoadableSegmentIndex: probe.modelLoadableSegmentIndex,
      modelLoadableSegmentOffset: probe.modelLoadableSegmentOffset,
      modelLoadableSegmentBytes: probe.modelLoadableSegmentBytes,
      modelSignatureCount: probe.modelSignatureCount,
      modelSignatures: probe.modelSignatures,
      modelGraphCompiled: probe.modelGraphCompiled,
      modelGraphFullyAccelerated: probe.modelGraphFullyAccelerated,
      modelGraphLayout: probe.modelGraphLayout,
      modelGraphSegments: probe.modelGraphSegments,
      modelGraphDecodeSegmentIndex: probe.modelGraphDecodeSegmentIndex,
      modelGraphEmbedderSegmentIndex: probe.modelGraphEmbedderSegmentIndex,
      modelGraphPerLayerSegmentIndex: probe.modelGraphPerLayerSegmentIndex,
      modelGraphAuxiliaryCompiled: probe.modelGraphAuxiliaryCompiled,
      modelGraphAuxiliaryInvoked: probe.modelGraphAuxiliaryInvoked,
      modelGraphAuxiliaryOutputBytes: probe.modelGraphAuxiliaryOutputBytes,
      modelGraphAuxiliaryMessage: probe.modelGraphAuxiliaryMessage,
      modelGraphDecodeCompiled: probe.modelGraphDecodeCompiled,
      modelGraphDecodeInvoked: probe.modelGraphDecodeInvoked,
      modelGraphDecodeOutputBytes: probe.modelGraphDecodeOutputBytes,
      modelGraphDecodeLogitsBytes: probe.modelGraphDecodeLogitsBytes,
      modelGraphDecodeGreedyTokenId: probe.modelGraphDecodeGreedyTokenId,
      modelGraphDecodeTopTokenIds: probe.modelGraphDecodeTopTokenIds,
      modelGraphDecodeTopLogits: probe.modelGraphDecodeTopLogits,
      modelGraphDecodeTopTokenTexts: probe.modelGraphDecodeTopTokenTexts,
      modelGraphDecodeMessage: probe.modelGraphDecodeMessage,
      modelGraphMessage: probe.modelGraphMessage,
      modelGraphInputCount: probe.modelGraphInputCount,
      modelGraphOutputCount: probe.modelGraphOutputCount,
      modelGraphKvCacheCount: probe.modelGraphKvCacheCount,
      modelGraphKvCacheInputCount: probe.modelGraphKvCacheInputCount,
      modelGraphKvCacheOutputCount: probe.modelGraphKvCacheOutputCount,
      modelGraphLogitsOutput: probe.modelGraphLogitsOutput,
      modelGraphTokenInputCount: probe.modelGraphTokenInputCount,
      modelGraphEmbeddingInputCount: probe.modelGraphEmbeddingInputCount,
      modelGraphPerLayerEmbeddingInputCount:
          probe.modelGraphPerLayerEmbeddingInputCount,
      modelGraphPositionInputCount: probe.modelGraphPositionInputCount,
      modelGraphMaskInputCount: probe.modelGraphMaskInputCount,
      modelGraphParamInputCount: probe.modelGraphParamInputCount,
      modelGraphInputBytes: probe.modelGraphInputBytes,
      modelGraphOutputBytes: probe.modelGraphOutputBytes,
      modelGraphIoSummary: probe.modelGraphIoSummary,
      modelGraphDecodeInputs: probe.modelGraphDecodeInputs,
      modelGraphDecodeOutputs: probe.modelGraphDecodeOutputs,
      modelGraphInvocationPlan: probe.modelGraphInvocationPlan,
      nextStep:
          nextStep ??
          (probe.nextStep.trim().isNotEmpty ? probe.nextStep : null) ??
          (probe.ready
              ? 'Adapter is ready.'
              : 'Native adapter diagnostics are unavailable on this platform.'),
      checks: {
        'runtimeProfile': probe.status != 2 && probe.status != 5,
        'nativeDelegate': probe.delegateLinked,
        'modelFile': !probe.modelFileChecked || probe.modelFileReadable,
        'modelFormat': !probe.modelFileChecked || probe.modelRecognized,
        'modelCompile': !probe.modelFileChecked || probe.modelGraphCompiled,
        'modelIo':
            !probe.modelFileChecked ||
            (probe.modelGraphInputCount > 0 &&
                probe.modelGraphOutputCount > 0 &&
                probe.modelGraphLogitsOutput),
        'modelInvocationPlan':
            !probe.modelFileChecked ||
            ((probe.modelGraphTokenInputCount > 0 ||
                    probe.modelGraphEmbeddingInputCount > 0) &&
                probe.modelGraphPositionInputCount > 0 &&
                probe.modelGraphKvCacheInputCount > 0 &&
                probe.modelGraphKvCacheOutputCount > 0 &&
                probe.modelGraphLogitsOutput),
        'modelAuxiliaryInvocation':
            !probe.modelFileChecked ||
            probe.modelGraphLayout != 'raw-self-contained' ||
            probe.modelGraphAuxiliaryInvoked >= 2,
        'modelDecodeInvocation':
            !probe.modelFileChecked ||
            probe.modelGraphLayout != 'raw-self-contained' ||
            (probe.modelGraphDecodeInvoked >= 3 &&
                probe.modelGraphDecodeLogitsBytes > 0 &&
                probe.modelGraphDecodeGreedyTokenId >= 0),
        'adapterRunnable': probe.delegateRunnable,
      },
    );
  }

  final bool ready;
  final int status;
  final String code;
  final String message;
  final String modelPath;
  final AqliEdgeModelFormat format;
  final String mode;
  final String requiredFeature;
  final String adapterName;
  final String adapterKind;
  final bool adapterLinked;
  final bool adapterRunnable;
  final String adapterMessage;
  final bool modelFileChecked;
  final bool modelFileReadable;
  final int modelFileBytes;
  final String modelContainer;
  final bool modelRecognized;
  final bool modelNativeLoadable;
  final String modelInspection;
  final String modelTokenizerPath;
  final String modelGenerationConfigPath;
  final String modelGenerationStopTokens;
  final String modelGenerationStopSource;
  final int modelSegmentCount;
  final int modelLoadableSegmentIndex;
  final int modelLoadableSegmentOffset;
  final int modelLoadableSegmentBytes;
  final int modelSignatureCount;
  final String modelSignatures;
  final bool modelGraphCompiled;
  final bool modelGraphFullyAccelerated;
  final String modelGraphLayout;
  final String modelGraphSegments;
  final int modelGraphDecodeSegmentIndex;
  final int modelGraphEmbedderSegmentIndex;
  final int modelGraphPerLayerSegmentIndex;
  final int modelGraphAuxiliaryCompiled;
  final int modelGraphAuxiliaryInvoked;
  final int modelGraphAuxiliaryOutputBytes;
  final String modelGraphAuxiliaryMessage;
  final int modelGraphDecodeCompiled;
  final int modelGraphDecodeInvoked;
  final int modelGraphDecodeOutputBytes;
  final int modelGraphDecodeLogitsBytes;
  final int modelGraphDecodeGreedyTokenId;
  final String modelGraphDecodeTopTokenIds;
  final String modelGraphDecodeTopLogits;
  final String modelGraphDecodeTopTokenTexts;
  final String modelGraphDecodeMessage;
  final String modelGraphMessage;
  final int modelGraphInputCount;
  final int modelGraphOutputCount;
  final int modelGraphKvCacheCount;
  final int modelGraphKvCacheInputCount;
  final int modelGraphKvCacheOutputCount;
  final bool modelGraphLogitsOutput;
  final int modelGraphTokenInputCount;
  final int modelGraphEmbeddingInputCount;
  final int modelGraphPerLayerEmbeddingInputCount;
  final int modelGraphPositionInputCount;
  final int modelGraphMaskInputCount;
  final int modelGraphParamInputCount;
  final int modelGraphInputBytes;
  final int modelGraphOutputBytes;
  final String modelGraphIoSummary;
  final String modelGraphDecodeInputs;
  final String modelGraphDecodeOutputs;
  final String modelGraphInvocationPlan;
  final String nextStep;
  final Map<String, bool> checks;

  Map<String, Object> toMap() {
    return {
      'ready': ready,
      'status': status,
      'code': code,
      'message': message,
      'modelPath': modelPath,
      'format': format.value,
      'mode': mode,
      'requiredFeature': requiredFeature,
      'adapterName': adapterName,
      'adapterKind': adapterKind,
      'adapterLinked': adapterLinked,
      'adapterRunnable': adapterRunnable,
      'adapterMessage': adapterMessage,
      'modelFileChecked': modelFileChecked,
      'modelFileReadable': modelFileReadable,
      'modelFileBytes': modelFileBytes,
      'modelContainer': modelContainer,
      'modelRecognized': modelRecognized,
      'modelNativeLoadable': modelNativeLoadable,
      'modelInspection': modelInspection,
      'modelTokenizerPath': modelTokenizerPath,
      'modelGenerationConfigPath': modelGenerationConfigPath,
      'modelGenerationStopTokens': modelGenerationStopTokens,
      'modelGenerationStopSource': modelGenerationStopSource,
      'modelSegmentCount': modelSegmentCount,
      'modelLoadableSegmentIndex': modelLoadableSegmentIndex,
      'modelLoadableSegmentOffset': modelLoadableSegmentOffset,
      'modelLoadableSegmentBytes': modelLoadableSegmentBytes,
      'modelSignatureCount': modelSignatureCount,
      'modelSignatures': modelSignatures,
      'modelGraphCompiled': modelGraphCompiled,
      'modelGraphFullyAccelerated': modelGraphFullyAccelerated,
      'modelGraphLayout': modelGraphLayout,
      'modelGraphSegments': modelGraphSegments,
      'modelGraphDecodeSegmentIndex': modelGraphDecodeSegmentIndex,
      'modelGraphEmbedderSegmentIndex': modelGraphEmbedderSegmentIndex,
      'modelGraphPerLayerSegmentIndex': modelGraphPerLayerSegmentIndex,
      'modelGraphAuxiliaryCompiled': modelGraphAuxiliaryCompiled,
      'modelGraphAuxiliaryInvoked': modelGraphAuxiliaryInvoked,
      'modelGraphAuxiliaryOutputBytes': modelGraphAuxiliaryOutputBytes,
      'modelGraphAuxiliaryMessage': modelGraphAuxiliaryMessage,
      'modelGraphDecodeCompiled': modelGraphDecodeCompiled,
      'modelGraphDecodeInvoked': modelGraphDecodeInvoked,
      'modelGraphDecodeOutputBytes': modelGraphDecodeOutputBytes,
      'modelGraphDecodeLogitsBytes': modelGraphDecodeLogitsBytes,
      'modelGraphDecodeGreedyTokenId': modelGraphDecodeGreedyTokenId,
      'modelGraphDecodeTopTokenIds': modelGraphDecodeTopTokenIds,
      'modelGraphDecodeTopLogits': modelGraphDecodeTopLogits,
      'modelGraphDecodeTopTokenTexts': modelGraphDecodeTopTokenTexts,
      'modelGraphDecodeMessage': modelGraphDecodeMessage,
      'modelGraphMessage': modelGraphMessage,
      'modelGraphInputCount': modelGraphInputCount,
      'modelGraphOutputCount': modelGraphOutputCount,
      'modelGraphKvCacheCount': modelGraphKvCacheCount,
      'modelGraphKvCacheInputCount': modelGraphKvCacheInputCount,
      'modelGraphKvCacheOutputCount': modelGraphKvCacheOutputCount,
      'modelGraphLogitsOutput': modelGraphLogitsOutput,
      'modelGraphTokenInputCount': modelGraphTokenInputCount,
      'modelGraphEmbeddingInputCount': modelGraphEmbeddingInputCount,
      'modelGraphPerLayerEmbeddingInputCount':
          modelGraphPerLayerEmbeddingInputCount,
      'modelGraphPositionInputCount': modelGraphPositionInputCount,
      'modelGraphMaskInputCount': modelGraphMaskInputCount,
      'modelGraphParamInputCount': modelGraphParamInputCount,
      'modelGraphInputBytes': modelGraphInputBytes,
      'modelGraphOutputBytes': modelGraphOutputBytes,
      'modelGraphIoSummary': modelGraphIoSummary,
      'modelGraphDecodeInputs': modelGraphDecodeInputs,
      'modelGraphDecodeOutputs': modelGraphDecodeOutputs,
      'modelGraphInvocationPlan': modelGraphInvocationPlan,
      'nextStep': nextStep,
      'checks': checks,
    };
  }

  static Map<String, bool> _parseChecks(Object? value) {
    if (value is! Map) {
      return const {};
    }
    return Map.unmodifiable(
      value.map((key, entry) => MapEntry(key.toString(), entry == true)),
    );
  }
}

class AqliEdgeOperationRequest {
  const AqliEdgeOperationRequest({
    required this.prompt,
    this.modelPath = 'memory://example-model',
    this.format = AqliEdgeModelFormat.litert,
    this.mode = 'text',
    this.inputPath,
    this.voice,
    this.outputPath,
    this.maxGeneratedTokens,
  });

  final String prompt;
  final String modelPath;
  final AqliEdgeModelFormat format;
  final String mode;
  final String? inputPath;
  final String? voice;
  final String? outputPath;
  final int? maxGeneratedTokens;

  String get nativePrompt =>
      nativeOperationPrompt(mode: mode, prompt: prompt, inputPath: inputPath);

  String? get normalizedInputPath {
    final normalized = inputPath?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  Map<String, Object> toMap() {
    final input = normalizedInputPath;
    return {
      'prompt': nativePrompt,
      'modelPath': modelPath,
      'format': format.value,
      'mode': mode,
      ...input == null ? const <String, Object>{} : {'inputPath': input},
      if (voice != null && voice!.trim().isNotEmpty) 'voice': voice!,
      if (outputPath != null && outputPath!.trim().isNotEmpty)
        'outputPath': outputPath!,
      if (maxGeneratedTokens != null && maxGeneratedTokens! > 0)
        'maxGeneratedTokens': maxGeneratedTokens!,
    };
  }
}

String nativeOperationPrompt({
  required String mode,
  required String prompt,
  String? inputPath,
}) {
  final trimmedPrompt = prompt.trim();
  final input = inputPath?.trim();
  if (input == null || input.isEmpty) {
    return trimmedPrompt;
  }
  final normalizedMode = mode.trim().toLowerCase();
  if (_isSpeechInputMode(normalizedMode)) {
    return input;
  }
  if (_isVisionInputMode(normalizedMode)) {
    if (trimmedPrompt.isEmpty) {
      return 'image: $input';
    }
    return 'image: $input\nprompt: $trimmedPrompt';
  }
  if (trimmedPrompt.isEmpty) {
    return 'input: $input';
  }
  return 'input: $input\nprompt: $trimmedPrompt';
}

bool _isSpeechInputMode(String mode) {
  return mode == 'stt' || mode == 'speech-to-text' || mode == 'whisper';
}

bool _isVisionInputMode(String mode) {
  return mode == 'vision' ||
      mode == 'multimodal' ||
      mode == 'image-segmentation' ||
      mode == 'video-segmentation';
}

class AqliEdgeTextRequest extends AqliEdgeOperationRequest {
  const AqliEdgeTextRequest({
    required super.prompt,
    super.modelPath = 'memory://example-model',
    super.format = AqliEdgeModelFormat.litert,
    super.mode = 'text',
    super.inputPath,
    super.voice,
    super.outputPath,
    super.maxGeneratedTokens,
  });
}

class AqliEdgeTokenText {
  const AqliEdgeTokenText({required this.tokenId, required this.text});

  final int tokenId;
  final String text;

  Map<String, Object> toMap() {
    return {'tokenId': tokenId, 'text': text};
  }
}

class AqliEdgeTokenLogit {
  const AqliEdgeTokenLogit({required this.tokenId, required this.logit});

  final int tokenId;
  final double logit;

  Map<String, Object> toMap() {
    return {'tokenId': tokenId, 'logit': logit};
  }
}

class AqliEdgeTextFileCacheMetrics {
  const AqliEdgeTextFileCacheMetrics({
    this.hits = 0,
    this.misses = 0,
    this.ownedReads = 0,
    this.evictions = 0,
    this.invalidations = 0,
    this.activeSlots = 0,
    this.pinnedSlots = 0,
    this.staleSlots = 0,
    this.activeBytes = 0,
  });

  factory AqliEdgeTextFileCacheMetrics.parse(String? text) {
    final source = text?.trim();
    if (source == null ||
        source.isEmpty ||
        source == 'none' ||
        source == 'unresolved') {
      return const AqliEdgeTextFileCacheMetrics();
    }
    final values = <String, int>{};
    for (final part in source.split('/')) {
      final separator = part.indexOf(':');
      if (separator <= 0 || separator == part.length - 1) {
        continue;
      }
      final key = part.substring(0, separator).trim();
      final value = int.tryParse(part.substring(separator + 1).trim());
      if (value != null) {
        values[key] = value;
      }
    }
    return AqliEdgeTextFileCacheMetrics(
      hits: values['hits'] ?? 0,
      misses: values['misses'] ?? 0,
      ownedReads: values['owned'] ?? 0,
      evictions: values['evictions'] ?? 0,
      invalidations: values['invalidations'] ?? 0,
      activeSlots: values['slots'] ?? 0,
      pinnedSlots: values['pinned'] ?? 0,
      staleSlots: values['stale'] ?? 0,
      activeBytes: values['bytes'] ?? 0,
    );
  }

  final int hits;
  final int misses;
  final int ownedReads;
  final int evictions;
  final int invalidations;
  final int activeSlots;
  final int pinnedSlots;
  final int staleSlots;
  final int activeBytes;

  int get reads => hits + misses + ownedReads;

  bool get hasAny =>
      hits > 0 ||
      misses > 0 ||
      ownedReads > 0 ||
      evictions > 0 ||
      invalidations > 0 ||
      activeSlots > 0 ||
      pinnedSlots > 0 ||
      staleSlots > 0 ||
      activeBytes > 0;

  Map<String, Object> toMap() {
    return {
      'hits': hits,
      'misses': misses,
      'ownedReads': ownedReads,
      'evictions': evictions,
      'invalidations': invalidations,
      'activeSlots': activeSlots,
      'pinnedSlots': pinnedSlots,
      'staleSlots': staleSlots,
      'activeBytes': activeBytes,
      'reads': reads,
    };
  }
}

class AqliEdgeTokenLookupCacheMetrics {
  const AqliEdgeTokenLookupCacheMetrics({
    this.hits = 0,
    this.misses = 0,
    this.stores = 0,
    this.evictions = 0,
    this.activeSlots = 0,
  });

  factory AqliEdgeTokenLookupCacheMetrics.parse(String? text) {
    final source = text?.trim();
    if (source == null ||
        source.isEmpty ||
        source == 'none' ||
        source == 'unresolved') {
      return const AqliEdgeTokenLookupCacheMetrics();
    }
    final values = <String, int>{};
    for (final part in source.split('/')) {
      final separator = part.indexOf(':');
      if (separator <= 0 || separator == part.length - 1) {
        continue;
      }
      final key = part.substring(0, separator).trim();
      final value = int.tryParse(part.substring(separator + 1).trim());
      if (value != null) {
        values[key] = value;
      }
    }
    return AqliEdgeTokenLookupCacheMetrics(
      hits: values['hits'] ?? 0,
      misses: values['misses'] ?? 0,
      stores: values['stores'] ?? 0,
      evictions: values['evictions'] ?? 0,
      activeSlots: values['slots'] ?? 0,
    );
  }

  final int hits;
  final int misses;
  final int stores;
  final int evictions;
  final int activeSlots;

  int get lookups => hits + misses;

  bool get hasAny =>
      hits > 0 || misses > 0 || stores > 0 || evictions > 0 || activeSlots > 0;

  Map<String, Object> toMap() {
    return {
      'hits': hits,
      'misses': misses,
      'stores': stores,
      'evictions': evictions,
      'activeSlots': activeSlots,
      'lookups': lookups,
    };
  }
}

class AqliEdgeTokenizerIndexCacheMetrics {
  const AqliEdgeTokenizerIndexCacheMetrics({
    this.hits = 0,
    this.misses = 0,
    this.builds = 0,
    this.evictions = 0,
    this.activeSlots = 0,
    this.activeEntries = 0,
    this.truncatedSlots = 0,
  });

  factory AqliEdgeTokenizerIndexCacheMetrics.parse(String? text) {
    final source = text?.trim();
    if (source == null ||
        source.isEmpty ||
        source == 'none' ||
        source == 'unresolved') {
      return const AqliEdgeTokenizerIndexCacheMetrics();
    }
    final values = <String, int>{};
    for (final part in source.split('/')) {
      final separator = part.indexOf(':');
      if (separator <= 0 || separator == part.length - 1) {
        continue;
      }
      final key = part.substring(0, separator).trim();
      final value = int.tryParse(part.substring(separator + 1).trim());
      if (value != null) {
        values[key] = value;
      }
    }
    return AqliEdgeTokenizerIndexCacheMetrics(
      hits: values['hits'] ?? 0,
      misses: values['misses'] ?? 0,
      builds: values['builds'] ?? 0,
      evictions: values['evictions'] ?? 0,
      activeSlots: values['slots'] ?? 0,
      activeEntries: values['entries'] ?? 0,
      truncatedSlots: values['truncated'] ?? 0,
    );
  }

  final int hits;
  final int misses;
  final int builds;
  final int evictions;
  final int activeSlots;
  final int activeEntries;
  final int truncatedSlots;

  int get lookups => hits + misses;

  bool get hasAny =>
      hits > 0 ||
      misses > 0 ||
      builds > 0 ||
      evictions > 0 ||
      activeSlots > 0 ||
      activeEntries > 0 ||
      truncatedSlots > 0;

  Map<String, Object> toMap() {
    return {
      'hits': hits,
      'misses': misses,
      'builds': builds,
      'evictions': evictions,
      'activeSlots': activeSlots,
      'activeEntries': activeEntries,
      'truncatedSlots': truncatedSlots,
      'lookups': lookups,
    };
  }
}

class AqliEdgeTextResult {
  const AqliEdgeTextResult({
    required this.rawText,
    this.fields = const {},
    this.generatedTokenIds = const [],
  });

  factory AqliEdgeTextResult.parse(String text) {
    final fields = _parseNativeDiagnosticFields(text);
    return AqliEdgeTextResult(
      rawText: text,
      fields: fields,
      generatedTokenIds: _parseIntList(fields['generatedTokens']),
    );
  }

  final String rawText;
  final Map<String, String> fields;
  final List<int> generatedTokenIds;

  bool get hasNativeDiagnostics => fields.isNotEmpty;

  String get promptFormat => fields['promptFormat'] ?? '';

  String get tokenizerPath => fields['tokenizer'] ?? '';

  String get tokenizerStatus => fields['tokenizerStatus'] ?? '';

  String get tokenizerMode => fields['tokenizerMode'] ?? '';

  bool get tokenizerReady {
    final status = tokenizerStatus.trim().toLowerCase();
    if (status == 'ready') {
      return true;
    }
    final path = tokenizerPath.trim().toLowerCase();
    return _isVisibleNativeValue(path);
  }

  bool get nativePreviewNeedsTokenizer {
    if (tokenizerReady) {
      return false;
    }

    final tokenizer = tokenizerPath.trim().toLowerCase();
    final status = tokenizerStatus.trim().toLowerCase();
    final promptTokens = (fields['promptTokens'] ?? '').trim().toLowerCase();
    final promptTokenTexts = (fields['promptTokenTexts'] ?? '')
        .trim()
        .toLowerCase();
    final generatedTokenTexts = (fields['generatedTokenTexts'] ?? '')
        .trim()
        .toLowerCase();
    final generatedPreview = generatedTextPreview.trim().toLowerCase();
    final textStatus = generatedTextStatus.trim().toLowerCase();
    return tokenizer == 'unresolved' ||
        status == 'unresolved' ||
        promptTokens == 'unresolved' ||
        promptTokenTexts == 'unresolved' ||
        generatedTokenTexts == 'unresolved' ||
        generatedPreview == 'unresolved' ||
        textStatus == 'tokenizer-unresolved';
  }

  String get generatedTextPreview =>
      _unescapeNativeValue(fields['generatedTextPreview'] ?? '');

  String get generatedTextStatus => fields['generatedTextStatus'] ?? '';

  bool get hasGeneratedTextPreview =>
      _isVisibleNativeValue(generatedTextPreview.trim());

  String get generatedTokenTexts => fields['generatedTokenTexts'] ?? '';

  List<AqliEdgeTokenText> get generatedTokenTextEntries =>
      _parseTokenTextEntries(fields['generatedTokenTexts']);

  bool get generatedStopped => fields['generatedStopped'] == 'true';

  int get generatedStopTokenId =>
      int.tryParse(fields['generatedStopToken'] ?? '') ?? -1;

  String get generatedStopTokenText =>
      _unescapeNativeValue(fields['generatedStopTokenText'] ?? '');

  int get generatedTokenCount =>
      int.tryParse(fields['generatedTokenCount'] ?? '') ??
      generatedTokenIds.length;

  int get requestedGeneratedTokens =>
      int.tryParse(fields['requestedGeneratedTokens'] ?? '') ?? 0;

  List<int> get generationStopTokenIds =>
      _parseIntList(fields['generationStopTokens']);

  String get generationStopSource => fields['generationStopSource'] ?? '';

  String get generationConfigPath => fields['generationConfig'] ?? '';

  String get textFileCache => fields['textFileCache'] ?? '';

  AqliEdgeTextFileCacheMetrics get textFileCacheMetrics =>
      AqliEdgeTextFileCacheMetrics.parse(textFileCache);

  String get tokenLookupCache => fields['tokenLookupCache'] ?? '';

  AqliEdgeTokenLookupCacheMetrics get tokenLookupCacheMetrics =>
      AqliEdgeTokenLookupCacheMetrics.parse(tokenLookupCache);

  String get tokenTextCache => fields['tokenTextCache'] ?? '';

  AqliEdgeTokenLookupCacheMetrics get tokenTextCacheMetrics =>
      AqliEdgeTokenLookupCacheMetrics.parse(tokenTextCache);

  String get tokenizerIndexCache => fields['tokenizerIndexCache'] ?? '';

  AqliEdgeTokenizerIndexCacheMetrics get tokenizerIndexCacheMetrics =>
      AqliEdgeTokenizerIndexCacheMetrics.parse(tokenizerIndexCache);

  int get promptBytes => int.tryParse(fields['promptBytes'] ?? '') ?? 0;

  String get inputPath => fields['inputPath'] ?? '';

  String get inputPrompt => _unescapeNativeValue(fields['inputPrompt'] ?? '');

  String get inputKind => fields['inputKind'] ?? '';

  bool get inputReadable => fields['inputReadable'] == 'true';

  int get inputBytes => int.tryParse(fields['inputBytes'] ?? '') ?? 0;

  String get inputMessage => _unescapeNativeValue(fields['inputMessage'] ?? '');

  int get nativeCompiledCount => int.tryParse(fields['compiled'] ?? '') ?? 0;

  int get nativeInvokedCount => int.tryParse(fields['invoked'] ?? '') ?? 0;

  String get decodeCacheStatus => fields['decodeCache'] ?? '';

  int get decodeSessionPrepareCount =>
      int.tryParse(fields['sessionPrepares'] ?? '') ?? 0;

  int get decodeSessionCacheHitCount =>
      int.tryParse(fields['sessionCacheHits'] ?? '') ?? 0;

  int get decodeMillis => int.tryParse(fields['decodeMillis'] ?? '') ?? 0;

  int get decodeSetupMillis =>
      int.tryParse(fields['decodeSetupMillis'] ?? '') ?? 0;

  int get decodeLoopMillis =>
      int.tryParse(fields['decodeLoopMillis'] ?? '') ?? 0;

  int get decodeSteps => int.tryParse(fields['decodeSteps'] ?? '') ?? 0;

  int get promptDecodeSteps =>
      int.tryParse(fields['promptDecodeSteps'] ?? '') ?? 0;

  int get generatedDecodeSteps =>
      int.tryParse(fields['generatedDecodeSteps'] ?? '') ?? 0;

  double get decodeMillisPerStep =>
      double.tryParse(fields['decodeMillisPerStep'] ?? '') ?? 0;

  double get decodeStepsPerSecond =>
      double.tryParse(fields['decodeStepsPerSecond'] ?? '') ?? 0;

  double get decodeLoopMillisPerStep =>
      double.tryParse(fields['decodeLoopMillisPerStep'] ?? '') ?? 0;

  double get decodeLoopStepsPerSecond =>
      double.tryParse(fields['decodeLoopStepsPerSecond'] ?? '') ?? 0;

  double get generatedTokensPerSecond =>
      double.tryParse(fields['generatedTokensPerSecond'] ?? '') ?? 0;

  double get generatedLoopTokensPerSecond =>
      double.tryParse(fields['generatedLoopTokensPerSecond'] ?? '') ?? 0;

  int get logitsBytes => int.tryParse(fields['logitsBytes'] ?? '') ?? 0;

  int get outputBytes => int.tryParse(fields['outputBytes'] ?? '') ?? 0;

  int get promptTokenCount =>
      int.tryParse(fields['promptTokenCount'] ?? '') ?? 0;

  int get promptTokenLimit =>
      int.tryParse(fields['promptTokenLimit'] ?? '') ?? 0;

  bool get promptTruncated => fields['promptTruncated'] == 'true';

  String get promptTextPreview =>
      _unescapeNativeValue(fields['promptTextPreview'] ?? '');

  List<int> get promptTokenIds => _parseIntList(fields['promptTokens']);

  List<AqliEdgeTokenText> get promptTokenTextEntries =>
      _parseTokenTextEntries(fields['promptTokenTexts']);

  int get nextGreedyTokenId =>
      int.tryParse(fields['nextGreedyToken'] ?? '') ?? -1;

  List<int> get nextTopTokenIds => _parseIntList(fields['nextTopTokens']);

  List<AqliEdgeTokenText> get nextTopTokenTextEntries =>
      _parseTokenTextEntries(fields['nextTopTokenTexts']);

  List<AqliEdgeTokenLogit> get topLogitEntries =>
      _parseTokenLogitEntries(fields['topLogits']);

  String get displayText {
    final preview = generatedTextPreview.trim();
    return hasGeneratedTextPreview ? preview : rawText;
  }

  Map<String, Object> toMap() {
    return {
      'rawText': rawText,
      'fields': fields,
      'generatedTokenIds': generatedTokenIds,
      'generatedTokenCount': generatedTokenCount,
      'requestedGeneratedTokens': requestedGeneratedTokens,
      'generationStopTokenIds': generationStopTokenIds,
      'generationStopSource': generationStopSource,
      'generationConfigPath': generationConfigPath,
      'textFileCache': textFileCache,
      'textFileCacheMetrics': textFileCacheMetrics.toMap(),
      'tokenLookupCache': tokenLookupCache,
      'tokenLookupCacheMetrics': tokenLookupCacheMetrics.toMap(),
      'tokenTextCache': tokenTextCache,
      'tokenTextCacheMetrics': tokenTextCacheMetrics.toMap(),
      'tokenizerIndexCache': tokenizerIndexCache,
      'tokenizerIndexCacheMetrics': tokenizerIndexCacheMetrics.toMap(),
      'promptBytes': promptBytes,
      'inputPath': inputPath,
      'inputPrompt': inputPrompt,
      'inputKind': inputKind,
      'inputReadable': inputReadable,
      'inputBytes': inputBytes,
      'inputMessage': inputMessage,
      'nativeCompiledCount': nativeCompiledCount,
      'nativeInvokedCount': nativeInvokedCount,
      'decodeCacheStatus': decodeCacheStatus,
      'decodeSessionPrepareCount': decodeSessionPrepareCount,
      'decodeSessionCacheHitCount': decodeSessionCacheHitCount,
      'decodeMillis': decodeMillis,
      'decodeSetupMillis': decodeSetupMillis,
      'decodeLoopMillis': decodeLoopMillis,
      'decodeSteps': decodeSteps,
      'promptDecodeSteps': promptDecodeSteps,
      'generatedDecodeSteps': generatedDecodeSteps,
      'decodeMillisPerStep': decodeMillisPerStep,
      'decodeStepsPerSecond': decodeStepsPerSecond,
      'decodeLoopMillisPerStep': decodeLoopMillisPerStep,
      'decodeLoopStepsPerSecond': decodeLoopStepsPerSecond,
      'generatedTokensPerSecond': generatedTokensPerSecond,
      'generatedLoopTokensPerSecond': generatedLoopTokensPerSecond,
      'logitsBytes': logitsBytes,
      'outputBytes': outputBytes,
      'promptTokenCount': promptTokenCount,
      'promptTokenLimit': promptTokenLimit,
      'promptTruncated': promptTruncated,
      'promptFormat': promptFormat,
      'promptTextPreview': promptTextPreview,
      'promptTokenIds': promptTokenIds,
      'promptTokenTextEntries': promptTokenTextEntries
          .map((entry) => entry.toMap())
          .toList(),
      'tokenizerPath': tokenizerPath,
      'tokenizerStatus': tokenizerStatus,
      'tokenizerMode': tokenizerMode,
      'tokenizerReady': tokenizerReady,
      'nativePreviewNeedsTokenizer': nativePreviewNeedsTokenizer,
      'nextGreedyTokenId': nextGreedyTokenId,
      'nextTopTokenIds': nextTopTokenIds,
      'nextTopTokenTextEntries': nextTopTokenTextEntries
          .map((entry) => entry.toMap())
          .toList(),
      'topLogitEntries': topLogitEntries.map((entry) => entry.toMap()).toList(),
      'generatedTokenTextEntries': generatedTokenTextEntries
          .map((entry) => entry.toMap())
          .toList(),
      'generatedStopped': generatedStopped,
      'generatedStopTokenId': generatedStopTokenId,
      'generatedStopTokenText': generatedStopTokenText,
      'generatedTextPreview': generatedTextPreview,
      'generatedTextStatus': generatedTextStatus,
      'hasGeneratedTextPreview': hasGeneratedTextPreview,
      'displayText': displayText,
    };
  }

  static const Set<String> _nativeFieldNames = {
    'promptBytes',
    'format',
    'mode',
    'inputPath',
    'inputPrompt',
    'inputKind',
    'inputReadable',
    'inputBytes',
    'inputMessage',
    'voice',
    'output',
    'promptTokenCount',
    'promptTokenLimit',
    'promptTruncated',
    'promptTokens',
    'promptTokenTexts',
    'promptTextPreview',
    'promptFormat',
    'seedToken',
    'compiled',
    'invoked',
    'decodeCache',
    'sessionPrepares',
    'sessionCacheHits',
    'decodeMillis',
    'decodeSetupMillis',
    'decodeLoopMillis',
    'decodeSteps',
    'promptDecodeSteps',
    'generatedDecodeSteps',
    'decodeMillisPerStep',
    'decodeStepsPerSecond',
    'decodeLoopMillisPerStep',
    'decodeLoopStepsPerSecond',
    'generatedTokensPerSecond',
    'generatedLoopTokensPerSecond',
    'requestedGeneratedTokens',
    'generationStopTokens',
    'generationStopSource',
    'generatedTokenCount',
    'generatedTokens',
    'generatedTokenTexts',
    'generatedTextPreview',
    'generatedTextStatus',
    'generatedStopped',
    'generatedStopToken',
    'generatedStopTokenText',
    'nextGreedyToken',
    'nextTopTokens',
    'nextTopTokenTexts',
    'topLogits',
    'logitsBytes',
    'outputBytes',
    'tokenizer',
    'tokenizerStatus',
    'tokenizerMode',
    'generationConfig',
    'textFileCache',
    'tokenLookupCache',
    'tokenTextCache',
    'tokenizerIndexCache',
    'model',
    'delegate',
    'profile',
    'decode',
    'note',
  };

  static Map<String, String> _parseNativeDiagnosticFields(String text) {
    final open = text.indexOf('(');
    final close = text.lastIndexOf(')');
    if (open < 0 || close <= open) {
      return const {};
    }
    final body = text.substring(open + 1, close);
    final fields = <String, String>{};
    var cursor = 0;

    while (cursor < body.length) {
      final equals = body.indexOf('=', cursor);
      if (equals < 0) {
        break;
      }
      final key = body.substring(cursor, equals).trim();
      if (!_nativeFieldNames.contains(key)) {
        break;
      }
      final valueStart = equals + 1;
      var valueEnd = body.length;
      for (var scan = valueStart; scan < body.length - 2; scan++) {
        if (body.codeUnitAt(scan) != 44 || body.codeUnitAt(scan + 1) != 32) {
          continue;
        }
        final rest = body.substring(scan + 2);
        final nextEquals = rest.indexOf('=');
        if (nextEquals <= 0) {
          continue;
        }
        final nextKey = rest.substring(0, nextEquals);
        if (_nativeFieldNames.contains(nextKey)) {
          valueEnd = scan;
          break;
        }
      }
      fields[key] = body.substring(valueStart, valueEnd);
      cursor = valueEnd >= body.length ? body.length : valueEnd + 2;
    }

    return fields.isEmpty ? const {} : Map.unmodifiable(fields);
  }

  static List<int> _parseIntList(String? csv) {
    if (csv == null || csv.trim().isEmpty || csv == 'none') {
      return const [];
    }
    final values = csv
        .split(',')
        .map((part) => int.tryParse(part.trim()))
        .whereType<int>()
        .toList();
    return List.unmodifiable(values);
  }

  static List<AqliEdgeTokenText> _parseTokenTextEntries(String? value) {
    final entries = _parseNativeIntValuePairs(value)
        .map(
          (entry) => AqliEdgeTokenText(
            tokenId: entry.key,
            text: _unescapeNativeValue(entry.value),
          ),
        )
        .toList();
    return List.unmodifiable(entries);
  }

  static List<AqliEdgeTokenLogit> _parseTokenLogitEntries(String? value) {
    final entries = <AqliEdgeTokenLogit>[];
    for (final entry in _parseNativeIntValuePairs(value)) {
      final logit = double.tryParse(entry.value.trim());
      if (logit != null) {
        entries.add(AqliEdgeTokenLogit(tokenId: entry.key, logit: logit));
      }
    }
    return List.unmodifiable(entries);
  }

  static List<MapEntry<int, String>> _parseNativeIntValuePairs(String? value) {
    final source = value?.trim();
    if (source == null ||
        source.isEmpty ||
        source == 'none' ||
        source == 'unresolved') {
      return const [];
    }

    final entries = <MapEntry<int, String>>[];
    var cursor = 0;
    while (cursor < source.length) {
      while (cursor < source.length &&
          (source.codeUnitAt(cursor) == 44 ||
              source.codeUnitAt(cursor) == 32)) {
        cursor++;
      }
      final keyStart = cursor;
      while (cursor < source.length) {
        final unit = source.codeUnitAt(cursor);
        if (unit < 48 || unit > 57) {
          break;
        }
        cursor++;
      }
      if (cursor == keyStart ||
          cursor >= source.length ||
          source.codeUnitAt(cursor) != 61) {
        break;
      }
      final tokenId = int.tryParse(source.substring(keyStart, cursor));
      if (tokenId == null) {
        break;
      }

      cursor++;
      final valueStart = cursor;
      var valueEnd = source.length;
      for (var scan = cursor; scan < source.length; scan++) {
        if (source.codeUnitAt(scan) != 44) {
          continue;
        }
        var probe = scan + 1;
        while (probe < source.length && source.codeUnitAt(probe) == 32) {
          probe++;
        }
        final nextKeyStart = probe;
        while (probe < source.length) {
          final unit = source.codeUnitAt(probe);
          if (unit < 48 || unit > 57) {
            break;
          }
          probe++;
        }
        if (probe > nextKeyStart &&
            probe < source.length &&
            source.codeUnitAt(probe) == 61) {
          valueEnd = scan;
          break;
        }
      }

      entries.add(MapEntry(tokenId, source.substring(valueStart, valueEnd)));
      cursor = valueEnd >= source.length ? source.length : valueEnd + 1;
    }
    return List.unmodifiable(entries);
  }

  static bool _isVisibleNativeValue(String value) {
    return value.isNotEmpty && value != 'unresolved' && value != 'none';
  }

  static String _unescapeNativeValue(String value) {
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final char = value[i];
      if (char != '\\' || i + 1 >= value.length) {
        buffer.write(char);
        continue;
      }
      final next = value[++i];
      switch (next) {
        case 'n':
          buffer.write('\n');
          break;
        case 'r':
          buffer.write('\r');
          break;
        case 't':
          buffer.write('\t');
          break;
        case '"':
          buffer.write('"');
          break;
        case '\\':
          buffer.write('\\');
          break;
        default:
          buffer.write(next);
          break;
      }
    }
    return buffer.toString();
  }
}
