import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../../application/execution_worker.dart';
import '../../domain/execution.dart';
import '../../domain/identifiers.dart';

/// SQLite implementation of fenced worker ownership and recovery.
///
/// Every method is a single SQLite transaction. No inference, callbacks or
/// artifact I/O may execute while this adapter holds a transaction.
final class AqliEdgeSqliteWorkerStore implements AqliEdgeWorkerStore {
  AqliEdgeSqliteWorkerStore(this._database);

  final Database _database;

  @override
  Future<AqliEdgeWorkerLease?> claimNext({
    required String ownerId,
    required DateTime now,
    required DateTime leaseExpiresAt,
  }) async {
    _requireUtc(now, 'now');
    _requireUtc(leaseExpiresAt, 'leaseExpiresAt');
    _requireToken(ownerId, 'ownerId');
    if (!leaseExpiresAt.isAfter(now)) {
      throw ArgumentError.value(leaseExpiresAt, 'leaseExpiresAt');
    }
    return _database.transaction((txn) async {
      final nowUs = _micros(now);
      final candidates = await txn.rawQuery(
        "SELECT t.task_id, t.status, t.version, t.cancellation_requested, "
        "p.plan_json, r.reservation_id, l.fencing_token "
        "FROM tasks t "
        "JOIN execution_plans p ON p.task_id = t.task_id "
        "JOIN resource_reservations r ON r.task_id = t.task_id AND r.state = 'held' "
        "LEFT JOIN worker_leases l ON l.task_id = t.task_id "
        "WHERE (t.status = 'queued' AND l.task_id IS NULL) "
        "OR (t.status = 'running' AND l.expires_at_us <= ?) "
        "ORDER BY t.updated_at_us ASC, t.task_id ASC LIMIT 1",
        [nowUs],
      );
      if (candidates.isEmpty) return null;
      final row = candidates.single;
      final taskId = row['task_id']! as String;
      final previousFence = row['fencing_token'] as int? ?? 0;
      final fencingToken = previousFence + 1;
      final nextVersion = (row['version']! as int) + 1;
      final reservationId = row['reservation_id']! as String;
      final plan = _decodePlan(taskId, row['plan_json']! as String);
      final leaseId = sha256.convert(utf8.encode(
        '$taskId|$ownerId|$fencingToken|$nowUs',
      )).toString();
      final expiresUs = _micros(leaseExpiresAt);
      final wasQueued = row['status'] == AqliEdgeTaskStatus.queued.name;

      final updated = await txn.update(
        'tasks',
        {
          'status': AqliEdgeTaskStatus.running.name,
          'version': nextVersion,
          'updated_at_us': nowUs,
        },
        where: 'task_id = ? AND version = ? AND status = ?',
        whereArgs: [taskId, row['version'], row['status']],
      );
      if (updated != 1) {
        throw StateError('Task changed while worker claim transaction held the write lock');
      }

      if (row['fencing_token'] is int) {
        final replaced = await txn.update(
          'worker_leases',
          {
            'lease_id': leaseId,
            'owner_id': ownerId,
            'fencing_token': fencingToken,
            'expires_at_us': expiresUs,
            'acquired_at_us': nowUs,
          },
          where: 'task_id = ? AND fencing_token = ? AND expires_at_us <= ?',
          whereArgs: [taskId, previousFence, nowUs],
        );
        if (replaced != 1) {
          throw StateError('Expired worker lease changed during reclaim');
        }
      } else {
        await txn.insert('worker_leases', {
          'task_id': taskId,
          'lease_id': leaseId,
          'owner_id': ownerId,
          'fencing_token': fencingToken,
          'expires_at_us': expiresUs,
          'acquired_at_us': nowUs,
        });
      }

      final eventType = wasQueued ? 'running' : 'workerReclaimed';
      final eventId = '$taskId:$eventType:$fencingToken';
      final event = {
        'taskId': taskId,
        'type': eventType,
        'version': nextVersion,
        'ownerId': ownerId,
        'fencingToken': fencingToken,
        'occurredAt': now.toIso8601String(),
      };
      await txn.insert('task_events', {
        'event_id': eventId,
        'task_id': taskId,
        'event_type': eventType,
        'task_version': nextVersion,
        'occurred_at_us': nowUs,
        'event_json': jsonEncode(event),
      });
      await txn.insert('outbox_events', {
        'event_id': eventId,
        'task_id': taskId,
        'event_type': eventType,
        'payload_json': jsonEncode(event),
        'created_at_us': nowUs,
        'available_at_us': nowUs,
      });

      return AqliEdgeWorkerLease(
        leaseId: leaseId,
        taskId: AqliEdgeTaskId(taskId),
        ownerId: ownerId,
        fencingToken: fencingToken,
        taskVersion: nextVersion,
        expiresAt: leaseExpiresAt,
        plan: plan,
        reservationId: reservationId,
      );
    });
  }

