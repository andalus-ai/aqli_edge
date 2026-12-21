import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'aqli_edge_profile.dart';

const _ok = 0;
const _bufferTooSmall = 3;

String aqliEdgeStatusCodeName(int status) {
  switch (status) {
    case 0:
      return 'AQLI_EDGE_OK';
    case 1:
      return 'AQLI_EDGE_INVALID_ARGUMENT';
    case 2:
      return 'AQLI_EDGE_UNSUPPORTED_FORMAT';
    case 3:
      return 'AQLI_EDGE_BUFFER_TOO_SMALL';
    case 4:
      return 'AQLI_EDGE_BACKEND_NOT_LINKED';
    case 5:
      return 'AQLI_EDGE_UNSUPPORTED_FEATURE';
    case 6:
      return 'AQLI_EDGE_DELEGATE_NOT_READY';
  }
  return 'AQLI_EDGE_ERROR_$status';
}

typedef _GetRuntimeStringC = Pointer<Utf8> Function();
typedef _GetRuntimeStringDart = Pointer<Utf8> Function();

typedef _SupportsStringC = Int32 Function(Pointer<Utf8>);
typedef _SupportsStringDart = int Function(Pointer<Utf8>);

typedef _OpenModelC =
    Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Uint64>);
typedef _OpenModelDart =
    int Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Uint64>);

typedef _CloseModelC = Int32 Function(Uint64);
typedef _CloseModelDart = int Function(int);

typedef _WarmModelC = Int32 Function(Uint64, Pointer<Utf8>);
typedef _WarmModelDart = int Function(int, Pointer<Utf8>);

typedef _ReadModelJsonC =
    Int32 Function(
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Size>,
    );
typedef _ReadModelJsonDart =
    int Function(
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Size>,
    );

typedef _RunOperationC =
    Int32 Function(
      Uint64,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Int32,
      Pointer<Utf8>,
      Pointer<Size>,
    );
typedef _RunOperationDart =
    int Function(
      int,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      int,
      Pointer<Utf8>,
      Pointer<Size>,
    );

typedef _TokenCallbackC =
    Void Function(
      Pointer<Utf8> text,
      Int32 tokenId,
      Int32 isFinal,
      Pointer<Void> userData,
    );

typedef _RunOperationStreamingC =
    Int32 Function(
      Uint64,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Int32,
      Pointer<NativeFunction<_TokenCallbackC>>,
      Pointer<Void>,
      Pointer<Utf8>,
      Pointer<Size>,
    );
typedef _RunOperationStreamingDart =
    int Function(
      int,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      int,
      Pointer<NativeFunction<_TokenCallbackC>>,
      Pointer<Void>,
      Pointer<Utf8>,
      Pointer<Size>,
    );

/// Error thrown when the Aqli Edge native FFI runtime returns a failure.
class AqliEdgeFfiException implements Exception {
  const AqliEdgeFfiException(this.status, this.message);

  final int status;
  final String message;

  String get code => aqliEdgeStatusCodeName(status);

  String get displayMessage {
    final trimmed = message.trim();
    return trimmed.isEmpty ? code : '$code: $trimmed';
  }

  @override
  String toString() => displayMessage;
}

/// Snapshot of the direct FFI model cache used by host and desktop fallback paths.
class AqliEdgeFfiModelCacheSnapshot {
  const AqliEdgeFfiModelCacheSnapshot({
    required this.hasOpenModel,
    required this.openCount,
    required this.cacheHitCount,
    required this.releaseCount,
    this.format,
    this.modelPath,
  });

  final bool hasOpenModel;
  final String? format;
  final String? modelPath;
  final int openCount;
  final int cacheHitCount;
  final int releaseCount;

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
}

