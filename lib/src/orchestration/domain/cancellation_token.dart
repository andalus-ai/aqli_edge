import 'dart:async';

/// Cooperative cancellation primitive shared by planners and executors.
///
/// Cancellation is monotonic and idempotent. Adapters must still document
/// whether an in-flight native call can be interrupted or only stopped between
/// calls/stages.
final class AqliEdgeCancellationToken {
  final Completer<void> _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;

  bool cancel() {
    if (isCancelled) return false;
    _cancelled.complete();
    return true;
  }

  void throwIfCancelled() {
    if (isCancelled) {
      throw StateError('AQLI Edge task was cancelled');
    }
  }
}