  @override
  Future<AqliEdgeLeaseMutation> renewLease({
    required AqliEdgeWorkerLease lease,
    required DateTime now,
    required DateTime leaseExpiresAt,
  }) async {
    _requireUtc(now, 'now');
    _requireUtc(leaseExpiresAt, 'leaseExpiresAt');
    if (!leaseExpiresAt.isAfter(now)) {
      throw ArgumentError.value(leaseExpiresAt, 'leaseExpiresAt');
    }
    return _database.transaction((txn) async {
      final state = await _leaseState(txn, lease, now);
      if (state == _LeaseState.missing) return AqliEdgeLeaseMutation.leaseLost;
      if (state == _LeaseState.terminal) return AqliEdgeLeaseMutation.taskTerminal;
      if (state == _LeaseState.cancelled) return AqliEdgeLeaseMutation.taskCancelled;
      final updated = await txn.update(
        'worker_leases',
        {'expires_at_us': _micros(leaseExpiresAt)},
        where: 'task_id = ? AND lease_id = ? AND owner_id = ? AND fencing_token = ? AND expires_at_us > ?',
        whereArgs: [
          lease.taskId.value,
          lease.leaseId,
          lease.ownerId,
          lease.fencingToken,
          _micros(now),
        ],
      );
      return updated == 1
          ? AqliEdgeLeaseMutation.applied
          : AqliEdgeLeaseMutation.leaseLost;
    });
  }

  @override
  Future<bool> isCancellationRequested(
    AqliEdgeWorkerLease lease, {
    required DateTime now,
  }) async {
    _requireUtc(now, 'now');
    return _database.transaction((txn) async {
      final rows = await txn.rawQuery(
        "SELECT t.cancellation_requested, t.status, t.version, l.lease_id, "
        "l.owner_id, l.fencing_token, l.expires_at_us "
        "FROM tasks t LEFT JOIN worker_leases l ON l.task_id = t.task_id "
        "WHERE t.task_id = ?",
        [lease.taskId.value],
      );
      if (rows.isEmpty) return true;
      final row = rows.single;
      if (row['status'] != AqliEdgeTaskStatus.running.name ||
          row['version'] != lease.taskVersion ||
          row['lease_id'] != lease.leaseId ||
          row['owner_id'] != lease.ownerId ||
          row['fencing_token'] != lease.fencingToken ||
          (row['expires_at_us'] as int? ?? 0) <= _micros(now)) {
        return true;
      }
      return (row['cancellation_requested']! as int) == 1;
    });
  }

  /// Requests cancellation, terminalizing work that has not acquired a lease.
  /// Running work observes the durable flag and commits cancellation itself.
  @override
  Future<bool> requestCancellation({
    required AqliEdgeTaskId taskId,
    required DateTime requestedAt,
  }) async {
    _requireUtc(requestedAt, 'requestedAt');
    return _database.transaction((txn) async {
      final rows = await txn.query(
        'tasks',
        columns: ['status', 'cancellation_requested', 'version'],
        where: 'task_id = ?',
        whereArgs: [taskId.value],
        limit: 1,
      );
      if (rows.isEmpty) return false;
      final row = rows.single;
      final status = row['status'] as String;
      if (const {
        'completed', 'failed', 'cancelled', 'compensated', 'rejected',
      }.contains(status)) {
        return false;
      }
      if ((row['cancellation_requested']! as int) == 1) return true;

      final timestamp = _micros(requestedAt);
      final version = row['version']! as int;
      if (status == AqliEdgeTaskStatus.running.name) {
        final updated = await txn.update(
          'tasks',
          {'cancellation_requested': 1, 'updated_at_us': timestamp},
          where: 'task_id = ? AND version = ? AND status = ? AND cancellation_requested = 0',
          whereArgs: [taskId.value, version, status],
        );
        return updated == 1;
      }

      if (!const {
        'accepted', 'validated', 'planned', 'queued',
      }.contains(status)) {
        return false;
      }

      // Work that has not acquired a worker lease can be cancelled directly.
      // Queued work must release its held reservation in this same transaction.
      final updated = await txn.update(
        'tasks',
        {
          'status': AqliEdgeTaskStatus.cancelled.name,
          'version': version + 1,
          'updated_at_us': timestamp,
          'terminal_at_us': timestamp,
          'cancellation_requested': 1,
        },
        where: 'task_id = ? AND version = ? AND status = ? AND cancellation_requested = 0',
        whereArgs: [taskId.value, version, status],
      );
      if (updated != 1) return false;

      if (status == AqliEdgeTaskStatus.queued.name) {
        final released = await txn.update(
          'resource_reservations',
          {'state': 'released', 'released_at_us': timestamp},
          where: 'task_id = ? AND state = ?',
          whereArgs: [taskId.value, 'held'],
        );
        if (released != 1) {
          throw StateError('Queued cancellation has no held reservation to release');
        }
      }

      final eventId = '${taskId.value}:cancel-request:${version + 1}';
      final event = {
        'taskId': taskId.value,
        'type': AqliEdgeTaskStatus.cancelled.name,
        'version': version + 1,
        'occurredAt': requestedAt.toIso8601String(),
      };
      await txn.insert('task_events', {
        'event_id': eventId,
        'task_id': taskId.value,
        'event_type': AqliEdgeTaskStatus.cancelled.name,
        'task_version': version + 1,
        'occurred_at_us': timestamp,
        'event_json': jsonEncode(event),
      });
      await txn.insert('outbox_events', {
        'event_id': eventId,
        'task_id': taskId.value,
        'event_type': AqliEdgeTaskStatus.cancelled.name,
        'payload_json': jsonEncode(event),
        'created_at_us': timestamp,
        'available_at_us': timestamp,
      });
      return true;
    });
  }

