import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/clipboard_actions.dart';

void main() {
  group('clipboard actions', () {
    test('copies text through injected writer', () async {
      String? copied;

      final result = await copyTextToClipboard(
        text: 'redacted diagnostics',
        successLogMessage: 'Diagnostics copied',
        successFeedbackMessage: 'Copied',
        failureLogPrefix: 'Diagnostics copy failed',
        failureFeedbackMessage: 'Could not copy',
        writeClipboard: (text) async {
          copied = text;
        },
      );

      expect(copied, 'redacted diagnostics');
      expect(result.status, ClipboardActionStatus.completed);
      expect(result.completed, isTrue);
      expect(result.logMessage, 'Diagnostics copied');
      expect(result.feedbackMessage, 'Copied');
    });

    test(
      'reports copy failures with log prefix and feedback message',
      () async {
        final result = await copyTextToClipboard(
          text: 'diagnostics',
          successLogMessage: 'Diagnostics copied',
          successFeedbackMessage: 'Copied',
          failureLogPrefix: 'Diagnostics copy failed',
          failureFeedbackMessage: 'Could not copy',
          writeClipboard: (_) async {
            throw StateError('clipboard unavailable');
          },
        );

        expect(result.status, ClipboardActionStatus.failed);
        expect(result.completed, isFalse);
        expect(
          result.logMessage,
          'Diagnostics copy failed: Bad state: clipboard unavailable',
        );
        expect(result.feedbackMessage, 'Could not copy');
      },
    );
  });
}
