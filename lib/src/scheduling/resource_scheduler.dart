import '../../aqli_edge_capability_resolver.dart';
import '../orchestration/domain/task.dart';

/// Device capacity snapshot. Values are observations, not reservations.
final class AqliEdgeResourceCapacity {
  AqliEdgeResourceCapacity({
    required this.snapshotId,
    required this.totalMemoryBytes,
    required this.reservedMemoryBytes,
    required this.cpuSlots,
    required this.reservedCpuSlots,
    required this.maxConcurrentTasks,
    required this.activeTasks,
    required Map<String, int> backendSessionLimits,
    required Map<String, int> activeBackendSessions,
    required Map<String, int> acceleratorSlots,
    required Map<String, int> activeAcceleratorSlots,
  })  : backendSessionLimits = Map.unmodifiable(backendSessionLimits),
        activeBackendSessions = Map.unmodifiable(activeBackendSessions),
        acceleratorSlots = Map.unmodifiable(acceleratorSlots),
        activeAcceleratorSlots = Map.unmodifiable(activeAcceleratorSlots) {
    if (snapshotId.trim().isEmpty) throw ArgumentError.value(snapshotId, 'snapshotId');
    _nonNegative(totalMemoryBytes, 'totalMemoryBytes');
    _nonNegative(reservedMemoryBytes, 'reservedMemoryBytes');
    _nonNegative(cpuSlots, 'cpuSlots');
    _nonNegative(reservedCpuSlots, 'reservedCpuSlots');
    _nonNegative(maxConcurrentTasks, 'maxConcurrentTasks');
    _nonNegative(activeTasks, 'activeTasks');
    if (reservedMemoryBytes > totalMemoryBytes ||
        reservedCpuSlots > cpuSlots ||
        activeTasks > maxConcurrentTasks) {
      throw ArgumentError('Reserved resources cannot exceed device capacity');
    }
    _validateCounters(this.backendSessionLimits, this.activeBackendSessions);
    _validateCounters(this.acceleratorSlots, this.activeAcceleratorSlots);
  }

  final String snapshotId;
  final int totalMemoryBytes;
  final int reservedMemoryBytes;
  final int cpuSlots;
  final int reservedCpuSlots;
  final int maxConcurrentTasks;
  final int activeTasks;
  final Map<String, int> backendSessionLimits;
  final Map<String, int> activeBackendSessions;
  final Map<String, int> acceleratorSlots;
  final Map<String, int> activeAcceleratorSlots;
}

/// A resource estimate is supplied by a model/runtime adapter. It must be
/// conservative (peak working set, not just model-file size).
final class AqliEdgeCandidateResourceProfile {
  AqliEdgeCandidateResourceProfile({
    required this.capability,
    required this.peakMemoryBytes,
    required this.cpuSlots,
    required this.requiresAccelerator,
    required List<String> supportedAccelerators,
    this.persistentStorageBytes = 0,
  }) : supportedAccelerators = List.unmodifiable(supportedAccelerators) {
    _nonNegative(peakMemoryBytes, 'peakMemoryBytes');
    _nonNegative(cpuSlots, 'cpuSlots');
    _nonNegative(persistentStorageBytes, 'persistentStorageBytes');
    if (cpuSlots == 0) throw ArgumentError.value(cpuSlots, 'cpuSlots');
    if (requiresAccelerator && this.supportedAccelerators.isEmpty) {
      throw ArgumentError('Accelerator-required candidates must declare supported accelerators');
    }
  }

  final AqliEdgeCapabilityCandidate capability;
  final int peakMemoryBytes;
  final int cpuSlots;
  final bool requiresAccelerator;
  final List<String> supportedAccelerators;
  final int persistentStorageBytes;
}