  @override
  Future<AqliEdgeLeaseMutation> recordCheckpoint({
    required AqliEdgeWorkerLease lease,
    required AqliEdgeStageCheckpoint checkpoint,
    required DateTime now,
  }) async {
    _requireUtc(now, 'now');
    if (checkpoint.recordedAt.isAfter(now)) {
      throw ArgumentError.value(checkpoint.recordedAt, 'checkpoint.recordedAt', 'Cannot be in the future');
    }
    return _database.transaction((txn) async {
      final state = await _leaseState(txn, lease, now);
      if (state == _LeaseState.missing) return AqliEdgeLeaseMutation.leaseLost;
      if (state == _LeaseState.terminal) return AqliEdgeLeaseMutation.taskTerminal;
      if (state == _LeaseState.cancelled) return AqliEdgeLeaseMutation.taskCancelled;

      final stageExists = lease.plan.stages.any(
        (stage) => stage.stageId == checkpoint.stageId,
      );
      if (!stageExists) {
        throw ArgumentError.value(checkpoint.stageId.value, 'checkpoint.stageId');
      }
      final fingerprint = _checkpointFingerprint(checkpoint);
      final existing = await txn.query(
        'stage_checkpoints',
        where: 'task_id = ? AND stage_id = ? AND sequence = ?',
        whereArgs: [lease.taskId.value, checkpoint.stageId.value, checkpoint.sequence],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return existing.single['content_fingerprint_sha256'] == fingerprint
            ? AqliEdgeLeaseMutation.applied
            : AqliEdgeLeaseMutation.checkpointConflict;
      }

      final latest = await txn.query(
        'stage_checkpoints',
        columns: ['sequence', 'progress'],
        where: 'task_id = ? AND stage_id = ?',
        whereArgs: [lease.taskId.value, checkpoint.stageId.value],
        orderBy: 'sequence DESC',
        limit: 1,
      );
      if (latest.isNotEmpty) {
        final previousSequence = latest.single['sequence']! as int;
        final previousProgress = latest.single['progress'] as num?;
        if (checkpoint.sequence <= previousSequence ||
            (checkpoint.progress != null &&
                previousProgress != null &&
                checkpoint.progress! < previousProgress.toDouble())) {
          return AqliEdgeLeaseMutation.checkpointConflict;
        }
      }
      await txn.insert('stage_checkpoints', {
        'task_id': lease.taskId.value,
        'stage_id': checkpoint.stageId.value,
        'sequence': checkpoint.sequence,
        'progress': checkpoint.progress,
        'checkpoint_ref': checkpoint.checkpointRef,
        'recorded_at_us': _micros(checkpoint.recordedAt),
        'fencing_token': lease.fencingToken,
        'content_fingerprint_sha256': fingerprint,
      });
      return AqliEdgeLeaseMutation.applied;
    });
  }