/// Loads and calls the generated Aqli Edge native runtime through Dart FFI.
class AqliEdgeFFI {
  AqliEdgeFFI({
    Iterable<String> libraryCandidates = const [],
    bool includeDefaultCandidates = true,
  }) {
    for (final candidate in libraryCandidates) {
      try {
        if (_bindLibrary(DynamicLibrary.open(candidate))) {
          return;
        }
      } catch (_) {
        _clearBindings();
      }
    }

    if (includeDefaultCandidates) {
      for (final lib in _openRuntimeLibraryCandidates()) {
        if (_bindLibrary(lib)) {
          return;
        }
      }
    }
  }

  _GetRuntimeStringDart? _getVersion;
  _GetRuntimeStringDart? _getProfile;
  _GetRuntimeStringDart? _getModelFormats;
  _GetRuntimeStringDart? _getMobileFeatures;
  _GetRuntimeStringDart? _getBuildProfile;
  _GetRuntimeStringDart? _getDelegates;
  _GetRuntimeStringDart? _getLastError;
  _SupportsStringDart? _supportsFormat;
  _SupportsStringDart? _supportsFeature;
  _OpenModelDart? _openModel;
  _CloseModelDart? _closeModel;
  _WarmModelDart? _warmModel;
  _ReadModelJsonDart? _probeModel;
  _ReadModelJsonDart? _adapterDiagnostics;
  _RunOperationDart? _runOperation;
  _RunOperationStreamingDart? _runOperationStreaming;
  int? _runOperationStreamingAddress;
  bool _isLoaded = false;
  int _cachedModelHandle = 0;
  String? _cachedModelFormat;
  String? _cachedModelPath;
  int _modelOpenCount = 0;
  int _modelCacheHitCount = 0;
  int _modelReleaseCount = 0;

  bool get isLoaded => _isLoaded;

  bool get canRunOperation =>
      _isLoaded &&
      _openModel != null &&
      _closeModel != null &&
      _runOperation != null &&
      _runOperationStreaming != null;

  bool get canProbeModel => _isLoaded && _probeModel != null;

  bool get canReadAdapterDiagnostics =>
      _isLoaded && _adapterDiagnostics != null;

  AqliEdgeFfiModelCacheSnapshot get modelCacheSnapshot {
    return AqliEdgeFfiModelCacheSnapshot(
      hasOpenModel: _cachedModelHandle != 0,
      format: _cachedModelFormat,
      modelPath: _cachedModelPath,
      openCount: _modelOpenCount,
      cacheHitCount: _modelCacheHitCount,
      releaseCount: _modelReleaseCount,
    );
  }

  String? getVersion() {
    return _readString(_getVersion);
  }

  String? getProfile() {
    return _readString(_getProfile);
  }

  String? getBuildProfile() {
    return _readString(_getBuildProfile);
  }

  List<String>? getModelFormats() {
    return _readCsv(_getModelFormats);
  }

  List<String>? getMobileFeatures() {
    return _readCsv(_getMobileFeatures);
  }

  String? getDelegates() {
    return _readString(_getDelegates);
  }

  bool? supportsFormat(AqliEdgeModelFormat format) {
    return _supportsString(_supportsFormat, format.value);
  }

  bool? supportsFeature(AqliEdgeFeature feature) {
    return _supportsString(_supportsFeature, feature.value);
  }

  AqliEdgeModelProbe? probeModel(AqliEdgeModelProbeRequest request) {
    final json = _readNativeModelJson(_probeModel, request);
    if (json == null) {
      return null;
    }
    final decoded = jsonDecode(json);
    if (decoded is Map) {
      return AqliEdgeModelProbe.fromMap(decoded);
    }
    throw const AqliEdgeFfiException(
      -1,
      'aqli_edge native probe_model returned non-object JSON',
    );
  }

  AqliEdgeAdapterDiagnostics? getAdapterDiagnostics(
    AqliEdgeModelProbeRequest request,
  ) {
    final json = _readNativeModelJson(_adapterDiagnostics, request);
    if (json == null) {
      return null;
    }
    final decoded = jsonDecode(json);
    if (decoded is Map) {
      return AqliEdgeAdapterDiagnostics.fromMap(decoded);
    }
    throw const AqliEdgeFfiException(
      -1,
      'aqli_edge native adapter_diagnostics returned non-object JSON',
    );
  }

