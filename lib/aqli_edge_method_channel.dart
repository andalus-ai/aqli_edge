import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'aqli_edge_capability.dart';
import 'aqli_edge_platform_interface.dart';
import 'aqli_edge_profile.dart';
import 'aqli_edge_ffi.dart';

/// An implementation of [AqliEdgePlatform] that uses method channels.
class MethodChannelAqliEdge extends AqliEdgePlatform {
  MethodChannelAqliEdge({AqliEdgeFFI? ffi}) : _ffi = ffi ?? AqliEdgeFFI();

  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('aqli_edge');

  final AqliEdgeFFI _ffi;

  @override
  Future<String?> getPlatformVersion() async {
    try {
      final version = await methodChannel.invokeMethod<String>(
        'getPlatformVersion',
      );
      if (version != null) return version;
    } catch (_) {}

    return _ffi.getVersion() ?? 'Unknown native version';
  }

  @override
  Future<AqliEdgeCapabilityManifest> getCapabilityManifest() async {
    try {
      final response = await methodChannel.invokeMapMethod<Object?, Object?>(
        'getCapabilityManifest',
      );
      if (response != null) return AqliEdgeCapabilityManifest.fromJsonMap(response);
    } on MissingPluginException {
      // Older native binaries use the legacy profile below.
    } on FormatException {
      // Stale or unsupported manifests must never enable an operation.
    }
    try {
      final raw = await rootBundle.loadString(
        'packages/aqli_edge/assets/aqli_edge_capability.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final runtime = decoded['runtime'];
        final origin = runtime is Map ? runtime['origin']?.toString() : null;
        if (origin != 'unconfigured-package-default') {
          return AqliEdgeCapabilityManifest.fromJsonMap(decoded);
        }
      }
    } catch (_) {
      // Fall back to legacy metadata without granting execution readiness.
    }
    return AqliEdgeCapabilityManifest.fromLegacyProfile(await getRuntimeProfile());
  }

  @override
  Future<AqliEdgeProfile> getRuntimeProfile() async {
    try {
      final profile = await methodChannel.invokeMapMethod<Object?, Object?>(
        'getRuntimeProfile',
      );
      if (profile != null) {
        return AqliEdgeProfile.fromMap(profile);
      }
    } on MissingPluginException {
      // fallback
    }

    final ffiProfile = _loadProfileFromFfi();
    if (ffiProfile != null) {
      return ffiProfile;
    }

    return _loadBundledProfile();
  }

  @override
  Future<AqliEdgeNativeRuntimeInfo> getNativeRuntimeInfo() async {
    try {
      final info = await methodChannel.invokeMapMethod<Object?, Object?>(
        'getNativeRuntimeInfo',
      );
      if (info == null) {
        return await _loadBundledBuildInfoWithFfiDelegates();
      }
      final bundled = await _loadBundledBuildInfoMap();
      final mergedInfo = {...?bundled, ...info};
      _applyFfiRuntimeMetadata(mergedInfo);
      final liveDelegates =
          await _loadNativeDelegatesFromChannel() ??
          _loadNativeDelegatesFromFfi();
      if (liveDelegates != null) {
        _applyLiveDelegateStatus(mergedInfo, liveDelegates);
      }
      return AqliEdgeNativeRuntimeInfo.fromMap({...mergedInfo});
    } on MissingPluginException {
      return await _loadBundledBuildInfoWithFfiDelegates();
    }
  }

  @override
  Future<List<AqliEdgeNativeDelegate>> getNativeDelegates() async {
    final delegates = await _loadNativeDelegatesFromChannel();
    if (delegates != null) {
      return delegates;
    }
    final ffiDelegates = _loadNativeDelegatesFromFfi();
    if (ffiDelegates != null) {
      return ffiDelegates;
    }
    return const [
      AqliEdgeNativeDelegate(
        name: 'aqli-edge-bridge',
        kind: 'bridge',
        format: '*',
        linked: true,
        runnable: true,
        message: 'bridge smoke delegate is available',
      ),
      AqliEdgeNativeDelegate(
        name: 'aqli-litert-native',
        kind: 'litert',
        format: 'litert',
        linked: false,
        runnable: false,
        message: 'LiteRT native delegate is not linked into this runtime yet',
      ),
      AqliEdgeNativeDelegate(
        name: 'aqli-onnx-native',
        kind: 'onnx',
        format: 'onnx',
        linked: false,
        runnable: false,
        message: 'ONNX native delegate is not linked into this runtime yet',
      ),
    ];
  }