final class AqliEdgeSchedulingRequest {
  AqliEdgeSchedulingRequest({
    required this.taskId,
    required this.priority,
    required this.enqueueSequence,
    required List<AqliEdgeCandidateResourceProfile> candidates,
    this.deadline,
    this.maxMemoryBytes,
    this.offlineRequired = true,
    this.verifiedOnly = false,
    Set<String> allowedBackends = const {},
    List<String> preferredAccelerators = const [],
  })  : candidates = List.unmodifiable(candidates),
        allowedBackends = Set.unmodifiable(allowedBackends),
        preferredAccelerators = List.unmodifiable(preferredAccelerators) {
    if (taskId.trim().isEmpty) throw ArgumentError.value(taskId, 'taskId');
    _nonNegative(enqueueSequence, 'enqueueSequence');
    if (maxMemoryBytes != null && maxMemoryBytes! <= 0) {
      throw ArgumentError.value(maxMemoryBytes, 'maxMemoryBytes');
    }
    if (deadline != null && !deadline!.isUtc) {
      throw ArgumentError.value(deadline, 'deadline', 'Must be UTC');
    }
  }

  final String taskId;
  final AqliEdgeTaskPriority priority;
  final int enqueueSequence;
  final List<AqliEdgeCandidateResourceProfile> candidates;
  final DateTime? deadline;
  final int? maxMemoryBytes;
  final bool offlineRequired;
  final bool verifiedOnly;
  final Set<String> allowedBackends;
  final List<String> preferredAccelerators;
}

enum AqliEdgeScheduleDisposition { admitted, deferred, rejected }

enum AqliEdgeScheduleReason {
  admitted,
  noRunnableCandidate,
  offlineEvidenceRequired,
  verificationRequired,
  backendNotAllowed,
  exceedsTaskMemoryLimit,
  exceedsDeviceMemory,
  cpuCapacityUnavailable,
  backendSessionCapacityUnavailable,
  acceleratorUnavailable,
  concurrencyLimitReached,
  deadlineExpired,
}

final class AqliEdgeScheduleDecision {
  AqliEdgeScheduleDecision({
    required this.taskId,
    required this.disposition,
    required this.reason,
    this.selected,
    this.accelerator,
    List<String> explanations = const [],
  }) : explanations = List.unmodifiable(explanations);

  final String taskId;
  final AqliEdgeScheduleDisposition disposition;
  final AqliEdgeScheduleReason reason;
  final AqliEdgeCandidateResourceProfile? selected;
  final String? accelerator;
  final List<String> explanations;
}

/// A plan is advisory. It does not reserve memory, CPU, sessions or accelerators.
final class AqliEdgeSchedulePlan {
  AqliEdgeSchedulePlan({
    required this.capacitySnapshotId,
    required this.createdAt,
    required List<AqliEdgeScheduleDecision> decisions,
  }) : decisions = List.unmodifiable(decisions);

  final String capacitySnapshotId;
  final DateTime createdAt;
  final List<AqliEdgeScheduleDecision> decisions;

  List<AqliEdgeScheduleDecision> get admitted => decisions
      .where((d) => d.disposition == AqliEdgeScheduleDisposition.admitted)
      .toList(growable: false);
}

/// Deterministic greedy scheduler. It has no side effects and never reserves
/// resources. The coordinator must atomically reserve and revalidate before
/// changing a task to queued/running.
final class AqliEdgeResourceScheduler {
  const AqliEdgeResourceScheduler();