  String? runOperation(AqliEdgeOperationRequest request) {
    if (!canRunOperation) {
      return null;
    }

    final promptPtr = request.nativePrompt.toNativeUtf8();
    final modePtr = request.mode.toNativeUtf8();
    final voicePtr = _optionalNativeUtf8(request.voice);
    final outputPathPtr = _optionalNativeUtf8(request.outputPath);
    final outputLengthPtr = calloc<Size>();
    Pointer<Utf8> outputPtr = nullptr;
    try {
      return _withCachedModelHandle(
        format: request.format.value,
        modelPath: request.modelPath,
        body: (handle) {
          var status = _runOperation!(
            handle,
            promptPtr,
            modePtr,
            voicePtr,
            outputPathPtr,
            request.maxGeneratedTokens ?? 0,
            nullptr,
            outputLengthPtr,
          );
          if (status != _bufferTooSmall || outputLengthPtr.value <= 0) {
            _throwNativeStatus(status);
          }

          outputPtr = calloc<Uint8>(outputLengthPtr.value).cast<Utf8>();
          status = _runOperation!(
            handle,
            promptPtr,
            modePtr,
            voicePtr,
            outputPathPtr,
            request.maxGeneratedTokens ?? 0,
            outputPtr,
            outputLengthPtr,
          );
          if (status != _ok) {
            _throwNativeStatus(status);
          }
          return outputPtr.toDartString();
        },
      );
    } finally {
      calloc.free(promptPtr);
      calloc.free(modePtr);
      if (voicePtr != nullptr) {
        calloc.free(voicePtr);
      }
      if (outputPathPtr != nullptr) {
        calloc.free(outputPathPtr);
      }
      if (outputPtr != nullptr) {
        calloc.free(outputPtr);
      }
      calloc.free(outputLengthPtr);
    }
  }

  bool warmModel(AqliEdgeModelProbeRequest request) {
    if (!canRunOperation || _warmModel == null) {
      return false;
    }
    final modePtr = request.mode.toNativeUtf8();
    try {
      _withCachedModelHandle(
        format: request.format.value,
        modelPath: request.modelPath,
        body: (handle) {
          final status = _warmModel!(handle, modePtr);
          if (status != _ok) {
            _throwNativeStatus(status);
          }
        },
      );
      return true;
    } finally {
      calloc.free(modePtr);
    }
  }

  void releaseModelCache() {
    if (_cachedModelHandle == 0) {
      return;
    }
    final close = _closeModel;
    if (close != null) {
      close(_cachedModelHandle);
    }
    _cachedModelHandle = 0;
    _cachedModelFormat = null;
    _cachedModelPath = null;
    _modelReleaseCount += 1;
  }

  String? _readNativeModelJson(
    _ReadModelJsonDart? reader,
    AqliEdgeModelProbeRequest request,
  ) {
    if (!_isLoaded || reader == null) {
      return null;
    }

    final formatPtr = request.format.value.toNativeUtf8();
    final modelPathPtr = request.modelPath.toNativeUtf8();
    final modePtr = request.mode.toNativeUtf8();
    final outputLengthPtr = calloc<Size>();
    Pointer<Utf8> outputPtr = nullptr;
    try {
      var status = reader(
        formatPtr,
        modelPathPtr,
        modePtr,
        nullptr,
        outputLengthPtr,
      );
      if (status != _bufferTooSmall || outputLengthPtr.value <= 0) {
        _throwNativeStatus(status);
      }

      outputPtr = calloc<Uint8>(outputLengthPtr.value).cast<Utf8>();
      status = reader(
        formatPtr,
        modelPathPtr,
        modePtr,
        outputPtr,
        outputLengthPtr,
      );
      if (status != _ok) {
        _throwNativeStatus(status);
      }
      return outputPtr.toDartString();
    } finally {
      calloc.free(formatPtr);
      calloc.free(modelPathPtr);
      calloc.free(modePtr);
      if (outputPtr != nullptr) {
        calloc.free(outputPtr);
      }
      calloc.free(outputLengthPtr);
    }
  }

