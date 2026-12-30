import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../../application/outbox_dispatcher.dart';
import '../../domain/identifiers.dart';

/// SQLite implementation of durable, fenced outbox delivery claims.
///
/// Uses the same injected database connection as task and worker stores.
/// Network publication is deliberately outside this adapter and outside every
/// SQLite transaction.
final class AqliEdgeSqliteOutboxStore implements AqliEdgeOutboxStore {
  AqliEdgeSqliteOutboxStore(this._database);

  final Database _database;

  @override
  Future<List<AqliEdgeOutboxLease>> claimAvailable({
    required String ownerId,
    required DateTime now,
    required DateTime leaseExpiresAt,
    int limit = 16,
    int maxAttempts = 12,
  }) async {
    _requireUtc(now, 'now');
    _requireUtc(leaseExpiresAt, 'leaseExpiresAt');
    _requireToken(ownerId, 'ownerId');
    if (!leaseExpiresAt.isAfter(now)) {
      throw ArgumentError.value(leaseExpiresAt, 'leaseExpiresAt');
    }
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be between 1 and 100');
    }
    if (maxAttempts < 1) {
      throw ArgumentError.value(maxAttempts, 'maxAttempts');
    }

    return _database.transaction((txn) async {
      final nowUs = _micros(now);
      // A dispatcher that repeatedly crashes after claiming cannot keep an
      // event leased forever. Once its claim budget is exhausted, expiry
      // transitions the event to a durable dead-letter state.
      await txn.update(
        'outbox_events',
        {
          'dead_lettered_at_us': nowUs,
          'delivery_lease_id': null,
          'delivery_owner_id': null,
          'delivery_expires_at_us': null,
          'last_error_code': 'attempt_limit_exhausted',
        },
        where: 'delivered_at_us IS NULL AND dead_lettered_at_us IS NULL '
            'AND attempts >= ? AND available_at_us <= ? '
            'AND (delivery_lease_id IS NULL OR delivery_expires_at_us <= ?)',
        whereArgs: [maxAttempts, nowUs, nowUs],
      );
      final rows = await txn.rawQuery(
        'SELECT event_id, task_id, event_type, payload_json, attempts, '
        'created_at_us, delivery_fencing_token '
        'FROM outbox_events '
        'WHERE delivered_at_us IS NULL AND dead_lettered_at_us IS NULL '
        'AND available_at_us <= ? '
        'AND attempts < ? '
        'AND (delivery_lease_id IS NULL OR delivery_expires_at_us <= ?) '
        'ORDER BY created_at_us ASC, event_id ASC LIMIT ?',
        [nowUs, maxAttempts, nowUs, limit],
      );
      final leases = <AqliEdgeOutboxLease>[];
      for (final row in rows) {
        final eventId = row['event_id']! as String;
        final previousFence = row['delivery_fencing_token']! as int;
        final fencingToken = previousFence + 1;
        final attempt = (row['attempts']! as int) + 1;
        final leaseId = sha256.convert(utf8.encode(
          '$eventId|$ownerId|$fencingToken|$nowUs',
        )).toString();
        final updated = await txn.update(
          'outbox_events',
          {
            'attempts': attempt,
            'delivery_lease_id': leaseId,
            'delivery_owner_id': ownerId,
            'delivery_fencing_token': fencingToken,
            'delivery_expires_at_us': _micros(leaseExpiresAt),
          },
          where: 'event_id = ? AND delivered_at_us IS NULL '
              'AND dead_lettered_at_us IS NULL AND available_at_us <= ? '
              'AND attempts < ? '
              'AND (delivery_lease_id IS NULL OR delivery_expires_at_us <= ?) '
              'AND delivery_fencing_token = ?',
          whereArgs: [eventId, nowUs, maxAttempts, nowUs, previousFence],
        );
        if (updated != 1) continue;
        leases.add(AqliEdgeOutboxLease(
          eventId: eventId,
          taskId: AqliEdgeTaskId(row['task_id']! as String),
          eventType: row['event_type']! as String,
          payloadJson: row['payload_json']! as String,
          attempt: attempt,
          createdAt: _fromMicros(row['created_at_us']! as int),
          leaseId: leaseId,
          ownerId: ownerId,
          fencingToken: fencingToken,
          expiresAt: leaseExpiresAt,
        ));
      }
      return List.unmodifiable(leases);
    });
  }

  @override
  Future<AqliEdgeOutboxMutation> acknowledge({
    required AqliEdgeOutboxLease lease,
    required DateTime deliveredAt,
    required DateTime now,
  }) async {
    _requireUtc(deliveredAt, 'deliveredAt');
    _requireUtc(now, 'now');
    if (deliveredAt.isAfter(now)) {
      throw ArgumentError.value(deliveredAt, 'deliveredAt');
    }
    return _database.transaction((txn) async {
      final rows = await txn.query(
        'outbox_events',
        columns: ['delivered_at_us'],
        where: 'event_id = ?',
        whereArgs: [lease.eventId],
        limit: 1,
      );
      if (rows.isEmpty) return AqliEdgeOutboxMutation.leaseLost;
      if (rows.single['delivered_at_us'] != null) {
        return AqliEdgeOutboxMutation.alreadyDelivered;
      }
      final updated = await txn.update(
        'outbox_events',
        {
          'delivered_at_us': _micros(deliveredAt),
          'delivery_lease_id': null,
          'delivery_owner_id': null,
          'delivery_expires_at_us': null,
          'last_error_code': null,
        },
        where: 'event_id = ? AND delivered_at_us IS NULL '
            'AND dead_lettered_at_us IS NULL AND delivery_lease_id = ? '
            'AND delivery_owner_id = ? AND delivery_fencing_token = ? '
            'AND delivery_expires_at_us > ?',
        whereArgs: [
          lease.eventId,
          lease.leaseId,
          lease.ownerId,
          lease.fencingToken,
          _micros(now),
        ],
      );
      return updated == 1
          ? AqliEdgeOutboxMutation.applied
          : AqliEdgeOutboxMutation.leaseLost;
    });
  }

  @override
  Future<AqliEdgeOutboxMutation> reschedule({
    required AqliEdgeOutboxLease lease,
    required DateTime failedAt,
    required DateTime now,
    required DateTime availableAt,
    required String errorCode,
    required int maxAttempts,
  }) async {
    _requireUtc(failedAt, 'failedAt');
    _requireUtc(now, 'now');
    _requireUtc(availableAt, 'availableAt');
    if (failedAt.isAfter(now) || !availableAt.isAfter(now)) {
      throw ArgumentError('Failure must not be in the future and retry must be delayed');
    }
    _requireToken(errorCode, 'errorCode');
    if (maxAttempts < 1) {
      throw ArgumentError.value(maxAttempts, 'maxAttempts');
    }

    return _database.transaction((txn) async {
      final rows = await txn.query(
        'outbox_events',
        columns: ['attempts', 'delivered_at_us', 'dead_lettered_at_us'],
        where: 'event_id = ?',
        whereArgs: [lease.eventId],
        limit: 1,
      );
      if (rows.isEmpty || rows.single['delivered_at_us'] != null ||
          rows.single['dead_lettered_at_us'] != null) {
        return AqliEdgeOutboxMutation.leaseLost;
      }
      final attempts = rows.single['attempts']! as int;
      final deadLetter = attempts >= maxAttempts;
      final values = <String, Object?>{
        'delivery_lease_id': null,
        'delivery_owner_id': null,
        'delivery_expires_at_us': null,
        'last_error_code': errorCode,
        if (deadLetter) 'dead_lettered_at_us': _micros(failedAt),
        if (!deadLetter) 'available_at_us': _micros(availableAt),
      };
      final updated = await txn.update(
        'outbox_events',
        values,
        where: 'event_id = ? AND delivered_at_us IS NULL '
            'AND dead_lettered_at_us IS NULL AND delivery_lease_id = ? '
            'AND delivery_owner_id = ? AND delivery_fencing_token = ? '
            'AND delivery_expires_at_us > ? AND attempts = ?',
        whereArgs: [
          lease.eventId,
          lease.leaseId,
          lease.ownerId,
          lease.fencingToken,
          _micros(now),
          lease.attempt,
        ],
      );
      if (updated != 1) return AqliEdgeOutboxMutation.leaseLost;
      return deadLetter
          ? AqliEdgeOutboxMutation.deadLettered
          : AqliEdgeOutboxMutation.rescheduled;
    });
  }

  static int _micros(DateTime value) => value.toUtc().microsecondsSinceEpoch;

  static DateTime _fromMicros(int value) =>
      DateTime.fromMicrosecondsSinceEpoch(value, isUtc: true);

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
