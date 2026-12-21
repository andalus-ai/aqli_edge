import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/runtime/run_request_lifecycle.dart';

void main() {
  group('run request lifecycle', () {
    test('tracks request activation completion and stale completions', () {
      final lifecycle = RunRequestLifecycle();

      final first = lifecycle.beginRequest();
      expect(first, 1);
      expect(lifecycle.isCurrent(first), isTrue);
      expect(lifecycle.running, isFalse);

      final activation = lifecycle.activate(first);
      expect(activation.running, isTrue);
      expect(activation.activeRunRequest, first);
      expect(lifecycle.running, isTrue);
      expect(lifecycle.activeRunRequest, first);

      final second = lifecycle.beginRequest();
      expect(second, 2);
      expect(lifecycle.isCurrent(first), isFalse);
      expect(lifecycle.isCurrent(second), isTrue);
      expect(lifecycle.running, isTrue);
      expect(lifecycle.activeRunRequest, first);

      lifecycle.activate(second);
      expect(lifecycle.running, isTrue);
      expect(lifecycle.activeRunRequest, second);

      final staleCompletion = lifecycle.complete(first);
      expect(staleCompletion.shouldApply, isFalse);
      expect(lifecycle.running, isTrue);
      expect(lifecycle.activeRunRequest, second);

      final matchingCompletion = lifecycle.complete(second);
      expect(matchingCompletion.shouldApply, isTrue);
      expect(lifecycle.running, isFalse);
      expect(lifecycle.activeRunRequest, isNull);
    });

    test('invalidates active runs and advances the current request id', () {
      final lifecycle = RunRequestLifecycle();
      final request = lifecycle.beginRequest();
      lifecycle.activate(request);

      final update = lifecycle.invalidate();

      expect(update.currentRequestId, 2);
      expect(update.running, isFalse);
      expect(update.activeRunRequest, isNull);
      expect(lifecycle.currentRequestId, 2);
      expect(lifecycle.running, isFalse);
      expect(lifecycle.activeRunRequest, isNull);
      expect(lifecycle.isCurrent(request), isFalse);
    });
  });
}
