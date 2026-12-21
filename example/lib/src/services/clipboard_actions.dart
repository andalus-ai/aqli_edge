import 'package:flutter/services.dart';

enum ClipboardActionStatus { completed, failed }

class ClipboardActionResult {
  const ClipboardActionResult({
    required this.status,
    required this.logMessage,
    required this.feedbackMessage,
  });

  final ClipboardActionStatus status;
  final String logMessage;
  final String feedbackMessage;

  bool get completed => status == ClipboardActionStatus.completed;
}

typedef ClipboardTextWriter = Future<void> Function(String text);

Future<ClipboardActionResult> copyTextToClipboard({
  required String text,
  required String successLogMessage,
  required String successFeedbackMessage,
  required String failureLogPrefix,
  required String failureFeedbackMessage,
  ClipboardTextWriter writeClipboard = writeClipboardText,
}) async {
  try {
    await writeClipboard(text);
    return ClipboardActionResult(
      status: ClipboardActionStatus.completed,
      logMessage: successLogMessage,
      feedbackMessage: successFeedbackMessage,
    );
  } catch (error) {
    return ClipboardActionResult(
      status: ClipboardActionStatus.failed,
      logMessage: '$failureLogPrefix: $error',
      feedbackMessage: failureFeedbackMessage,
    );
  }
}

Future<void> writeClipboardText(String text) async {
  await Clipboard.setData(ClipboardData(text: text));
}