  Stream<String> runOperationStream(AqliEdgeOperationRequest request) async* {
    if (!canRunOperation || _runOperationStreaming == null) {
      throw StateError('Native streaming not available');
    }
    final port = ReceivePort();

    final funcPtr = _runOperationStreamingAddress;
    if (funcPtr == null) {
      throw StateError('runOperationStreaming address not found');
    }

    // Ensure model is opened and get the handle.
    _withCachedModelHandle(
      format: request.format.value,
      modelPath: request.modelPath,
      body: (handle) {
        final sendPort = port.sendPort;
        final nativePrompt = request.nativePrompt;
        final mode = request.mode;
        final voice = request.voice;
        final outputPath = request.outputPath;
        final maxGeneratedTokens = request.maxGeneratedTokens;
        // We run the blocking C function in an isolate
        // We use a static method to prevent lexical scope capturing of the ReceivePort.
        _spawnNativeStream(
          sendPort: sendPort,
          funcPtr: funcPtr,
          handle: handle,
          nativePrompt: nativePrompt,
          mode: mode,
          voice: voice,
          outputPath: outputPath,
          maxGeneratedTokens: maxGeneratedTokens,
        );
      },
    );

    await for (final message in port) {
      final text = message['text'] as String;
      final isFinal = message['isFinal'] as int;
      if (text.isNotEmpty) {
        yield text;
      }
      if (isFinal != 0) {
        port.close();
      }
    }
  }

  T _withCachedModelHandle<T>({
    required String format,
    required String modelPath,
    required T Function(int handle) body,
  }) {
    final handle = _modelHandleFor(format, modelPath);
    return body(handle);
  }

  int _modelHandleFor(String format, String modelPath) {
    if (_cachedModelHandle != 0 &&
        _cachedModelFormat == format &&
        _cachedModelPath == modelPath) {
      _modelCacheHitCount += 1;
      return _cachedModelHandle;
    }

    releaseModelCache();
    final open = _openModel;
    if (open == null) {
      throw const AqliEdgeFfiException(
        -1,
        'aqli_edge native open_model symbol is not available',
      );
    }

    final formatPtr = format.toNativeUtf8();
    final modelPathPtr = modelPath.toNativeUtf8();
    final handlePtr = calloc<Uint64>();
    try {
      final status = open(formatPtr, modelPathPtr, handlePtr);
      if (status != _ok || handlePtr.value == 0) {
        _throwNativeStatus(status);
      }
      _cachedModelHandle = handlePtr.value;
      _cachedModelFormat = format;
      _cachedModelPath = modelPath;
      _modelOpenCount += 1;
      return _cachedModelHandle;
    } finally {
      calloc.free(formatPtr);
      calloc.free(modelPathPtr);
      calloc.free(handlePtr);
    }
  }

