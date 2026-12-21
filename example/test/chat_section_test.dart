import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/run_readiness.dart';
import 'package:aqli_edge_example/src/runtime/run_results.dart';
import 'package:aqli_edge_example/src/services/stt_audio_files.dart';
import 'package:aqli_edge_example/src/services/vision_image_files.dart';
import 'package:aqli_edge_example/src/widgets/chat_section.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('disables clear chat when there are no messages', (tester) async {
    var copyCount = 0;
    var diagnosticsCount = 0;
    var clearCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        scrollable: true,
        child: _chatSection(
          messages: const [],
          onCopyChatDiagnostics: () => diagnosticsCount += 1,
          onCopyChat: () => copyCount += 1,
          onClearChat: () => clearCount += 1,
        ),
      ),
    );

    final diagnosticsButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.fact_check_outlined),
    );
    final copyButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.copy_all),
    );
    final clearButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.playlist_remove),
    );
    expect(diagnosticsButton.onPressed, isNotNull);
    expect(copyButton.onPressed, isNull);
    expect(clearButton.onPressed, isNull);
    await tester.tap(find.byTooltip('Copy redacted chat diagnostics'));
    expect(diagnosticsCount, 1);
    expect(copyCount, 0);
    expect(clearCount, 0);
  });

  testWidgets('runs chat header actions when messages exist', (tester) async {
    var diagnosticsCount = 0;
    var copyCount = 0;
    var clearCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        scrollable: true,
        child: _chatSection(
          messages: [
            ChatMessage(
              role: 'assistant',
              text: 'hello edge',
              createdAt: DateTime(2026),
            ),
          ],
          onCopyChatDiagnostics: () => diagnosticsCount += 1,
          onCopyChat: () => copyCount += 1,
          onClearChat: () => clearCount += 1,
        ),
      ),
    );

    final diagnosticsButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.fact_check_outlined),
    );
    final copyButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.copy_all),
    );
    final clearButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.playlist_remove),
    );
    expect(diagnosticsButton.onPressed, isNotNull);
    expect(copyButton.onPressed, isNotNull);
    expect(clearButton.onPressed, isNotNull);

    await tester.tap(find.byTooltip('Copy redacted chat diagnostics'));
    await tester.tap(find.byTooltip('Copy redacted chat'));
    await tester.tap(find.byTooltip('Clear chat'));
    expect(diagnosticsCount, 1);
    expect(copyCount, 1);
    expect(clearCount, 1);
  });
}

ChatSection _chatSection({
  required List<ChatMessage> messages,
  VoidCallback? onCopyChatDiagnostics,
  required VoidCallback onCopyChat,
  required VoidCallback onClearChat,
}) {
  return ChatSection(
    runMode: RunMode.text,
    ttsOutputMode: TtsOutputMode.play,
    maxGeneratedTokens: minimumGeneratedTokens,
    messages: messages,
    runDiagnostics: null,
    chatScrollController: testScrollController(),
    promptController: testTextController(text: 'hello'),
    voiceController: testTextController(text: 'en female'),
    sttAudioPathController: testTextController(),
    sttAudioPathState: const SttAudioPathState(
      path: '',
      status: 'Not required',
      blockReason: null,
    ),
    visionImagePathController: testTextController(),
    visionImagePathState: const VisionImagePathState(
      path: '',
      status: 'Not required',
      blockReason: null,
    ),
    runReadiness: const RunReadinessState(
      blockReason: null,
      summary: 'Ready',
      willCheckModelBeforeRun: false,
    ),
    running: false,
    pickingSttAudio: false,
    pickingVisionImage: false,
    onRunModeChanged: (_) {},
    onTtsOutputModeChanged: (_) {},
    onMaxGeneratedTokensChanged: (_) {},
    onMaxGeneratedTokensChangeEnd: (_) {},
    onPickSttAudio: () {},
    onClearSttAudio: () {},
    onPickVisionImage: () {},
    onClearVisionImage: () {},
    onCopyChatDiagnostics: onCopyChatDiagnostics ?? () {},
    onCopyChat: onCopyChat,
    onClearChat: onClearChat,
    onRun: () {},
  );
}
