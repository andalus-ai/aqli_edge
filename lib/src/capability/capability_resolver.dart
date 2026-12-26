import '../../aqli_edge_capability.dart' as capability;

enum AqliEdgeCandidateStatus {
  declared,
  available,
  compatible,
  runnable,
  verified,
  offlineCapable,
  blocked,
}

class AqliEdgeCapabilitySnapshot {
  AqliEdgeCapabilitySnapshot({
    required this.id,
    required this.manifest,
    required this.platform,
    required this.abi,
    required Set<String> installedModelIds,
  }) : installedModelIds = Set.unmodifiable(installedModelIds) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'must not be empty');
    }
    if (platform.trim().isEmpty || abi.trim().isEmpty) {
      throw ArgumentError('platform and abi must not be empty');
    }
  }

  final String id;
  final capability.AqliEdgeCapabilityManifest manifest;
  final String platform;
  final String abi;
  final Set<String> installedModelIds;
}

class AqliEdgeCapabilityRequest {
  const AqliEdgeCapabilityRequest({
    required this.operationId,
    this.requireVerified = false,
    this.requireOffline = true,
  });

  final String operationId;
  final bool requireVerified;
  final bool requireOffline;
}

class AqliEdgeCapabilityCandidate {
  const AqliEdgeCapabilityCandidate({
    required this.modelId,
    required this.backendId,
    required this.status,
    required this.declared,
    required this.installed,
    required this.available,
    required this.formatRegistered,
    required this.compatible,
    required this.runnable,
    required this.verified,
    required this.offlineCapable,
    required this.reasons,
  });

  final String modelId;
  final String backendId;
  final AqliEdgeCandidateStatus status;
  final bool declared;
  final bool installed;
  final bool available;
  final bool formatRegistered;
  final bool compatible;
  final bool runnable;
  final bool verified;
  final bool offlineCapable;
  final List<String> reasons;
}

class AqliEdgeCapabilityResolution {
  AqliEdgeCapabilityResolution({
    required this.snapshotId,
    required this.operationId,
    required List<AqliEdgeCapabilityCandidate> candidates,
    required this.selected,
    required List<String> blockers,
  })  : candidates = List.unmodifiable(candidates),
        blockers = List.unmodifiable(blockers);

  final String snapshotId;
  final String operationId;
  final List<AqliEdgeCapabilityCandidate> candidates;
  final AqliEdgeCapabilityCandidate? selected;
  final List<String> blockers;

  bool get isRunnable => selected != null;
}

/// Pure, deterministic capability resolution. This class never loads a model,
/// probes a device, initializes a backend, or performs network/filesystem I/O.
class AqliEdgeCapabilityResolver {
  const AqliEdgeCapabilityResolver();

  AqliEdgeCapabilityResolution resolve({
    required AqliEdgeCapabilitySnapshot snapshot,
    required AqliEdgeCapabilityRequest request,
    String? expectedSnapshotId,
  }) {
    if (expectedSnapshotId != null && expectedSnapshotId != snapshot.id) {
      throw StateError(
        'Capability snapshot is stale: expected "$expectedSnapshotId", '
        'received "${snapshot.id}"',
      );
    }
    if (request.operationId.trim().isEmpty) {
      throw ArgumentError.value(
        request.operationId,
        'operationId',
        'must not be empty',
      );
    }

    final operation = snapshot.manifest.operation(request.operationId);
    if (operation == null || !operation.declared) {
      return AqliEdgeCapabilityResolution(
        snapshotId: snapshot.id,
        operationId: request.operationId,
        candidates: const [],
        selected: null,
        blockers: ['Operation "${request.operationId}" is not declared'],
      );
    }

    final declaredModelIds = operation.modelIds.toSet();
    final models = snapshot.manifest.models.where((model) {
      final operations = model['operations'];
      return operations is List && operations.contains(request.operationId) &&
          (declaredModelIds.isEmpty || declaredModelIds.contains(model['id']));
    }).toList()
      ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));

    final candidates = <AqliEdgeCapabilityCandidate>[];
    for (final model in models) {
      final modelId = model['id'] as String;
      final backendId = model['runtime'] as String;
      capability.AqliEdgeBackendCapability? backend;
      for (final item in snapshot.manifest.backends) {
        if (item.id == backendId) {
          backend = item;
          break;
        }
      }
      final installed = snapshot.installedModelIds.contains(modelId);
      final formatId = model['format'] as String;
      final formatRegistered = snapshot.manifest.formats.any(
        (format) => format['id'] == formatId &&
            format['policy'] == 'execution-priority',
      );
      final targetAbis = snapshot.manifest.target['abis'];
      final compatible = snapshot.manifest.target['platform'] ==
              snapshot.platform &&
          targetAbis is List && targetAbis.contains(snapshot.abi);
      final available = backend?.available ?? false;
      final operationRunnable = operation.isRunnable &&
          operation.backend == backendId;
      final runnable = installed && formatRegistered && compatible &&
          available && operationRunnable;
      final verified = runnable && operation.verified &&
          (backend?.verified ?? false);
      final offline = runnable && operation.offline;
      final reasons = <String>[];
      if (!installed) reasons.add('Model is not installed on this device');
      if (!formatRegistered) reasons.add('Model format is not registered for execution');
      if (!compatible) {
        reasons.add('Target does not match ${snapshot.platform}/${snapshot.abi}');
      }
      if (!available) reasons.add('Backend "$backendId" is not linked and packaged');
      if (!operationRunnable) {
        reasons.add('Operation is not runnable on backend "$backendId"');
      }
      if (request.requireVerified && !verified) {
        reasons.add('Verified execution evidence is unavailable');
      }
      if (request.requireOffline && !offline) {
        reasons.add('Offline execution is not verified for this operation');
      }
      final eligible = runnable &&
          (!request.requireVerified || verified) &&
          (!request.requireOffline || offline);
      final status = !runnable
          ? AqliEdgeCandidateStatus.blocked
          : offline
              ? AqliEdgeCandidateStatus.offlineCapable
              : verified
                  ? AqliEdgeCandidateStatus.verified
                  : AqliEdgeCandidateStatus.runnable;
      candidates.add(AqliEdgeCapabilityCandidate(
        modelId: modelId,
        backendId: backendId,
        status: status,
        declared: true,
        installed: installed,
        available: available,
        formatRegistered: formatRegistered,
        compatible: compatible,
        runnable: runnable,
        verified: verified,
        offlineCapable: offline,
        reasons: List.unmodifiable(reasons),
      ));
    }

    final eligible = candidates.where((candidate) =>
        candidate.runnable &&
        (!request.requireVerified || candidate.verified) &&
        (!request.requireOffline || candidate.offlineCapable)).toList();
    final selected = eligible.isEmpty ? null : eligible.first;
    final List<String> blockers = selected == null
        ? (candidates.isEmpty
            ? ['No registered model declares operation "${request.operationId}"']
            : candidates.expand((candidate) => candidate.reasons).toSet().toList()..sort())
        : <String>[];
    return AqliEdgeCapabilityResolution(
      snapshotId: snapshot.id,
      operationId: request.operationId,
      candidates: candidates,
      selected: selected,
      blockers: blockers,
    );
  }
}
