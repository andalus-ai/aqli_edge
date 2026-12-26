import 'dart:async';

import '../domain/cancellation_token.dart';
import '../domain/errors.dart';
import '../domain/execution.dart';
import '../domain/identifiers.dart';

/// A monotonically increasing fencing token is scoped to a task's lease
/// generation. A worker must never treat ownerId alone as authority.
final class AqliEdgeWorkerLease {
  AqliEdgeWorkerLease({
    required this.leaseId,
    required this.taskId,
    required this.ownerId,
    required this.fencingToken,
    required this.taskVersion,
    required this.expiresAt,
    required this.plan,
    required this.reservationId,
  }) {
    _token(leaseId, 'leaseId');
    _token(ownerId, 'ownerId');
    _token(reservationId, 'reservationId');
    if (fencingToken <= 0) throw ArgumentError.value(fencingToken, 'fencingToken');
    if (taskVersion < 0) throw ArgumentError.value(taskVersion, 'taskVersion');
    if (!expiresAt.isUtc) throw ArgumentError.value(expiresAt, 'expiresAt', 'Must be UTC');
    if (plan.taskId != taskId) throw ArgumentError('Lease plan taskId mismatch');
  }

  final String leaseId;
  final AqliEdgeTaskId taskId;
  final String ownerId;
  final int fencingToken;
  final int taskVersion;
  final DateTime expiresAt;
  final AqliEdgeExecutionPlan plan;
  final String reservationId;
}

enum AqliEdgeLeaseMutation { applied, leaseLost, taskCancelled, taskTerminal, checkpointConflict }

enum AqliEdgeWorkerDisposition {
  idle,
  completed,
  failed,
  cancelled,
  leaseLost,
}

/// Persisted progress is a restart checkpoint, not an in-memory callback.
final class AqliEdgeStageCheckpoint {
  AqliEdgeStageCheckpoint({
    required this.stageId,
    required this.sequence,
    required this.recordedAt,
    required this.progress,
    this.checkpointRef,
  }) {
    if (sequence < 0) throw ArgumentError.value(sequence, 'sequence');
    if (!recordedAt.isUtc) throw ArgumentError.value(recordedAt, 'recordedAt');
    if (progress != null && (progress!.isNaN || progress! < 0 || progress! > 1)) {
      throw ArgumentError.value(progress, 'progress');
    }
    if (checkpointRef != null) _token(checkpointRef!, 'checkpointRef');
  }

  final AqliEdgeStageId stageId;
  final int sequence;
  final DateTime recordedAt;
  final double? progress;
  final String? checkpointRef;
}

final class AqliEdgeWorkerCompletion {
  const AqliEdgeWorkerCompletion({required this.outputRef});
  final String outputRef;
}

final class AqliEdgeWorkerFailure {
  const AqliEdgeWorkerFailure({
    required this.code,
    required this.message,
    required this.retryable,
  });
  final AqliEdgeOrchestrationErrorCode code;
  final String message;
  final bool retryable;
}

/// Runtime adapters implement LiteRT and ONNX behind this neutral contract.
/// They own interpreter/session disposal and must check cancellation between
/// native calls when the underlying API cannot interrupt an in-flight call.
abstract interface class AqliEdgeExecutionRuntime {
  Future<AqliEdgeWorkerCompletion> execute(
    AqliEdgeExecutionPlan plan,
    AqliEdgeWorkerContext context,
  );
}

/// The storage implementation owns all lease and reservation consistency.
/// Each mutation must compare taskId + leaseId + fencingToken + ownerId and
/// reject expired/stale generations. Terminal mutations atomically transition
/// the task, release the reservation exactly once, and append an outbox event.
abstract interface class AqliEdgeWorkerStore {
  Future<AqliEdgeWorkerLease?> claimNext({
    required String ownerId,
    required DateTime now,
    required DateTime leaseExpiresAt,
  });

  Future<AqliEdgeLeaseMutation> renewLease({
    required AqliEdgeWorkerLease lease,
    required DateTime now,
    required DateTime leaseExpiresAt,
  });

  Future<bool> isCancellationRequested(
    AqliEdgeWorkerLease lease, {
    required DateTime now,
  });

  Future<bool> requestCancellation({
    required AqliEdgeTaskId taskId,
    required DateTime requestedAt,
  });

