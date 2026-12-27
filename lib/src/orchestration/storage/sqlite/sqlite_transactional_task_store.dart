import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import '../../application/transactional_execution_coordinator.dart';
import '../../domain/execution.dart';
import '../../domain/identifiers.dart';

/// SQLite implementation of durable acceptance and queue admission.
///
/// The caller supplies one long-lived database connection. Every public store
/// operation uses exactly one SQLite transaction; do not wrap this adapter in
/// another transaction manager or split its writes across databases.
final class AqliEdgeSqliteTransactionalTaskStore
    implements AqliEdgeTransactionalTaskStore {
  AqliEdgeSqliteTransactionalTaskStore(this._database);

  final Database _database;

  @override
  Future<AqliEdgeAcceptanceResult> acceptAtomically(
    AqliEdgeAcceptCommand command,
  ) {
    return _database.transaction((txn) async {
      final policy = command.request.transaction;
      final existing = await txn.query(
        'idempotency_records',
        where: 'scope = ? AND idempotency_key = ?',
        whereArgs: [policy.idempotencyScope, policy.idempotencyKey],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        final record = existing.single;
        final existingTaskId = record['task_id']! as String;
        final fingerprint = record['request_fingerprint_sha256']! as String;
        if (fingerprint != command.requestFingerprint.toLowerCase() ||
            existingTaskId != command.request.taskId.value) {
          return AqliEdgeAcceptanceResult(
            disposition: AqliEdgeAcceptanceDisposition.conflict,
            handle: _acceptedHandle(command),
            version: 0,
          );
        }
        final task = await txn.query(
          'tasks',
          columns: ['accepted_at_us', 'version'],
          where: 'task_id = ?',
          whereArgs: [existingTaskId],
          limit: 1,
        );
        if (task.isEmpty) {
          throw StateError('Idempotency record references a missing task');
        }
        return AqliEdgeAcceptanceResult(
          disposition: AqliEdgeAcceptanceDisposition.replayed,
          handle: AqliEdgeTaskHandle(
            taskId: command.request.taskId,
            acceptedAt: _fromMicros(task.single['accepted_at_us']! as int),
            status: AqliEdgeTaskStatus.accepted,
          ),
          version: task.single['version']! as int,
        );
      }

      final timestamp = _micros(command.acceptedAt);
      await txn.insert('tasks', {
        'task_id': command.request.taskId.value,
        'status': AqliEdgeTaskStatus.accepted.name,
        'version': 0,
        'request_schema_version': 1,
        'request_json': jsonEncode(command.request.toMap()),
        'accepted_at_us': timestamp,
        'updated_at_us': timestamp,
        'cancellation_requested': 0,
      });
      await txn.insert('idempotency_records', {
        'scope': policy.idempotencyScope,
        'idempotency_key': policy.idempotencyKey,
        'request_fingerprint_sha256': command.requestFingerprint.toLowerCase(),
        'task_id': command.request.taskId.value,
        'created_at_us': timestamp,
      });
      final event = {
        'taskId': command.request.taskId.value,
        'type': AqliEdgeTaskEventType.accepted.name,
        'version': 0,
        'occurredAt': command.acceptedAt.toIso8601String(),
      };
      await txn.insert('task_events', {
        'event_id': command.acceptedEventId,
        'task_id': command.request.taskId.value,
        'event_type': AqliEdgeTaskEventType.accepted.name,
        'task_version': 0,
        'occurred_at_us': timestamp,
        'event_json': jsonEncode(event),
      });
      await txn.insert('outbox_events', {
        'event_id': command.acceptedEventId,
        'task_id': command.request.taskId.value,
        'event_type': AqliEdgeTaskEventType.accepted.name,
        'payload_json': jsonEncode(event),
        'created_at_us': timestamp,
        'available_at_us': timestamp,
      });
      return AqliEdgeAcceptanceResult(
        disposition: AqliEdgeAcceptanceDisposition.created,
        handle: _acceptedHandle(command),
        version: 0,
      );
    });
  }

  @override
  Future<AqliEdgeQueueResult> queueAtomically(AqliEdgeQueueCommand command) {
    return _database.transaction((txn) async {
      final taskRows = await txn.query(
        'tasks',
        columns: ['status', 'version'],
        where: 'task_id = ?',
        whereArgs: [command.taskId.value],
        limit: 1,
      );
      if (taskRows.isEmpty) {
        return const AqliEdgeQueueResult(
          disposition: AqliEdgeQueueDisposition.taskNotFound,
          version: 0,
        );
      }
      final task = taskRows.single;
      final version = task['version']! as int;
      if (version != command.expectedTaskVersion ||
          task['status'] != AqliEdgeTaskStatus.accepted.name) {
        if (task['status'] == AqliEdgeTaskStatus.queued.name) {
          final reservations = await txn.query(
            'resource_reservations',
            columns: ['reservation_id'],
            where: 'task_id = ? AND state = \'held\'',
            whereArgs: [command.taskId.value],
            limit: 1,
          );
          return AqliEdgeQueueResult(
            disposition: AqliEdgeQueueDisposition.alreadyQueued,
            version: version,
            reservationId: reservations.isEmpty
                ? null
                : reservations.single['reservation_id'] as String,
          );
        }
        return AqliEdgeQueueResult(
          disposition: AqliEdgeQueueDisposition.taskStateConflict,
          version: version,
        );
      }

      final snapshotRows = await txn.query(
        'capacity_snapshots',
        where: 'snapshot_id = ?',
        whereArgs: [command.reservation.capacitySnapshotId],
        limit: 1,
      );
      if (snapshotRows.isEmpty ||
          (snapshotRows.single['captured_at_us']! as int) > _micros(command.queuedAt) ||
          (snapshotRows.single['expires_at_us']! as int) <= _micros(command.queuedAt)) {
        return AqliEdgeQueueResult(
          disposition: AqliEdgeQueueDisposition.capacitySnapshotStale,
          version: version,
        );
      }
      final snapshot = snapshotRows.single;
      final snapshotId = command.reservation.capacitySnapshotId;
      final active = await txn.rawQuery(
        "SELECT COALESCE(SUM(memory_bytes), 0) AS memory, "
        "COALESCE(SUM(cpu_slots), 0) AS cpu, "
        "COALESCE(SUM(CASE WHEN accelerator_id IS NOT NULL THEN 1 ELSE 0 END), 0) AS accelerators "
        "FROM resource_reservations WHERE capacity_snapshot_id = ? AND state = 'held'",
        [snapshotId],
      );
      final usage = active.single;
      if ((usage['memory']! as int) + command.reservation.memoryBytes >
              (snapshot['memory_capacity_bytes']! as int) ||
          (usage['cpu']! as int) + command.reservation.cpuSlots >
              (snapshot['cpu_capacity_slots']! as int) ||
          (command.reservation.accelerator != null &&
              (usage['accelerators']! as int) + 1 >
                  (snapshot['accelerator_capacity']! as int))) {
        return AqliEdgeQueueResult(
          disposition: AqliEdgeQueueDisposition.resourcesUnavailable,
          version: version,
        );
      }

      for (final claim in command.reservation.backendSessions.entries) {
        final limits = await txn.query(
          'capacity_backend_limits',
          columns: ['session_capacity'],
          where: 'snapshot_id = ? AND backend_id = ?',
          whereArgs: [snapshotId, claim.key],
          limit: 1,
        );
        if (limits.isEmpty) {
          return AqliEdgeQueueResult(
            disposition: AqliEdgeQueueDisposition.resourcesUnavailable,
            version: version,
          );
        }
        final used = await txn.rawQuery(
          "SELECT COALESCE(SUM(c.session_count), 0) AS used "
          "FROM reservation_backend_claims c "
          "JOIN resource_reservations r ON r.reservation_id = c.reservation_id "
          "WHERE r.capacity_snapshot_id = ? AND r.state = 'held' AND c.backend_id = ?",
          [snapshotId, claim.key],
        );
        if ((used.single['used']! as int) + claim.value >
            (limits.single['session_capacity']! as int)) {
          return AqliEdgeQueueResult(
            disposition: AqliEdgeQueueDisposition.resourcesUnavailable,
            version: version,
          );
        }
      }

      if (command.reservation.accelerator case final accelerator?) {
        final limits = await txn.query(
          'capacity_accelerator_limits',
          columns: ['slot_capacity'],
          where: 'snapshot_id = ? AND accelerator_id = ?',
          whereArgs: [snapshotId, accelerator],
          limit: 1,
        );
        if (limits.isEmpty) {
          return AqliEdgeQueueResult(
            disposition: AqliEdgeQueueDisposition.resourcesUnavailable,
            version: version,
          );
        }
        final used = await txn.rawQuery(
          "SELECT COUNT(*) AS used FROM resource_reservations "
          "WHERE capacity_snapshot_id = ? AND state = 'held' AND accelerator_id = ?",
          [snapshotId, accelerator],
        );
        if ((used.single['used']! as int) + 1 >
            (limits.single['slot_capacity']! as int)) {
          return AqliEdgeQueueResult(
            disposition: AqliEdgeQueueDisposition.resourcesUnavailable,
            version: version,
          );
        }
      }

      final timestamp = _micros(command.queuedAt);
      final reservationId = 'reservation_${command.taskId.value}_${version + 3}';
      final plan = command.plan;
      final planJson = {
        'taskId': plan.taskId.value,
        'createdAt': plan.createdAt.toIso8601String(),
        'capabilitySnapshotId': plan.capabilitySnapshotId,
        'stages': plan.stages.map((stage) => {
          'stageId': stage.stageId.value,
          'operationId': stage.operationId.value,
          'backendId': stage.backendId,
          'modelId': stage.modelId.value,
          'verified': stage.verified,
          'offline': stage.offline,
        }).toList(),
        'resources': {
          'peakMemoryBytes': plan.resources.peakMemoryBytes,
          'inputBytes': plan.resources.inputBytes,
          'estimatedDurationMicros': plan.resources.estimatedDuration.inMicroseconds,
          'persistentStorageBytes': plan.resources.persistentStorageBytes,
          'requiresAccelerator': plan.resources.requiresAccelerator,
        },
        'explanations': plan.explanations,
      };
      await txn.insert('execution_plans', {
        'task_id': command.taskId.value,
        'plan_schema_version': 1,
        'plan_json': jsonEncode(planJson),
        'capability_snapshot_id': plan.capabilitySnapshotId,
        'created_at_us': timestamp,
      });
      await txn.insert('resource_reservations', {
        'reservation_id': reservationId,
        'task_id': command.taskId.value,
        'capacity_snapshot_id': snapshotId,
        'memory_bytes': command.reservation.memoryBytes,
        'cpu_slots': command.reservation.cpuSlots,
        'accelerator_id': command.reservation.accelerator,
        'state': 'held',
        'created_at_us': timestamp,
      });
      for (final claim in command.reservation.backendSessions.entries) {
        await txn.insert('reservation_backend_claims', {
          'reservation_id': reservationId,
          'backend_id': claim.key,
          'session_count': claim.value,
        });
      }

      const transitions = [
        AqliEdgeTaskStatus.validated,
        AqliEdgeTaskStatus.planned,
        AqliEdgeTaskStatus.queued,
      ];
      const previousStatuses = [
        AqliEdgeTaskStatus.accepted,
        AqliEdgeTaskStatus.validated,
        AqliEdgeTaskStatus.planned,
      ];
      for (var index = 0; index < transitions.length; index++) {
        final nextVersion = version + index + 1;
        final status = transitions[index];
        final updated = await txn.update(
          'tasks',
          {'status': status.name, 'version': nextVersion, 'updated_at_us': timestamp},
          where: 'task_id = ? AND version = ? AND status = ?',
          whereArgs: [command.taskId.value, version + index, previousStatuses[index].name],
        );
        if (updated != 1) {
          throw StateError('Task changed while its queue transaction held the write lock');
        }
        final eventId = index == transitions.length - 1
            ? command.queuedEventId
            : '${command.queuedEventId}_${status.name}';
        final event = {
          'taskId': command.taskId.value,
          'type': status.name,
          'version': nextVersion,
          'occurredAt': command.queuedAt.toIso8601String(),
        };
        await txn.insert('task_events', {
          'event_id': eventId,
          'task_id': command.taskId.value,
          'event_type': status.name,
          'task_version': nextVersion,
          'occurred_at_us': timestamp,
          'event_json': jsonEncode(event),
        });
        if (index == transitions.length - 1) {
          await txn.insert('outbox_events', {
            'event_id': command.queuedEventId,
            'task_id': command.taskId.value,
            'event_type': status.name,
            'payload_json': jsonEncode({...event, 'reservationId': reservationId}),
            'created_at_us': timestamp,
            'available_at_us': timestamp,
          });
        }
      }
      return AqliEdgeQueueResult(
        disposition: AqliEdgeQueueDisposition.queued,
        version: version + transitions.length,
        reservationId: reservationId,
      );
    });
  }

  AqliEdgeTaskHandle _acceptedHandle(AqliEdgeAcceptCommand command) =>
      AqliEdgeTaskHandle(
        taskId: command.request.taskId,
        acceptedAt: command.acceptedAt,
        status: AqliEdgeTaskStatus.accepted,
      );

  static int _micros(DateTime value) => value.toUtc().microsecondsSinceEpoch;

  static DateTime _fromMicros(int value) =>
      DateTime.fromMicrosecondsSinceEpoch(value, isUtc: true);
}
