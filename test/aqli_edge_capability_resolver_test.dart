import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_capability.dart';
import 'package:aqli_edge/aqli_edge_capability_resolver.dart';

AqliEdgeCapabilityManifest manifest({
  bool backendLinked = true,
  bool operationRunnable = true,
  bool verified = true,
  bool offline = true,
}) => AqliEdgeCapabilityManifest.fromJsonMap({
  'schemaVersion': 2,
  'runtime': {'name': 'aqli_edge', 'version': '1.0', 'origin': 'test'},
  'target': {'platform': 'android', 'abis': ['arm64-v8a']},
  'formats': [{'id': 'litert', 'policy': 'execution-priority', 'extensions': ['.tflite']}],
  'backends': [{
    'id': 'litert', 'linked': backendLinked, 'packaged': true,
    'verified': verified, 'accelerators': ['cpu'],
  }],
  'operations': [{
    'id': 'embeddings', 'declared': true, 'available': operationRunnable,
    'compatible': operationRunnable, 'runnable': operationRunnable,
    'verified': verified && operationRunnable, 'offline': offline && operationRunnable,
    'backend': 'litert', 'modelIds': ['embeddinggemma'],
  }],
  'models': [{
    'id': 'embeddinggemma', 'family': 'embeddinggemma', 'format': 'litert',
    'runtime': 'litert', 'operations': ['embeddings'],
  }],
  'artifacts': [],
});

AqliEdgeCapabilitySnapshot snapshot({
  String id = 'device-snapshot-1',
  Set<String> installed = const {'embeddinggemma'},
  bool backendLinked = true,
  bool operationRunnable = true,
  bool verified = true,
  bool offline = true,
}) => AqliEdgeCapabilitySnapshot(
  id: id,
  manifest: manifest(
    backendLinked: backendLinked,
    operationRunnable: operationRunnable,
    verified: verified,
    offline: offline,
  ),
  platform: 'android',
  abi: 'arm64-v8a',
  installedModelIds: installed,
);

void main() {
  const resolver = AqliEdgeCapabilityResolver();

  test('selects a deterministic installed offline model', () {
    final result = resolver.resolve(
      snapshot: snapshot(),
      request: const AqliEdgeCapabilityRequest(operationId: 'embeddings'),
    );
    expect(result.isRunnable, isTrue);
    expect(result.selected?.modelId, 'embeddinggemma');
    expect(result.selected?.offlineCapable, isTrue);
    expect(result.selected?.verified, isTrue);
    expect(result.snapshotId, 'device-snapshot-1');
  });

  test('does not confuse declared model with installed model', () {
    final result = resolver.resolve(
      snapshot: snapshot(installed: const {}),
      request: const AqliEdgeCapabilityRequest(operationId: 'embeddings'),
    );
    expect(result.isRunnable, isFalse);
    expect(result.candidates.single.declared, isTrue);
    expect(result.candidates.single.installed, isFalse);
    expect(result.candidates.single.runnable, isFalse);
    expect(result.blockers.join(' '), contains('not installed'));
  });

  test('rejects backend that is not linked and packaged', () {
    final result = resolver.resolve(
      snapshot: snapshot(backendLinked: false),
      request: const AqliEdgeCapabilityRequest(operationId: 'embeddings'),
    );
    expect(result.isRunnable, isFalse);
    expect(result.candidates.single.available, isFalse);
  });

  test('does not claim runnable when operation is not runnable', () {
    final result = resolver.resolve(
      snapshot: snapshot(operationRunnable: false),
      request: const AqliEdgeCapabilityRequest(
        operationId: 'embeddings',
        requireOffline: false,
      ),
    );
    expect(result.isRunnable, isFalse);
  });

  test('enforces verified and offline requirements independently', () {
    final unverified = resolver.resolve(
      snapshot: snapshot(verified: false),
      request: const AqliEdgeCapabilityRequest(
        operationId: 'embeddings',
        requireVerified: true,
        requireOffline: false,
      ),
    );
    final onlineOnly = resolver.resolve(
      snapshot: snapshot(offline: false),
      request: const AqliEdgeCapabilityRequest(
        operationId: 'embeddings',
        requireVerified: false,
        requireOffline: true,
      ),
    );
    expect(unverified.isRunnable, isFalse);
    expect(onlineOnly.isRunnable, isFalse);
  });

  test('allows inspection without requiring installation', () {
    final result = resolver.resolve(
      snapshot: snapshot(installed: const {}),
      request: const AqliEdgeCapabilityRequest(
        operationId: 'embeddings',
        requireInstalledModel: false,
      ),
    );
    expect(result.isRunnable, isTrue);
    expect(result.selected?.installed, isFalse);
  });

  test('fails closed for unknown operations', () {
    final result = resolver.resolve(
      snapshot: snapshot(),
      request: const AqliEdgeCapabilityRequest(operationId: 'unknown-op'),
    );
    expect(result.isRunnable, isFalse);
    expect(result.candidates, isEmpty);
    expect(result.blockers.single, contains('not declared'));
  });

  test('rejects stale capability snapshots', () {
    expect(
      () => resolver.resolve(
        snapshot: snapshot(id: 'new-snapshot'),
        request: const AqliEdgeCapabilityRequest(operationId: 'embeddings'),
        expectedSnapshotId: 'old-snapshot',
      ),
      throwsStateError,
    );
  });

  test('resolution ordering and output are stable for the same snapshot', () {
    final first = resolver.resolve(
      snapshot: snapshot(),
      request: const AqliEdgeCapabilityRequest(operationId: 'embeddings'),
    );
    final second = resolver.resolve(
      snapshot: snapshot(),
      request: const AqliEdgeCapabilityRequest(operationId: 'embeddings'),
    );
    expect(first.candidates.map((e) => e.modelId), second.candidates.map((e) => e.modelId));
    expect(first.selected?.backendId, second.selected?.backendId);
  });
}