  Future<AqliEdgeLeaseMutation> recordCheckpoint({
    required AqliEdgeWorkerLease lease,
    required AqliEdgeStageCheckpoint checkpoint,
    required DateTime now,
  });

  Future<AqliEdgeLeaseMutation> completeAtomically({
    required AqliEdgeWorkerLease lease,
    required AqliEdgeWorkerCompletion completion,
    required DateTime completedAt,
    required DateTime now,
  });

  Future<AqliEdgeLeaseMutation> failAtomically({
    required AqliEdgeWorkerLease lease,
    required AqliEdgeWorkerFailure failure,
    required DateTime failedAt,
    required DateTime now,
  });

  Future<AqliEdgeLeaseMutation> cancelAtomically({
    required AqliEdgeWorkerLease lease,
    required DateTime cancelledAt,
    required DateTime now,
  });
}

/// Runtime-facing capability to checkpoint, renew and observe durable
/// cancellation. Every operation is fenced by the lease generation.
final class AqliEdgeWorkerContext {
  AqliEdgeWorkerContext._({
    required this.lease,
    required AqliEdgeWorkerStore store,
    required AqliEdgeCancellationToken cancellationToken,
    required DateTime Function() clock,
    required Duration leaseDuration,
  }) : _store = store,
       cancellationToken = cancellationToken,
       _clock = clock,
       _leaseDuration = leaseDuration;

  final AqliEdgeWorkerLease lease;
  final AqliEdgeCancellationToken cancellationToken;
  final AqliEdgeWorkerStore _store;
  final DateTime Function() _clock;
  final Duration _leaseDuration;

  Future<void> heartbeat() async {
    await throwIfCancelled();
    final now = _utcNow();
    final result = await _store.renewLease(
      lease: lease,
      now: now,
      leaseExpiresAt: now.add(_leaseDuration),
    ).catchError((Object error) => throw _persistenceError(error));
    if (result != AqliEdgeLeaseMutation.applied) {
      throw _leaseException(result);
    }
  }

  Future<void> checkpoint(AqliEdgeStageCheckpoint checkpoint) async {
    await throwIfCancelled();
    final result = await _store.recordCheckpoint(
      lease: lease,
      checkpoint: checkpoint,
      now: _utcNow(),
    )
        .catchError((Object error) => throw _persistenceError(error));
    if (result != AqliEdgeLeaseMutation.applied) {
      throw _leaseException(result);
    }
  }

  Future<void> throwIfCancelled() async {
    cancellationToken.throwIfCancelled();
    final requested = await _store.isCancellationRequested(lease, now: _utcNow())
        .catchError((Object error) => throw _persistenceError(error));
    if (requested) {
      cancellationToken.cancel();
      throw const AqliEdgeOrchestrationException(
        code: AqliEdgeOrchestrationErrorCode.cancelled,
        message: 'Task cancellation was requested',
      );
    }
  }

  DateTime _utcNow() {
    final now = _clock();
    if (!now.isUtc) throw StateError('Worker clock must return UTC');
    return now;
  }

  AqliEdgeOrchestrationException _leaseException(AqliEdgeLeaseMutation result) =>
      AqliEdgeOrchestrationException(
        code: result == AqliEdgeLeaseMutation.taskCancelled
            ? AqliEdgeOrchestrationErrorCode.cancelled
            : result == AqliEdgeLeaseMutation.checkpointConflict
                ? AqliEdgeOrchestrationErrorCode.invalidTask
                : AqliEdgeOrchestrationErrorCode.persistenceUnavailable,
        message: 'Worker lease no longer authorizes mutation: ${result.name}',
        taskId: lease.taskId.value,
        retryable: result == AqliEdgeLeaseMutation.leaseLost,
      );
}

/// Executes at most one claimed task. A new worker process can safely reclaim
/// expired leases; fencing tokens prevent an old process from committing after
/// a newer worker has acquired the task.
final class AqliEdgeExecutionWorker {
  AqliEdgeExecutionWorker({
    required AqliEdgeWorkerStore store,
    required AqliEdgeExecutionRuntime runtime,
    required String ownerId,
    required Duration leaseDuration,
    DateTime Function()? clock,
  }) : _store = store,
       _runtime = runtime,
       _ownerId = ownerId,
       _leaseDuration = leaseDuration,
       _clock = clock ?? DateTime.now {
    _token(ownerId, 'ownerId');
    if (leaseDuration <= Duration.zero) {
      throw ArgumentError.value(leaseDuration, 'leaseDuration');
    }
  }