  @override
  Future<AqliEdgeLeaseMutation> completeAtomically({
    required AqliEdgeWorkerLease lease,
    required AqliEdgeWorkerCompletion completion,
    required DateTime completedAt,
    required DateTime now,
  }) => _finish(
    lease: lease,
    at: completedAt,
    now: now,
    requestedStatus: AqliEdgeTaskStatus.completed,
    outputRef: completion.outputRef,
  );

  @override
  Future<AqliEdgeLeaseMutation> failAtomically({
    required AqliEdgeWorkerLease lease,
    required AqliEdgeWorkerFailure failure,
    required DateTime failedAt,
    required DateTime now,
  }) => _finish(
    lease: lease,
    at: failedAt,
    now: now,
    requestedStatus: AqliEdgeTaskStatus.failed,
    errorCode: failure.code.name,
    errorMessage: failure.message,
  );

  @override
  Future<AqliEdgeLeaseMutation> cancelAtomically({
    required AqliEdgeWorkerLease lease,
    required DateTime cancelledAt,
    required DateTime now,
  }) => _finish(
    lease: lease,
    at: cancelledAt,
    now: now,
    requestedStatus: AqliEdgeTaskStatus.cancelled,
  );

  Future<AqliEdgeLeaseMutation> _finish({
    required AqliEdgeWorkerLease lease,
    required DateTime at,
    required DateTime now,
    required AqliEdgeTaskStatus requestedStatus,
    String? outputRef,
    String? errorCode,
    String? errorMessage,
  }) async {
    _requireUtc(at, 'at');
    _requireUtc(now, 'now');
    if (at.isAfter(now)) {
      throw ArgumentError.value(at, 'at', 'Terminal event time cannot be in the future');
    }
    return _database.transaction((txn) async {
      final state = await _leaseState(txn, lease, now);
      if (state == _LeaseState.missing) return AqliEdgeLeaseMutation.leaseLost;
      if (state == _LeaseState.terminal) return AqliEdgeLeaseMutation.taskTerminal;
      final rows = await txn.query(
        'tasks',
        columns: ['version', 'cancellation_requested'],
        where: 'task_id = ? AND status = ?',
        whereArgs: [lease.taskId.value, AqliEdgeTaskStatus.running.name],
        limit: 1,
      );
      if (rows.isEmpty) return AqliEdgeLeaseMutation.taskTerminal;
      final version = rows.single['version']! as int;
      final cancellationWon =
          (rows.single['cancellation_requested']! as int) == 1;
      final terminalStatus = cancellationWon
          ? AqliEdgeTaskStatus.cancelled
          : requestedStatus;
      final nextVersion = version + 1;
      final timestamp = _micros(at);

      final updated = await txn.update(
        'tasks',
        {
          'status': terminalStatus.name,
          'version': nextVersion,
          'updated_at_us': timestamp,
          'terminal_at_us': timestamp,
          'output_ref': terminalStatus == AqliEdgeTaskStatus.completed ? outputRef : null,
          'error_code': terminalStatus == AqliEdgeTaskStatus.failed ? errorCode : null,
          'error_message': terminalStatus == AqliEdgeTaskStatus.failed ? errorMessage : null,
        },
        where: 'task_id = ? AND version = ? AND status = ?',
        whereArgs: [lease.taskId.value, version, AqliEdgeTaskStatus.running.name],
      );
      if (updated != 1) return AqliEdgeLeaseMutation.leaseLost;

      final released = await txn.update(
        'resource_reservations',
        {'state': 'released', 'released_at_us': timestamp},
        where: 'reservation_id = ? AND task_id = ? AND state = ?',
        whereArgs: [lease.reservationId, lease.taskId.value, 'held'],
      );
      if (released != 1) {
        throw StateError('Terminal task transition has no held reservation to release');
      }
      final deleted = await txn.delete(
        'worker_leases',
        where: 'task_id = ? AND lease_id = ? AND owner_id = ? AND fencing_token = ?',
        whereArgs: [
          lease.taskId.value,
          lease.leaseId,
          lease.ownerId,
          lease.fencingToken,
        ],
      );
      if (deleted != 1) {
        throw StateError('Fenced lease disappeared during terminal transaction');
      }

      final eventId = '${lease.taskId.value}:terminal:${lease.fencingToken}';
      final event = {
        'taskId': lease.taskId.value,
        'type': terminalStatus.name,
        'version': nextVersion,
        'occurredAt': at.toIso8601String(),
        'fencingToken': lease.fencingToken,
        if (outputRef != null && terminalStatus == AqliEdgeTaskStatus.completed)
          'outputRef': outputRef,
        if (errorCode != null && terminalStatus == AqliEdgeTaskStatus.failed)
          'errorCode': errorCode,
      };
      await txn.insert('task_events', {
        'event_id': eventId,
        'task_id': lease.taskId.value,
        'event_type': terminalStatus.name,
        'task_version': nextVersion,
        'occurred_at_us': timestamp,
        'event_json': jsonEncode(event),
      });
      await txn.insert('outbox_events', {
        'event_id': eventId,
        'task_id': lease.taskId.value,
        'event_type': terminalStatus.name,
        'payload_json': jsonEncode(event),
        'created_at_us': timestamp,
        'available_at_us': timestamp,
      });
      return cancellationWon
          ? AqliEdgeLeaseMutation.taskCancelled
          : AqliEdgeLeaseMutation.applied;
    });
  }

