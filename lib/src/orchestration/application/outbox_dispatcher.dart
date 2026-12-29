import '../domain/identifiers.dart';

/// A fenced claim on one durable outbox event.
///
/// The payload remains serialized so transports can choose their own codec
/// without coupling the orchestration application layer to JSON schemas.
final class AqliEdgeOutboxLease {
  const AqliEdgeOutboxLease({
    required this.eventId,
    required this.taskId,
    required this.eventType,
    required this.payloadJson,
    required this.attempt,
    required this.createdAt,
    required this.leaseId,
    required this.ownerId,
    required this.fencingToken,
    required this.expiresAt,
  });

  final String eventId;
  final AqliEdgeTaskId taskId;
  final String eventType;
  final String payloadJson;
  final int attempt;
  final DateTime createdAt;
  final String leaseId;
  final String ownerId;
  final int fencingToken;
  final DateTime expiresAt;
}

enum AqliEdgeOutboxMutation {
  applied,
  alreadyDelivered,
  leaseLost,
  rescheduled,
  deadLettered,
}

/// Database-neutral outbox persistence contract.
///
/// Implementations must commit claims, acknowledgements and retries atomically.
/// Publishers must never be invoked from inside these operations.
abstract interface class AqliEdgeOutboxStore {
  Future<List<AqliEdgeOutboxLease>> claimAvailable({
    required String ownerId,
    required DateTime now,
    required DateTime leaseExpiresAt,
    int limit = 16,
    int maxAttempts = 12,
  });

  Future<AqliEdgeOutboxMutation> acknowledge({
    required AqliEdgeOutboxLease lease,
    required DateTime deliveredAt,
    required DateTime now,
  });

  Future<AqliEdgeOutboxMutation> reschedule({
    required AqliEdgeOutboxLease lease,
    required DateTime failedAt,
    required DateTime now,
    required DateTime availableAt,
    required String errorCode,
    required int maxAttempts,
  });
}

typedef AqliEdgeOutboxPublisher =
    Future<void> Function(AqliEdgeOutboxLease event);

/// Bounded at-least-once dispatcher. Delivery happens outside database
/// transactions; a crash after publish and before acknowledgement may replay
/// the same event ID, so downstream consumers must deduplicate by event ID.
final class AqliEdgeOutboxDispatcher {
  AqliEdgeOutboxDispatcher({
    required AqliEdgeOutboxStore store,
    required AqliEdgeOutboxPublisher publish,
    this.maxAttempts = 12,
    this.baseBackoff = const Duration(seconds: 1),
    this.maxBackoff = const Duration(minutes: 15),
  }) : _store = store,
       _publish = publish {
    if (maxAttempts < 1) {
      throw ArgumentError.value(maxAttempts, 'maxAttempts');
    }
    if (baseBackoff <= Duration.zero ||
        maxBackoff < baseBackoff) {
      throw ArgumentError('Backoff bounds must be positive and ordered');
    }
  }

  final AqliEdgeOutboxStore _store;
  final AqliEdgeOutboxPublisher _publish;
  final int maxAttempts;
  final Duration baseBackoff;
  final Duration maxBackoff;

  Future<AqliEdgeOutboxDispatchResult> dispatchBatch({
    required String ownerId,
    required DateTime now,
    required DateTime leaseExpiresAt,
    required DateTime Function() clock,
    int limit = 16,
  }) async {
    if (!now.isUtc || !leaseExpiresAt.isUtc ||
        !leaseExpiresAt.isAfter(now)) {
      throw ArgumentError('Dispatch timestamps must be UTC and lease must be future');
    }
    final claimed = await _store.claimAvailable(
      ownerId: ownerId,
      now: now,
      leaseExpiresAt: leaseExpiresAt,
      limit: limit,
      maxAttempts: maxAttempts,
    );
    var delivered = 0;
    var rescheduled = 0;
    var deadLettered = 0;
    var leaseLost = 0;
    for (final event in claimed) {
      var publishFailed = false;
      try {
        await _publish(event);
      } catch (_) {
        // Do not persist exception text: it may contain payloads or secrets.
        publishFailed = true;
      }
      final finishedAt = clock();
      if (!finishedAt.isUtc) {
        throw ArgumentError.value(finishedAt, 'clock', 'Must return UTC');
      }
      if (publishFailed) {
        final delay = _backoffForAttempt(event.attempt);
        final result = await _store.reschedule(
          lease: event,
          failedAt: finishedAt,
          now: finishedAt,
          availableAt: finishedAt.add(delay),
          errorCode: 'publisher_failure',
          maxAttempts: maxAttempts,
        );
        if (result == AqliEdgeOutboxMutation.rescheduled) {
          rescheduled++;
        } else if (result == AqliEdgeOutboxMutation.deadLettered) {
          deadLettered++;
        } else {
          leaseLost++;
        }
      } else {
        final result = await _store.acknowledge(
          lease: event,
          deliveredAt: finishedAt,
          now: finishedAt,
        );
        if (result == AqliEdgeOutboxMutation.applied ||
            result == AqliEdgeOutboxMutation.alreadyDelivered) {
          delivered++;
        } else {
          leaseLost++;
        }
      }
    }
    return AqliEdgeOutboxDispatchResult(
      claimed: claimed.length,
      delivered: delivered,
      rescheduled: rescheduled,
      deadLettered: deadLettered,
      leaseLost: leaseLost,
    );
  }

  Duration _backoffForAttempt(int attempt) {
    final exponent = (attempt - 1).clamp(0, 30);
    var micros = baseBackoff.inMicroseconds;
    for (var i = 0; i < exponent; i++) {
      if (micros >= maxBackoff.inMicroseconds ~/ 2) {
        micros = maxBackoff.inMicroseconds;
        break;
      }
      micros *= 2;
    }
    return Duration(
      microseconds: micros.clamp(0, maxBackoff.inMicroseconds).toInt(),
    );
  }
}

final class AqliEdgeOutboxDispatchResult {
  const AqliEdgeOutboxDispatchResult({
    required this.claimed,
    required this.delivered,
    required this.rescheduled,
    required this.deadLettered,
    required this.leaseLost,
  });

  final int claimed;
  final int delivered;
  final int rescheduled;
  final int deadLettered;
  final int leaseLost;
}