  bool _bindLibrary(DynamicLibrary lib) {
    try {
      _getVersion = _lookupRuntimeString(lib, 'aqli_edge_runtime_version');
      _getProfile = _lookupRuntimeString(lib, 'aqli_edge_runtime_profile_json');
      _getModelFormats = _lookupOptionalRuntimeString(
        lib,
        'aqli_edge_runtime_model_formats_csv',
      );
      _getMobileFeatures = _lookupOptionalRuntimeString(
        lib,
        'aqli_edge_runtime_mobile_features_csv',
      );
      _getBuildProfile = _lookupOptionalRuntimeString(
        lib,
        'aqli_edge_runtime_build_profile',
      );
      _getDelegates = _lookupRuntimeString(
        lib,
        'aqli_edge_runtime_delegates_json',
      );
      _getLastError = _lookupOptionalRuntimeString(
        lib,
        'aqli_edge_runtime_last_error',
      );
      _supportsFormat = _lookupOptional<NativeFunction<_SupportsStringC>>(
        lib,
        'aqli_edge_runtime_supports_format',
      )?.asFunction();
      _supportsFeature = _lookupOptional<NativeFunction<_SupportsStringC>>(
        lib,
        'aqli_edge_runtime_supports_feature',
      )?.asFunction();
      _openModel = _lookupOptional<NativeFunction<_OpenModelC>>(
        lib,
        'aqli_edge_runtime_open_model',
      )?.asFunction();
      _closeModel = _lookupOptional<NativeFunction<_CloseModelC>>(
        lib,
        'aqli_edge_runtime_close_model',
      )?.asFunction();
      _warmModel = _lookupOptional<NativeFunction<_WarmModelC>>(
        lib,
        'aqli_edge_runtime_warm_model',
      )?.asFunction();
      _probeModel = _lookupOptional<NativeFunction<_ReadModelJsonC>>(
        lib,
        'aqli_edge_runtime_probe_model',
      )?.asFunction();
      _adapterDiagnostics = _lookupOptional<NativeFunction<_ReadModelJsonC>>(
        lib,
        'aqli_edge_runtime_adapter_diagnostics',
      )?.asFunction();
      _runOperation = _lookupOptional<NativeFunction<_RunOperationC>>(
        lib,
        'aqli_edge_runtime_run_operation',
      )?.asFunction();
      final streamingFunc =
          _lookupOptional<NativeFunction<_RunOperationStreamingC>>(
            lib,
            'aqli_edge_runtime_run_operation_streaming',
          );
      _runOperationStreaming = streamingFunc?.asFunction();
      _runOperationStreamingAddress = streamingFunc?.address;
      _runOperation ??= _lookupOptional<NativeFunction<_RunOperationC>>(
        lib,
        'aqli_edge_runtime_infer_with_options',
      )?.asFunction();
      _isLoaded = true;
      return true;
    } catch (_) {
      _clearBindings();
      return false;
    }
  }

  Iterable<DynamicLibrary> _openRuntimeLibraryCandidates() sync* {
    final candidates = <String>[];
    if (Platform.isIOS || Platform.isMacOS) {
      try {
        yield DynamicLibrary.executable();
      } catch (_) {
        // Continue with packaged library candidates below.
      }
      candidates.addAll(const [
        'libaqli_edge_runtime.dylib',
        'aqli_edge_runtime.framework/aqli_edge_runtime',
      ]);
    } else if (Platform.isAndroid || Platform.isLinux) {
      candidates.add('libaqli_edge_runtime.so');
    } else if (Platform.isWindows) {
      candidates.add('aqli_edge_runtime.dll');
    }

    for (final candidate in candidates) {
      try {
        yield DynamicLibrary.open(candidate);
      } catch (_) {
        // Try the next platform-specific library name.
      }
    }
  }

  _GetRuntimeStringDart _lookupRuntimeString(
    DynamicLibrary library,
    String symbol,
  ) {
    return library
        .lookup<NativeFunction<_GetRuntimeStringC>>(symbol)
        .asFunction();
  }

  _GetRuntimeStringDart? _lookupOptionalRuntimeString(
    DynamicLibrary library,
    String symbol,
  ) {
    return _lookupOptional<NativeFunction<_GetRuntimeStringC>>(
      library,
      symbol,
    )?.asFunction();
  }

  Pointer<T>? _lookupOptional<T extends NativeType>(
    DynamicLibrary library,
    String symbol,
  ) {
    try {
      return library.lookup<T>(symbol);
    } catch (_) {
      return null;
    }
  }

  String? _readString(_GetRuntimeStringDart? getter) {
    if (!_isLoaded || getter == null) return null;
    try {
      final ptr = getter();
      if (ptr == nullptr) {
        return null;
      }
      return ptr.toDartString();
    } catch (_) {
      return null;
    }
  }

  List<String>? _readCsv(_GetRuntimeStringDart? getter) {
    final raw = _readString(getter);
    if (raw == null) {
      return null;
    }
    final values = raw
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    if (values.isEmpty) {
      return null;
    }
    return values;
  }