  AqliEdgeSchedulePlan plan({
    required AqliEdgeResourceCapacity capacity,
    required DateTime now,
    required List<AqliEdgeSchedulingRequest> requests,
    String? expectedCapacitySnapshotId,
  }) {
    if (!now.isUtc) throw ArgumentError.value(now, 'now', 'Must be UTC');
    if (expectedCapacitySnapshotId != null &&
        expectedCapacitySnapshotId != capacity.snapshotId) {
      throw StateError('Resource capacity snapshot is stale');
    }

    final ordered = List<AqliEdgeSchedulingRequest>.of(requests)
      ..sort((a, b) {
        final priority = b.priority.index.compareTo(a.priority.index);
        if (priority != 0) return priority;
        final sequence = a.enqueueSequence.compareTo(b.enqueueSequence);
        if (sequence != 0) return sequence;
        return a.taskId.compareTo(b.taskId);
      });

    var memory = capacity.reservedMemoryBytes;
    var cpu = capacity.reservedCpuSlots;
    var active = capacity.activeTasks;
    final backendUse = Map<String, int>.of(capacity.activeBackendSessions);
    final acceleratorUse = Map<String, int>.of(capacity.activeAcceleratorSlots);
    final seen = <String>{};
    final decisions = <AqliEdgeScheduleDecision>[];

    for (final request in ordered) {
      if (!seen.add(request.taskId)) {
        decisions.add(AqliEdgeScheduleDecision(
          taskId: request.taskId,
          disposition: AqliEdgeScheduleDisposition.rejected,
          reason: AqliEdgeScheduleReason.noRunnableCandidate,
          explanations: const ['Duplicate task identifier in scheduling batch'],
        ));
        continue;
      }
      if (request.deadline != null && !request.deadline!.isAfter(now)) {
        decisions.add(_decision(request, AqliEdgeScheduleDisposition.rejected,
            AqliEdgeScheduleReason.deadlineExpired, 'Task deadline has expired'));
        continue;
      }
      if (active >= capacity.maxConcurrentTasks) {
        decisions.add(_decision(request, AqliEdgeScheduleDisposition.deferred,
            AqliEdgeScheduleReason.concurrencyLimitReached, 'Device concurrency limit is reached'));
        continue;
      }

      final eligible = <AqliEdgeCandidateResourceProfile>[];
      final reasons = <String>[];
      for (final candidate in request.candidates) {
        final capability = candidate.capability;
        if (!capability.runnable) {
          reasons.add('${capability.modelId}: candidate is not runnable');
          continue;
        }
        if (request.offlineRequired && !capability.offlineCapable) {
          reasons.add('${capability.modelId}: offline evidence is required');
          continue;
        }
        if (request.verifiedOnly && !capability.verified) {
          reasons.add('${capability.modelId}: verified evidence is required');
          continue;
        }
        if (request.allowedBackends.isNotEmpty &&
            !request.allowedBackends.contains(capability.backendId)) {
          reasons.add('${capability.modelId}: backend is not allowed');
          continue;
        }
        if (request.maxMemoryBytes != null &&
            candidate.peakMemoryBytes > request.maxMemoryBytes!) {
          reasons.add('${capability.modelId}: exceeds task memory limit');
          continue;
        }
        eligible.add(candidate);
      }
      if (eligible.isEmpty) {
        final disposition = request.candidates.isEmpty
            ? AqliEdgeScheduleDisposition.rejected
            : AqliEdgeScheduleDisposition.rejected;
        decisions.add(AqliEdgeScheduleDecision(
          taskId: request.taskId,
          disposition: disposition,
          reason: _reasonForNoCandidate(request, reasons),
          explanations: reasons.isEmpty ? const ['No candidate supplied'] : reasons,
        ));
        continue;
      }

      eligible.sort((a, b) {
        final aAccel = _chooseAccelerator(a, request, capacity, acceleratorUse);
        final bAccel = _chooseAccelerator(b, request, capacity, acceleratorUse);
        final aCanAccel = !a.requiresAccelerator || aAccel != null;
        final bCanAccel = !b.requiresAccelerator || bAccel != null;
        if (aCanAccel != bCanAccel) return aCanAccel ? -1 : 1;
        final aPreference = aAccel == null ? 1 << 20 : _preference(request, aAccel);
        final bPreference = bAccel == null ? 1 << 20 : _preference(request, bAccel);
        final preference = aPreference.compareTo(bPreference);
        if (preference != 0) return preference;
        final memoryOrder = a.peakMemoryBytes.compareTo(b.peakMemoryBytes);
        if (memoryOrder != 0) return memoryOrder;
        return a.capability.modelId.compareTo(b.capability.modelId);
      });

      AqliEdgeScheduleDecision? accepted;
      AqliEdgeScheduleReason? pressureReason;
      for (final candidate in eligible) {
        final backend = candidate.capability.backendId;
        if (memory + candidate.peakMemoryBytes > capacity.totalMemoryBytes) {
          pressureReason ??= AqliEdgeScheduleReason.exceedsDeviceMemory;
          continue;
        }
        if (cpu + candidate.cpuSlots > capacity.cpuSlots) {
          pressureReason ??= AqliEdgeScheduleReason.cpuCapacityUnavailable;
          continue;
        }
        if (backendUse[backend] != null &&
            backendUse[backend]! >= (capacity.backendSessionLimits[backend] ?? 0)) {
          pressureReason ??= AqliEdgeScheduleReason.backendSessionCapacityUnavailable;
          continue;
        }
        final accelerator = _chooseAccelerator(candidate, request, capacity, acceleratorUse);
        if (candidate.requiresAccelerator && accelerator == null) {
          pressureReason ??= AqliEdgeScheduleReason.acceleratorUnavailable;
          continue;
        }

        memory += candidate.peakMemoryBytes;
        cpu += candidate.cpuSlots;
        active++;
        backendUse[backend] = (backendUse[backend] ?? 0) + 1;
        if (accelerator != null) {
          acceleratorUse[accelerator] = (acceleratorUse[accelerator] ?? 0) + 1;
        }
        accepted = AqliEdgeScheduleDecision(
          taskId: request.taskId,
          disposition: AqliEdgeScheduleDisposition.admitted,
          reason: AqliEdgeScheduleReason.admitted,
          selected: candidate,
          accelerator: accelerator,
          explanations: [
            'Selected ${candidate.capability.modelId} on $backend',
            'Estimated peak memory: ${candidate.peakMemoryBytes} bytes',
            if (accelerator != null) 'Selected accelerator: $accelerator',
            'Admission is provisional; coordinator reservation is still required',
          ],
        );
        break;
      }
      decisions.add(accepted ?? _decision(
        request,
        AqliEdgeScheduleDisposition.deferred,
        pressureReason ?? AqliEdgeScheduleReason.cpuCapacityUnavailable,
        'Eligible candidates exist but current resource capacity is insufficient',
      ));
    }

    return AqliEdgeSchedulePlan(
      capacitySnapshotId: capacity.snapshotId,
      createdAt: now,
      decisions: decisions,
    );
  }
}

