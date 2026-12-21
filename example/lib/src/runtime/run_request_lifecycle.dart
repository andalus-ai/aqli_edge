import 'package:path/path.dart' as p;

class RunInvalidationUpdate {
  const RunInvalidationUpdate({
    required this.currentRequestId,
    required this.running,
    required this.activeRunRequest,
  });

  final int currentRequestId;
  final bool running;
  final int? activeRunRequest;
}

class RunActivationUpdate {
  const RunActivationUpdate({
    required this.running,
    required this.activeRunRequest,
  });

  final bool running;
  final int activeRunRequest;
}

class RunCompletionUpdate {
  const RunCompletionUpdate({
    required this.shouldApply,
    required this.running,
    required this.activeRunRequest,
  });

  final bool shouldApply;
  final bool running;
  final int? activeRunRequest;
}

class RunRequestLifecycle {
  int _currentRequestId = 0;
  bool _running = false;
  int? _activeRunRequest;

  int get currentRequestId => _currentRequestId;

  bool get running => _running;

  int? get activeRunRequest => _activeRunRequest;

  int beginRequest() {
    _currentRequestId += 1;
    return _currentRequestId;
  }

  bool isCurrent(int requestId) {
    return shouldApplyRunUpdate(
      requestId: requestId,
      currentRequestId: _currentRequestId,
    );
  }

  RunInvalidationUpdate invalidate() {
    final update = invalidatedRunRequestUpdate(
      currentRequestId: _currentRequestId,
      running: _running,
      activeRunRequest: _activeRunRequest,
    );
    _currentRequestId = update.currentRequestId;
    _running = update.running;
    _activeRunRequest = update.activeRunRequest;
    return update;
  }

  RunActivationUpdate activate(int requestId) {
    final update = activatedRunRequestUpdate(requestId);
    _running = update.running;
    _activeRunRequest = update.activeRunRequest;
    return update;
  }

  RunCompletionUpdate complete(int requestId) {
    final update = completedRunRequestUpdate(
      requestId: requestId,
      running: _running,
      activeRunRequest: _activeRunRequest,
    );
    if (update.shouldApply) {
      _running = update.running;
      _activeRunRequest = update.activeRunRequest;
    }
    return update;
  }
}

bool shouldApplyRunUpdate({
  required int requestId,
  required int currentRequestId,
}) {
  return requestId == currentRequestId;
}

String staleRunResultLogLine(String modelPath) {
  return 'Ignored stale run result for ${p.basename(modelPath)}';
}

RunInvalidationUpdate invalidatedRunRequestUpdate({
  required int currentRequestId,
  required bool running,
  required int? activeRunRequest,
}) {
  final cancelActiveRun = running && activeRunRequest != null;
  return RunInvalidationUpdate(
    currentRequestId: currentRequestId + 1,
    running: cancelActiveRun ? false : running,
    activeRunRequest: cancelActiveRun ? null : activeRunRequest,
  );
}

RunActivationUpdate activatedRunRequestUpdate(int requestId) {
  return RunActivationUpdate(running: true, activeRunRequest: requestId);
}

RunCompletionUpdate completedRunRequestUpdate({
  required int requestId,
  required bool running,
  required int? activeRunRequest,
}) {
  final shouldApply = activeRunRequest == requestId;
  return RunCompletionUpdate(
    shouldApply: shouldApply,
    running: shouldApply ? false : running,
    activeRunRequest: shouldApply ? null : activeRunRequest,
  );
}
