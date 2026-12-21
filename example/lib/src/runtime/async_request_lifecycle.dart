import 'dart:async';

class AsyncRequestLifecycle {
  int _currentRequestId = 0;

  int get currentRequestId => _currentRequestId;

  int beginRequest() {
    _currentRequestId += 1;
    return _currentRequestId;
  }

  bool isCurrent(int requestId) {
    return shouldApplyAsyncRequestUpdate(
      requestId: requestId,
      currentRequestId: _currentRequestId,
    );
  }
}

bool shouldApplyAsyncRequestUpdate({
  required int requestId,
  required int currentRequestId,
}) {
  return requestId == currentRequestId;
}

typedef AsyncRequestTimerFactory =
    Timer Function(Duration duration, void Function() callback);

Timer _defaultAsyncRequestTimerFactory(
  Duration duration,
  void Function() callback,
) {
  return Timer(duration, callback);
}

class DebouncedAsyncRequestLifecycle {
  DebouncedAsyncRequestLifecycle({
    AsyncRequestLifecycle? lifecycle,
    AsyncRequestTimerFactory timerFactory = _defaultAsyncRequestTimerFactory,
  }) : _lifecycle = lifecycle ?? AsyncRequestLifecycle(),
       _timerFactory = timerFactory;

  final AsyncRequestLifecycle _lifecycle;
  final AsyncRequestTimerFactory _timerFactory;
  Timer? _timer;

  int get currentRequestId => _lifecycle.currentRequestId;

  bool get hasPendingDebounce => _timer?.isActive ?? false;

  int beginImmediateRequest() {
    cancel();
    return _lifecycle.beginRequest();
  }

  int schedule(Duration duration, void Function(int requestId) callback) {
    cancel();
    final requestId = _lifecycle.beginRequest();
    _timer = _timerFactory(duration, () {
      _timer = null;
      if (!_lifecycle.isCurrent(requestId)) {
        return;
      }
      callback(requestId);
    });
    return requestId;
  }

  bool isCurrent(int requestId) {
    return _lifecycle.isCurrent(requestId);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    cancel();
  }
}