AqliEdgeScheduleReason _reasonForNoCandidate(
  AqliEdgeSchedulingRequest request,
  List<String> reasons,
) {
  if (request.offlineRequired && reasons.any((r) => r.contains('offline'))) {
    return AqliEdgeScheduleReason.offlineEvidenceRequired;
  }
  if (request.verifiedOnly && reasons.any((r) => r.contains('verified'))) {
    return AqliEdgeScheduleReason.verificationRequired;
  }
  if (request.allowedBackends.isNotEmpty && reasons.any((r) => r.contains('backend'))) {
    return AqliEdgeScheduleReason.backendNotAllowed;
  }
  if (request.maxMemoryBytes != null && reasons.any((r) => r.contains('memory limit'))) {
    return AqliEdgeScheduleReason.exceedsTaskMemoryLimit;
  }
  return AqliEdgeScheduleReason.noRunnableCandidate;
}

String? _chooseAccelerator(
  AqliEdgeCandidateResourceProfile candidate,
  AqliEdgeSchedulingRequest request,
  AqliEdgeResourceCapacity capacity,
  Map<String, int> currentUse,
) {
  if (!candidate.requiresAccelerator) return null;
  final options = candidate.supportedAccelerators.toList()
    ..sort((a, b) {
      final preference = _preference(request, a).compareTo(_preference(request, b));
      return preference != 0 ? preference : a.compareTo(b);
    });
  for (final accelerator in options) {
    final limit = capacity.acceleratorSlots[accelerator] ?? 0;
    if ((currentUse[accelerator] ?? 0) < limit) return accelerator;
  }
  return null;
}

int _preference(AqliEdgeSchedulingRequest request, String accelerator) {
  final index = request.preferredAccelerators.indexOf(accelerator);
  return index < 0 ? 1 << 20 : index;
}

AqliEdgeScheduleDecision _decision(
  AqliEdgeSchedulingRequest request,
  AqliEdgeScheduleDisposition disposition,
  AqliEdgeScheduleReason reason,
  String explanation,
) => AqliEdgeScheduleDecision(
  taskId: request.taskId,
  disposition: disposition,
  reason: reason,
  explanations: [explanation],
);

void _nonNegative(int value, String field) {
  if (value < 0) throw ArgumentError.value(value, field);
}

void _validateCounters(Map<String, int> limits, Map<String, int> active) {
  for (final entry in limits.entries) {
    _nonNegative(entry.value, 'limit.${entry.key}');
  }
  for (final entry in active.entries) {
    _nonNegative(entry.value, 'active.${entry.key}');
    if (entry.value > (limits[entry.key] ?? 0)) {
      throw ArgumentError('Active usage exceeds limit for ${entry.key}');
    }
  }
}