  Future<List<AqliEdgeNativeDelegate>?>
  _loadNativeDelegatesFromChannel() async {
    try {
      final response = await methodChannel.invokeMethod<Object>(
        'getNativeDelegates',
      );
      return _decodeNativeDelegates(response);
    } on MissingPluginException {
      // Keep host-only tests useful before platform-specific native code exists.
    }
    return null;
  }

  List<AqliEdgeNativeDelegate>? _loadNativeDelegatesFromFfi() {
    return _decodeNativeDelegates(_ffi.getDelegates());
  }

  AqliEdgeProfile? _loadProfileFromFfi() {
    final profile = <dynamic, dynamic>{};
    final ffiProfileJson = _ffi.getProfile();
    if (ffiProfileJson != null) {
      try {
        final decoded = jsonDecode(ffiProfileJson);
        if (decoded is Map) {
          profile.addAll(decoded);
        }
      } catch (_) {}
    }
    _applyFfiRuntimeMetadata(profile);
    if (profile.isEmpty) {
      return null;
    }
    return AqliEdgeProfile.fromMap(profile);
  }

  void _applyFfiRuntimeMetadata(Map<dynamic, dynamic> info) {
    final version = _ffi.getVersion()?.trim();
    if (version != null && version.isNotEmpty) {
      info['version'] = version;
    }

    final buildProfile = _ffi.getBuildProfile()?.trim();
    if (buildProfile != null && buildProfile.isNotEmpty) {
      info['buildProfile'] = buildProfile;
    }

    final formats = _ffi.getModelFormats();
    if (formats != null && formats.isNotEmpty) {
      info['modelFormats'] = formats;
    }

    final features = _ffi.getMobileFeatures();
    if (features != null && features.isNotEmpty) {
      info['mobileFeatures'] = features;
    }

    info['ffiModelCache'] = _ffi.modelCacheSnapshot.toMap();
  }

