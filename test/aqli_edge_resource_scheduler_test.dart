import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_capability_resolver.dart';
import 'package:aqli_edge/aqli_edge_scheduling.dart';
import 'package:aqli_edge/aqli_edge_orchestration.dart';

AqliEdgeCapabilityCandidate candidate({
  String model = 'model-a',
  String backend = 'litert',
  bool runnable = true,
  bool verified = true,
  bool offline = true,
}) => AqliEdgeCapabilityCandidate(
  modelId: model,
  backendId: backend,
  status: runnable ? AqliEdgeCandidateStatus.runnable : AqliEdgeCandidateStatus.blocked,
  declared: true,
  installed: true,
  available: true,
  formatRegistered: true,
  compatible: true,
  runnable: runnable,
  verified: verified,
  offlineCapable: offline,
  reasons: const [],
);

AqliEdgeCandidateResourceProfile profile({
  String model = 'model-a',
  String backend = 'litert',
  int memory = 100,
  int cpu = 1,
  bool accelerator = false,
  List<String> accelerators = const [],
  bool verified = true,
  bool offline = true,
}) => AqliEdgeCandidateResourceProfile(
  capability: candidate(
    model: model,
    backend: backend,
    verified: verified,
    offline: offline,
  ),
  peakMemoryBytes: memory,
  cpuSlots: cpu,
  requiresAccelerator: accelerator,
  supportedAccelerators: accelerators,
);

AqliEdgeResourceCapacity capacity({
  int memory = 1000,
  int reservedMemory = 0,
  int cpu = 8,
  int reservedCpu = 0,
  int concurrency = 8,
  int active = 0,
  Map<String, int> backendLimits = const {'litert': 8, 'onnx-runtime': 8},
  Map<String, int> activeBackends = const {},
  Map<String, int> accelerators = const {},
  Map<String, int> activeAccelerators = const {},
}) => AqliEdgeResourceCapacity(
  snapshotId: 'capacity-v1',
  totalMemoryBytes: memory,
  reservedMemoryBytes: reservedMemory,
  cpuSlots: cpu,
  reservedCpuSlots: reservedCpu,
  maxConcurrentTasks: concurrency,
  activeTasks: active,
  backendSessionLimits: backendLimits,
  activeBackendSessions: activeBackends,
  acceleratorSlots: accelerators,
  activeAcceleratorSlots: activeAccelerators,
);

AqliEdgeSchedulingRequest request(
  String id, {
  AqliEdgeTaskPriority priority = AqliEdgeTaskPriority.normal,
  int sequence = 0,
  List<AqliEdgeCandidateResourceProfile>? candidates,
  bool offline = true,
  bool verifiedOnly = false,
  int? maxMemory,
  List<String> preferredAccelerators = const [],
}) => AqliEdgeSchedulingRequest(
  taskId: id,
  priority: priority,
  enqueueSequence: sequence,
  candidates: candidates ?? [profile()],
  offlineRequired: offline,
  verifiedOnly: verifiedOnly,
  maxMemoryBytes: maxMemory,
  preferredAccelerators: preferredAccelerators,
);

