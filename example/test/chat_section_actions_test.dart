import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/chat_section_actions.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('enables diagnostics and disables message actions when empty', (
    tester,
  ) async {
    var diagnosticsCount = 0;
    var copyCount = 0;
    var clearCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: Row(
          children: buildChatSectionActions(
            hasMessages: false,
            onCopyChatDiagnostics: () {
              diagnosticsCount += 1;
            },
            onCopyChat: () {
              copyCount += 1;
            },
            onClearChat: () {
              clearCount += 1;
            },
          ),
        ),
      ),
    );

    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.fact_check_outlined),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.copy_all))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.playlist_remove),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.byTooltip('Copy redacted chat diagnostics'));
    await tester.tap(find.byTooltip('Copy redacted chat'));
    await tester.tap(find.byTooltip('Clear chat'));

    expect(diagnosticsCount, 1);
    expect(copyCount, 0);
    expect(clearCount, 0);
  });

  testWidgets('enables all actions when chat has messages', (tester) async {
    var diagnosticsCount = 0;
    var copyCount = 0;
    var clearCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: Row(
          children: buildChatSectionActions(
            hasMessages: true,
            onCopyChatDiagnostics: () {
              diagnosticsCount += 1;
            },
            onCopyChat: () {
              copyCount += 1;
            },
            onClearChat: () {
              clearCount += 1;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Copy redacted chat diagnostics'));
    await tester.tap(find.byTooltip('Copy redacted chat'));
    await tester.tap(find.byTooltip('Clear chat'));

    expect(diagnosticsCount, 1);
    expect(copyCount, 1);
    expect(clearCount, 1);
  });
}
