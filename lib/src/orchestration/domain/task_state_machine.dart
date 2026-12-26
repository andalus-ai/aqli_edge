import 'errors.dart';
import 'execution.dart';

/// Pure task lifecycle transition policy.
///
/// Persistence, compare-and-swap and event sequencing belong to the task
/// repository/coordinator. This class defines the legal state graph only.
final class AqliEdgeTaskStateMachine {
  const AqliEdgeTaskStateMachine();

  static const Map<AqliEdgeTaskStatus, Set<AqliEdgeTaskStatus>> _transitions = {
    AqliEdgeTaskStatus.accepted: {
      AqliEdgeTaskStatus.validated,
      AqliEdgeTaskStatus.rejected,
      AqliEdgeTaskStatus.cancelled,
    },
    AqliEdgeTaskStatus.validated: {
      AqliEdgeTaskStatus.planned,
      AqliEdgeTaskStatus.rejected,
      AqliEdgeTaskStatus.cancelled,
    },
    AqliEdgeTaskStatus.planned: {
      AqliEdgeTaskStatus.queued,
      AqliEdgeTaskStatus.rejected,
      AqliEdgeTaskStatus.cancelled,
    },
    AqliEdgeTaskStatus.queued: {
      AqliEdgeTaskStatus.running,
      AqliEdgeTaskStatus.failed,
      AqliEdgeTaskStatus.cancelled,
    },
    AqliEdgeTaskStatus.running: {
      AqliEdgeTaskStatus.completed,
      AqliEdgeTaskStatus.failed,
      AqliEdgeTaskStatus.cancelled,
      AqliEdgeTaskStatus.compensating,
    },
    AqliEdgeTaskStatus.compensating: {
      AqliEdgeTaskStatus.compensated,
      AqliEdgeTaskStatus.failed,
    },
  };

  bool canTransition(AqliEdgeTaskStatus from, AqliEdgeTaskStatus to) {
    return _transitions[from]?.contains(to) ?? false;
  }

  void validateTransition(AqliEdgeTaskStatus from, AqliEdgeTaskStatus to) {
    if (!canTransition(from, to)) {
      throw AqliEdgeOrchestrationException(
        code: AqliEdgeOrchestrationErrorCode.invalidTask,
        message: 'Illegal task state transition: ${from.name} -> ${to.name}',
      );
    }
  }

  bool isTerminal(AqliEdgeTaskStatus status) {
    return const {
      AqliEdgeTaskStatus.completed,
      AqliEdgeTaskStatus.compensated,
      AqliEdgeTaskStatus.failed,
      AqliEdgeTaskStatus.cancelled,
      AqliEdgeTaskStatus.rejected,
    }.contains(status);
  }
}