void main() {
  const scheduler = AqliEdgeResourceScheduler();
  final now = DateTime.utc(2026, 12, 26);

  test('schedules deterministically by priority then FIFO sequence', () {
    final result = scheduler.plan(
      capacity: capacity(concurrency: 2),
      now: now,
      requests: [
        request('low', priority: AqliEdgeTaskPriority.low),
        request('high-later', priority: AqliEdgeTaskPriority.high, sequence: 2),
        request('high-first', priority: AqliEdgeTaskPriority.high, sequence: 1),
      ],
    );
    expect(result.admitted.map((e) => e.taskId), ['high-first', 'high-later']);
    expect(result.decisions.last.taskId, 'low');
    expect(result.decisions.last.disposition, AqliEdgeScheduleDisposition.deferred);
  });

  test('accounts for memory and CPU across provisional admissions', () {
    final result = scheduler.plan(
      capacity: capacity(memory: 250, cpu: 2),
      now: now,
      requests: [
        request('one', candidates: [profile(memory: 150, cpu: 1)]),
        request('two', candidates: [profile(model: 'model-b', memory: 150, cpu: 1)]),
      ],
    );
    expect(result.decisions.first.disposition, AqliEdgeScheduleDisposition.admitted);
    expect(result.decisions.last.disposition, AqliEdgeScheduleDisposition.deferred);
    expect(result.decisions.last.reason, AqliEdgeScheduleReason.exceedsDeviceMemory);
  });

  test('defers when backend session capacity is exhausted', () {
    final result = scheduler.plan(
      capacity: capacity(backendLimits: const {'litert': 1}, activeBackends: const {'litert': 1}),
      now: now,
      requests: [request('task')],
    );
    expect(result.decisions.single.disposition, AqliEdgeScheduleDisposition.deferred);
    expect(result.decisions.single.reason, AqliEdgeScheduleReason.backendSessionCapacityUnavailable);
  });

  test('chooses accelerator by caller preference deterministically', () {
    final result = scheduler.plan(
      capacity: capacity(accelerators: const {'gpu': 1, 'npu': 1}),
      now: now,
      requests: [
        request('task',
          candidates: [profile(accelerator: true, accelerators: const ['gpu', 'npu'])],
          preferredAccelerators: const ['npu', 'gpu']),
      ],
    );
    expect(result.decisions.single.accelerator, 'npu');
  });

  test('rejects candidates without required offline or verification evidence', () {
    final offline = scheduler.plan(
      capacity: capacity(),
      now: now,
      requests: [request('offline', candidates: [profile(offline: false)])],
    );
    final verified = scheduler.plan(
      capacity: capacity(),
      now: now,
      requests: [request('verified', candidates: [profile(verified: false)], verifiedOnly: true)],
    );
    expect(offline.decisions.single.disposition, AqliEdgeScheduleDisposition.rejected);
    expect(offline.decisions.single.reason, AqliEdgeScheduleReason.offlineEvidenceRequired);
    expect(verified.decisions.single.reason, AqliEdgeScheduleReason.verificationRequired);
  });

  test('defers accelerator-required task if no compatible accelerator slot exists', () {
    final result = scheduler.plan(
      capacity: capacity(accelerators: const {'gpu': 1}, activeAccelerators: const {'gpu': 1}),
      now: now,
      requests: [request('task', candidates: [
        profile(accelerator: true, accelerators: const ['gpu']),
      ])],
    );
    expect(result.decisions.single.disposition, AqliEdgeScheduleDisposition.deferred);
    expect(result.decisions.single.reason, AqliEdgeScheduleReason.acceleratorUnavailable);
  });

  test('rejects expired deadlines and duplicate task ids', () {
    final result = scheduler.plan(
      capacity: capacity(),
      now: now,
      requests: [
        AqliEdgeSchedulingRequest(
          taskId: 'expired',
          priority: AqliEdgeTaskPriority.normal,
          enqueueSequence: 1,
          candidates: [profile()],
          deadline: now,
        ),
        request('duplicate'),
        request('duplicate', sequence: 2),
      ],
    );
    expect(result.decisions.first.reason, AqliEdgeScheduleReason.deadlineExpired);
    expect(result.decisions.last.disposition, AqliEdgeScheduleDisposition.rejected);
  });

  test('rejects stale capacity snapshots', () {
    expect(
      () => scheduler.plan(
        capacity: capacity(),
        now: now,
        requests: const [],
        expectedCapacitySnapshotId: 'old-snapshot',
      ),
      throwsStateError,
    );
  });

  test('does not mutate caller capacity or reserve resources', () {
    final snapshot = capacity(memory: 100);
    final result = scheduler.plan(
      capacity: snapshot,
      now: now,
      requests: [request('too-large', candidates: [profile(memory: 101)])],
    );
    expect(result.decisions.single.disposition, AqliEdgeScheduleDisposition.deferred);
    expect(snapshot.reservedMemoryBytes, 0);
    expect(snapshot.activeTasks, 0);
  });
}
