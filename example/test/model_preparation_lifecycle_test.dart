import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/runtime/model_preparation_lifecycle.dart';

void main() {
  group('model preparation request lifecycle', () {
    test('tracks current preparation requests', () {
      final lifecycle = ModelPreparationRequestLifecycle();

      expect(lifecycle.currentRequestId, 0);
      expect(lifecycle.isCurrent(0), isTrue);

      final first = lifecycle.beginRequest();
      expect(first, 1);
      expect(lifecycle.currentRequestId, 1);
      expect(lifecycle.isCurrent(first), isTrue);

      final second = lifecycle.beginRequest();
      expect(second, 2);
      expect(lifecycle.currentRequestId, 2);
      expect(lifecycle.isCurrent(first), isFalse);
      expect(lifecycle.isCurrent(second), isTrue);
    });

    test('keeps pure helper compatibility', () {
      expect(
        shouldApplyModelPreparationUpdate(requestId: 4, currentRequestId: 4),
        isTrue,
      );
      expect(
        shouldApplyModelPreparationUpdate(requestId: 4, currentRequestId: 5),
        isFalse,
      );
      expect(
        staleModelPreparationLogLine('/tmp/mobile_actions.litertlm'),
        'Ignored stale model preparation for mobile_actions.litertlm',
      );
    });
  });
}
