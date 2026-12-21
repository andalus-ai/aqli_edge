import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'aqli_edge_capability.dart';
import 'aqli_edge_method_channel.dart';
import 'aqli_edge_profile.dart';

abstract class AqliEdgePlatform extends PlatformInterface {
  /// Constructs a AqliEdgePlatform.
  AqliEdgePlatform() : super(token: _token);

  static final Object _token = Object();

  static AqliEdgePlatform _instance = MethodChannelAqliEdge();

  /// The default instance of [AqliEdgePlatform] to use.
  ///
  /// Defaults to [MethodChannelAqliEdge].
  static AqliEdgePlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [AqliEdgePlatform] when
  /// they register themselves.
  static set instance(AqliEdgePlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }

  Future<AqliEdgeCapabilityManifest> getCapabilityManifest() {
    throw UnimplementedError('capabilityManifest() has not been implemented.');
  }

  Future<AqliEdgeProfile> getRuntimeProfile() {
    throw UnimplementedError('runtimeProfile() has not been implemented.');
  }

  Future<AqliEdgeNativeRuntimeInfo> getNativeRuntimeInfo() {
    throw UnimplementedError('nativeRuntimeInfo() has not been implemented.');
  }

  Future<List<AqliEdgeNativeDelegate>> getNativeDelegates() {
    throw UnimplementedError('nativeDelegates() has not been implemented.');
  }

  Future<AqliEdgeModelProbe> probeModel(AqliEdgeModelProbeRequest request) {
    throw UnimplementedError('probeModel() has not been implemented.');
  }

  Future<AqliEdgeAdapterDiagnostics> getAdapterDiagnostics(
    AqliEdgeModelProbeRequest request,
  ) {
    throw UnimplementedError(
      'getAdapterDiagnostics() has not been implemented.',
    );
  }

  Future<void> warmModel(AqliEdgeModelProbeRequest request) {
    throw UnimplementedError('warmModel() has not been implemented.');
  }

  Future<void> releaseModelCache() {
    throw UnimplementedError('releaseModelCache() has not been implemented.');
  }

  Future<String> runOperation(AqliEdgeOperationRequest request) {
    return runText(request);
  }

  /// Runs an operation natively and yields tokens as they are generated.
  Stream<String> runOperationStream(AqliEdgeOperationRequest request) {
    throw UnimplementedError('runOperationStream() has not been implemented.');
  }

  Future<String> runText(AqliEdgeOperationRequest request) {
    throw UnimplementedError('runText() has not been implemented.');
  }
}
