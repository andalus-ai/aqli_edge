import 'package:path/path.dart' as p;

class ModelPreparationRequestLifecycle {
  int _currentRequestId = 0;

  int get currentRequestId => _currentRequestId;

  int beginRequest() {
    _currentRequestId += 1;
    return _currentRequestId;
  }

  bool isCurrent(int requestId) {
    return shouldApplyModelPreparationUpdate(
      requestId: requestId,
      currentRequestId: _currentRequestId,
    );
  }
}

bool shouldApplyModelPreparationUpdate({
  required int requestId,
  required int currentRequestId,
}) {
  return requestId == currentRequestId;
}

String staleModelPreparationLogLine(String modelPath) {
  return 'Ignored stale model preparation for ${p.basename(modelPath)}';
}