  Future<_LeaseState> _leaseState(
    Transaction txn,
    AqliEdgeWorkerLease lease,
    DateTime at,
  ) async {
    _requireUtc(at, 'at');
    final rows = await txn.rawQuery(
      'SELECT t.status, t.version, t.cancellation_requested, '
      'l.lease_id, l.owner_id, l.fencing_token, l.expires_at_us '
      'FROM tasks t LEFT JOIN worker_leases l ON l.task_id = t.task_id '
      'WHERE t.task_id = ?',
      [lease.taskId.value],
    );
    if (rows.isEmpty) return _LeaseState.missing;
    final row = rows.single;
    final status = row['status'] as String;
    if (const {
      'completed', 'failed', 'cancelled', 'compensated', 'rejected',
    }.contains(status)) {
      return _LeaseState.terminal;
    }
    if (status != AqliEdgeTaskStatus.running.name ||
        row['version'] != lease.taskVersion ||
        row['lease_id'] != lease.leaseId ||
        row['owner_id'] != lease.ownerId ||
        row['fencing_token'] != lease.fencingToken ||
        (row['expires_at_us'] as int? ?? 0) <= _micros(at)) {
      return _LeaseState.missing;
    }
    if ((row['cancellation_requested']! as int) == 1) {
      return _LeaseState.cancelled;
    }
    return _LeaseState.valid;
  }

  static AqliEdgeExecutionPlan _decodePlan(String taskId, String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final stages = (json['stages'] as List<dynamic>).map((item) {
      final stage = item as Map<String, dynamic>;
      return AqliEdgePlanStage(
        stageId: AqliEdgeStageId(stage['stageId'] as String),
        operationId: AqliEdgeOperationId(stage['operationId'] as String),
        backendId: stage['backendId'] as String,
        modelId: AqliEdgeModelId(stage['modelId'] as String),
        verified: stage['verified'] as bool,
        offline: stage['offline'] as bool,
      );
    }).toList(growable: false);
    final resources = json['resources'] as Map<String, dynamic>;
    return AqliEdgeExecutionPlan(
      taskId: AqliEdgeTaskId(taskId),
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      stages: stages,
      resources: AqliEdgeResourceEstimate(
        peakMemoryBytes: resources['peakMemoryBytes'] as int,
        inputBytes: resources['inputBytes'] as int,
        estimatedDuration: Duration(
          microseconds: resources['estimatedDurationMicros'] as int,
        ),
        persistentStorageBytes: resources['persistentStorageBytes'] as int? ?? 0,
        requiresAccelerator: resources['requiresAccelerator'] as bool? ?? false,
      ),
      capabilitySnapshotId: json['capabilitySnapshotId'] as String,
      explanations: (json['explanations'] as List<dynamic>? ?? const [])
          .cast<String>(),
    );
  }

  static String _checkpointFingerprint(AqliEdgeStageCheckpoint checkpoint) {
    final canonical = jsonEncode({
      'stageId': checkpoint.stageId.value,
      'sequence': checkpoint.sequence,
      'progress': checkpoint.progress,
      'checkpointRef': checkpoint.checkpointRef,
    });
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  static int _micros(DateTime value) => value.toUtc().microsecondsSinceEpoch;

  static void _requireUtc(DateTime value, String field) {
    if (!value.isUtc) throw ArgumentError.value(value, field, 'Must be UTC');
  }

  static void _requireToken(String value, String field) {
    if (value.trim().isEmpty || value.length > 200 ||
        value.contains('/') || value.contains(String.fromCharCode(92)) ||
        RegExp(r'\s').hasMatch(value)) {
      throw ArgumentError.value(value, field, 'Must be a non-empty opaque token');
    }
  }
}

enum _LeaseState { valid, missing, cancelled, terminal }