  List<AqliEdgeNativeDelegate>? _decodeNativeDelegates(Object? response) {
    try {
      final decoded = response is String ? jsonDecode(response) : response;
      if (decoded is Iterable) {
        return decoded
            .whereType<Map>()
            .map(AqliEdgeNativeDelegate.fromMap)
            .toList(growable: false);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  void _applyLiveDelegateStatus(
    Map<Object?, Object?> info,
    List<AqliEdgeNativeDelegate> delegates,
  ) {
    AqliEdgeNativeDelegate? delegateFor(AqliEdgeModelFormat format) {
      for (final delegate in delegates) {
        if (delegate.matchesFormat(format)) {
          return delegate;
        }
      }
      return null;
    }

    final litert = delegateFor(AqliEdgeModelFormat.litert);
    if (litert != null) {
      info['litertRuntimeLinked'] = litert.linked;
      info['litertTextGenerationRunnable'] = litert.runnable;
    }

    final onnx = delegateFor(AqliEdgeModelFormat.onnx);
    if (onnx != null) {
      info['onnxRuntimeLinked'] = onnx.linked;
      info['onnxTextGenerationRunnable'] = onnx.runnable;
    }
  }

  @override
  Future<AqliEdgeModelProbe> probeModel(
    AqliEdgeModelProbeRequest request,
  ) async {
    try {
      final response = await methodChannel.invokeMethod<Object>(
        'probeModel',
        request.toMap(),
      );
      if (response is String) {
        final decoded = jsonDecode(response);
        if (decoded is Map) {
          return AqliEdgeModelProbe.fromMap(decoded);
        }
      }
      if (response is Map) {
        return AqliEdgeModelProbe.fromMap(response);
      }
    } on MissingPluginException {
      // Keep host-only tests useful before platform-specific code is linked.
    }
    final ffiProbe = _ffi.probeModel(request);
    if (ffiProbe != null) {
      return ffiProbe;
    }
    return AqliEdgeModelProbe.fallback(request, await getRuntimeProfile());
  }

  @override
  Future<AqliEdgeAdapterDiagnostics> getAdapterDiagnostics(
    AqliEdgeModelProbeRequest request,
  ) async {
    try {
      final response = await methodChannel.invokeMethod<Object>(
        'getAdapterDiagnostics',
        request.toMap(),
      );
      if (response is String) {
        final decoded = jsonDecode(response);
        if (decoded is Map) {
          return AqliEdgeAdapterDiagnostics.fromMap(decoded);
        }
      }
      if (response is Map) {
        return AqliEdgeAdapterDiagnostics.fromMap(response);
      }
    } on MissingPluginException {
      // Fall back to the probe surface for host-only tests.
    }
    final ffiDiagnostics = _ffi.getAdapterDiagnostics(request);
    if (ffiDiagnostics != null) {
      return ffiDiagnostics;
    }
    return AqliEdgeAdapterDiagnostics.fromProbe(await probeModel(request));
  }

  @override
  Future<void> warmModel(AqliEdgeModelProbeRequest request) async {
    try {
      await methodChannel.invokeMethod<void>('warmModel', request.toMap());
    } on MissingPluginException {
      _ffi.warmModel(request);
    }
  }

  @override
  Future<void> releaseModelCache() async {
    try {
      await methodChannel.invokeMethod<void>('releaseModelCache');
    } on MissingPluginException {
      _ffi.releaseModelCache();
    }
  }

  @override
  Future<String> runText(AqliEdgeOperationRequest request) async {
    return _invokeOperationMethod('runText', request);
  }

  @override
  Future<String> runOperation(AqliEdgeOperationRequest request) async {
    try {
      final response = await methodChannel.invokeMethod<String>(
        'runOperation',
        request.toMap(),
      );
      if (response != null) {
        return response;
      }
    } on MissingPluginException {
      // Older plugin binaries only expose runText; keep the operation facade usable.
    }
    return runText(request);
  }

  @override
  Stream<String> runOperationStream(AqliEdgeOperationRequest request) {
    if (_ffi.isLoaded) {
      return _ffi.runOperationStream(request);
    }
    // Fallback if FFI is not available (which it should be on mobile for this plugin).
    // We could return a single element stream using the method channel.
    return Stream.fromFuture(_invokeOperationMethod('runOperation', request));
  }

  Future<String> _invokeOperationMethod(
    String method,
    AqliEdgeOperationRequest request,
  ) async {
    try {
      final response = await methodChannel.invokeMethod<String>(
        method,
        request.toMap(),
      );
      if (response != null) {
        return response;
      }
    } on MissingPluginException {
      // Keep the example useful before platform-specific native code is linked.
    }
    final ffiResponse = _ffi.runOperation(request);
    if (ffiResponse != null) {
      return ffiResponse;
    }
    return 'aqli_edge Dart fallback accepted prompt '
        '(${request.nativePrompt.length} bytes)';
  }

  Future<AqliEdgeProfile> _loadBundledProfile() async {
    try {
      final raw = await rootBundle.loadString(
        'packages/aqli_edge/assets/aqli_edge_profile.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return AqliEdgeProfile.fromMap(decoded);
      }
    } catch (_) {
      return AqliEdgeProfile.mobileDefault;
    }
    return AqliEdgeProfile.mobileDefault;
  }

  Future<AqliEdgeNativeRuntimeInfo>
  _loadBundledBuildInfoWithFfiDelegates() async {
    final decoded = await _loadBundledBuildInfoMap() ?? <dynamic, dynamic>{};
    _applyFfiRuntimeMetadata(decoded);
    final delegates = _loadNativeDelegatesFromFfi();
    if (delegates != null) {
      _applyLiveDelegateStatus(decoded, delegates);
    }
    return AqliEdgeNativeRuntimeInfo.fromMap(decoded);
  }

  Future<Map<dynamic, dynamic>?> _loadBundledBuildInfoMap() async {
    try {
      final raw = await rootBundle.loadString(
        'packages/aqli_edge/assets/aqli_edge_build.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded;
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}
