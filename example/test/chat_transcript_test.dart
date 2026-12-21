import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/widgets/chat_transcript.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('shows empty transcript state', (tester) async {
    final controller = testScrollController();

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatTranscript(messages: const [], scrollController: controller),
      ),
    );

    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('renders chat bubbles for messages', (tester) async {
    final controller = testScrollController();

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatTranscript(
          scrollController: controller,
          messages: [
            ChatMessage(
              role: 'user',
              text: 'Where is Indonesia?',
              createdAt: DateTime(2026),
            ),
            ChatMessage(
              role: 'assistant',
              text: 'Indonesia is in Southeast Asia.',
              createdAt: DateTime(2026),
            ),
          ],
        ),
      ),
    );

    expect(find.text('USER'), findsOneWidget);
    expect(find.text('Where is Indonesia?'), findsOneWidget);
    expect(find.text('ASSISTANT'), findsOneWidget);
    expect(find.text('Indonesia is in Southeast Asia.'), findsOneWidget);
  });

  testWidgets('renders transcript bubble controls and copies text', (
    tester,
  ) async {
    final controller = testScrollController();
    final clipboardCalls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardCalls.add(call);
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.pumpWidget(
      WidgetHarness(
        child: ChatTranscript(
          scrollController: controller,
          messages: [
            ChatMessage(
              role: 'transcript',
              text: 'Authorization: Bearer hf_abcdefghijklmnopqrstuvwxyz',
              createdAt: DateTime(2026, 1, 1, 2, 3, 4),
            ),
          ],
        ),
      ),
    );

    expect(find.text('TRANSCRIPT'), findsOneWidget);
    expect(find.text('02:03:04'), findsOneWidget);
    expect(find.byIcon(Icons.notes), findsOneWidget);
    expect(
      find.text('Authorization: Bearer hf_abcdefghijklmnopqrstuvwxyz'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Copy redacted transcript'));
    await tester.pump();

    expect(clipboardCalls, hasLength(1));
    expect(clipboardCalls.single.arguments, {
      'text': 'Authorization: Bearer [redacted]',
    });
    expect(find.text('Copied redacted TRANSCRIPT'), findsOneWidget);
  });
}