  bool? _supportsString(_SupportsStringDart? supports, String value) {
    if (!_isLoaded || supports == null) {
      return null;
    }
    final valuePtr = value.toNativeUtf8();
    try {
      return supports(valuePtr) != 0;
    } finally {
      calloc.free(valuePtr);
    }
  }

  Pointer<Utf8> _optionalNativeUtf8(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) {
      return nullptr;
    }
    return text.toNativeUtf8();
  }

  String _lastErrorText() {
    final text = _readString(_getLastError)?.trim();
    if (text == null || text.isEmpty) {
      return 'aqli_edge native FFI call failed';
    }
    return text;
  }

  Never _throwNativeStatus(int status) {
    throw AqliEdgeFfiException(status, _lastErrorText());
  }

  void _clearBindings() {
    _getVersion = null;
    _getProfile = null;
    _getModelFormats = null;
    _getMobileFeatures = null;
    _getBuildProfile = null;
    _getDelegates = null;
    _getLastError = null;
    _supportsFormat = null;
    _supportsFeature = null;
    _openModel = null;
    _closeModel = null;
    _warmModel = null;
    _probeModel = null;
    _adapterDiagnostics = null;
    _runOperation = null;
    _runOperationStreaming = null;
    _runOperationStreamingAddress = null;
    _isLoaded = false;
    _cachedModelHandle = 0;
    _cachedModelFormat = null;
    _cachedModelPath = null;
    _modelOpenCount = 0;
    _modelCacheHitCount = 0;
    _modelReleaseCount = 0;
  }

  static Future<void> _spawnNativeStream({
    required SendPort sendPort,
    required int funcPtr,
    required int handle,
    required String nativePrompt,
    required String mode,
    required String? voice,
    required String? outputPath,
    required int? maxGeneratedTokens,
  }) {
    return Isolate.run(
      () => _runStreamingNativeFunction(
        sendPort: sendPort,
        funcPtr: funcPtr,
        handle: handle,
        nativePrompt: nativePrompt,
        mode: mode,
        voice: voice,
        outputPath: outputPath,
        maxGeneratedTokens: maxGeneratedTokens,
      ),
    );
  }
}

void _runStreamingNativeFunction({
  required SendPort sendPort,
  required int funcPtr,
  required int handle,
  required String nativePrompt,
  required String mode,
  required String? voice,
  required String? outputPath,
  required int? maxGeneratedTokens,
}) {
  final runFunc = Pointer<NativeFunction<_RunOperationStreamingC>>.fromAddress(
    funcPtr,
  ).asFunction<_RunOperationStreamingDart>();

  final promptPtr = nativePrompt.toNativeUtf8();
  final modePtr = mode.toNativeUtf8();
  final voicePtr = voice?.isNotEmpty == true ? voice!.toNativeUtf8() : nullptr;
  final outputPathPtr = outputPath?.isNotEmpty == true
      ? outputPath!.toNativeUtf8()
      : nullptr;
  final outputLengthPtr = calloc<Size>();

  final nativeCallable = NativeCallable<_TokenCallbackC>.isolateLocal((
    Pointer<Utf8> text,
    int tokenId,
    int isFinal,
    Pointer<Void> userData,
  ) {
    sendPort.send({'text': text.toDartString(), 'isFinal': isFinal});
  });

  try {
    runFunc(
      handle,
      promptPtr,
      modePtr,
      voicePtr,
      outputPathPtr,
      maxGeneratedTokens ?? 0,
      nativeCallable.nativeFunction,
      nullptr,
      nullptr,
      outputLengthPtr,
    );
  } finally {
    nativeCallable.close();
    calloc.free(promptPtr);
    calloc.free(modePtr);
    if (voicePtr != nullptr) calloc.free(voicePtr);
    if (outputPathPtr != nullptr) calloc.free(outputPathPtr);
    calloc.free(outputLengthPtr);
  }
}
