import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/runtime/async_request_lifecycle.dart';

void main() {
  group('async request lifecycle', () {
    test('marks only the latest request as current', () {
      final lifecycle = AsyncRequestLifecycle();

      expect(lifecycle.currentRequestId, 0);
      expect(lifecycle.isCurrent(0), isTrue);

      final first = lifecycle.beginRequest();
      expect(first, 1);
      expect(lifecycle.isCurrent(first), isTrue);

      final second = lifecycle.beginRequest();
      expect(second, 2);
      expect(lifecycle.currentRequestId, 2);
      expect(lifecycle.isCurrent(first), isFalse);
      expect(lifecycle.isCurrent(second), isTrue);
    });

    test('keeps pure helper behavior available', () {
      expect(
        shouldApplyAsyncRequestUpdate(requestId: 7, currentRequestId: 7),
        isTrue,
      );
      expect(
        shouldApplyAsyncRequestUpdate(requestId: 7, currentRequestId: 8),
        isFalse,
      );
    });
  });

  group('debounced async request lifecycle', () {
    test('cancels pending debounce when a newer request is scheduled', () {
      final timers = <_FakeTimer>[];
      final lifecycle = DebouncedAsyncRequestLifecycle(
        timerFactory: (duration, callback) {
          final timer = _FakeTimer(callback);
          timers.add(timer);
          return timer;
        },
      );
      final fired = <int>[];

      final first = lifecycle.schedule(
        const Duration(milliseconds: 250),
        fired.add,
      );
      final second = lifecycle.schedule(
        const Duration(milliseconds: 250),
        fired.add,
      );

      expect(first, 1);
      expect(second, 2);
      expect(timers, hasLength(2));
      expect(timers.first.isActive, isFalse);
      expect(timers.last.isActive, isTrue);

      timers.first.fire();
      expect(fired, isEmpty);

      timers.last.fire();
      expect(fired, [second]);
      expect(lifecycle.hasPendingDebounce, isFalse);
    });

    test('immediate requests cancel pending debounce and become current', () {
      final timers = <_FakeTimer>[];
      final lifecycle = DebouncedAsyncRequestLifecycle(
        timerFactory: (duration, callback) {
          final timer = _FakeTimer(callback);
          timers.add(timer);
          return timer;
        },
      );
      final fired = <int>[];

      final scheduled = lifecycle.schedule(
        const Duration(milliseconds: 250),
        fired.add,
      );
      final immediate = lifecycle.beginImmediateRequest();

      expect(scheduled, 1);
      expect(immediate, 2);
      expect(timers.single.isActive, isFalse);
      expect(lifecycle.isCurrent(scheduled), isFalse);
      expect(lifecycle.isCurrent(immediate), isTrue);

      timers.single.fire();
      expect(fired, isEmpty);
    });
  });
}

class _FakeTimer implements Timer {
  _FakeTimer(this._callback);

  final void Function() _callback;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() {
    _active = false;
  }

  void fire() {
    if (!_active) {
      return;
    }
    _active = false;
    _callback();
  }
}