  final AqliEdgeWorkerStore _store;
  final AqliEdgeExecutionRuntime _runtime;
  final String _ownerId;
  final Duration _leaseDuration;
  final DateTime Function() _clock;

  Future<AqliEdgeWorkerDisposition> runOnce() async {
    final now = _now();
    final lease = await _store.claimNext(
      ownerId: _ownerId,
      now: now,
      leaseExpiresAt: now.add(_leaseDuration),
    );
    if (lease == null) return AqliEdgeWorkerDisposition.idle;

    final token = AqliEdgeCancellationToken();
    final context = AqliEdgeWorkerContext._(
      lease: lease,
      store: _store,
      cancellationToken: token,
      clock: _clock,
      leaseDuration: _leaseDuration,
    );

    late final AqliEdgeWorkerCompletion completion;
    try {
      await context.throwIfCancelled();
      completion = await _runtime.execute(lease.plan, context);
      await context.throwIfCancelled();
    } on AqliEdgeOrchestrationException catch (error) {
      if (error.code == AqliEdgeOrchestrationErrorCode.persistenceUnavailable) rethrow;
      if (error.code == AqliEdgeOrchestrationErrorCode.cancelled) {
        final cancelledAt = _now();
        final result = await _store.cancelAtomically(
          lease: lease,
          cancelledAt: cancelledAt,
          now: _now(),
        );
        return _terminalDisposition(result, AqliEdgeWorkerDisposition.cancelled);
      }
      final result = await _store.failAtomically(
        lease: lease,
        failure: AqliEdgeWorkerFailure(
          code: error.code,
          message: error.message,
          retryable: error.retryable,
        ),
        failedAt: _now(),
        now: _now(),
      );
      return _terminalDisposition(result, AqliEdgeWorkerDisposition.failed);
    } catch (error) {
      final result = await _store.failAtomically(
        lease: lease,
        failure: AqliEdgeWorkerFailure(
          code: AqliEdgeOrchestrationErrorCode.executionFailed,
          message: error.toString(),
          retryable: false,
        ),
        failedAt: _now(),
        now: _now(),
      );
      return _terminalDisposition(result, AqliEdgeWorkerDisposition.failed);
    }

    // Do not reinterpret a persistence/commit failure as an inference failure.
    // The commit may have an ambiguous outcome; recovery must inspect durable
    // task state using the fencing token and reservation ledger.
    final result = await _store.completeAtomically(
      lease: lease,
      completion: completion,
      completedAt: _now(),
      now: _now(),
    );
    return _terminalDisposition(result, AqliEdgeWorkerDisposition.completed);
  }

  DateTime _now() {
    final now = _clock();
    if (!now.isUtc) throw StateError('Worker clock must return UTC');
    return now;
  }

  AqliEdgeWorkerDisposition _terminalDisposition(
    AqliEdgeLeaseMutation result,
    AqliEdgeWorkerDisposition success,
  ) {
    switch (result) {
      case AqliEdgeLeaseMutation.applied:
        return success;
      case AqliEdgeLeaseMutation.leaseLost:
        return AqliEdgeWorkerDisposition.leaseLost;
      case AqliEdgeLeaseMutation.taskCancelled:
        return AqliEdgeWorkerDisposition.cancelled;
      case AqliEdgeLeaseMutation.taskTerminal:
        return AqliEdgeWorkerDisposition.idle;
      case AqliEdgeLeaseMutation.checkpointConflict:
        return AqliEdgeWorkerDisposition.failed;
    }
  }
}

AqliEdgeOrchestrationException _persistenceError(Object cause) =>
    AqliEdgeOrchestrationException(
      code: AqliEdgeOrchestrationErrorCode.persistenceUnavailable,
      message: 'Worker state could not be read or persisted',
      retryable: true,
      cause: cause,
    );

void _token(String value, String field) {
  if (value.trim().isEmpty || value.length > 200 ||
      value.contains('/') || value.contains(String.fromCharCode(92)) ||
      RegExp(r'\s').hasMatch(value)) {
    throw ArgumentError.value(value, field, 'Must be a non-empty opaque token');
  }
}
