import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/widgets/activity_log_section.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('shows an empty state with disabled header actions', (
    tester,
  ) async {
    var copyCount = 0;
    var previewCount = 0;
    var saveCount = 0;
    var clearCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ActivityLogSection(
          logs: const [],
          onCopyLogs: () {
            copyCount += 1;
          },
          onPreviewSupportBundle: () {
            previewCount += 1;
          },
          onSaveSupportBundle: () {
            saveCount += 1;
          },
          onClearLogs: () {
            clearCount += 1;
          },
        ),
      ),
    );

    expect(find.text('No logs yet'), findsOneWidget);

    final copyButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.content_copy),
    );
    final supportButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.bug_report_outlined),
    );
    final previewButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.visibility_outlined),
    );
    final saveButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.save_alt),
    );
    final clearButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.delete_outline),
    );
    expect(supportButton.onPressed, isNull);
    expect(previewButton.onPressed, isNotNull);
    expect(saveButton.onPressed, isNotNull);
    expect(copyButton.onPressed, isNull);
    expect(clearButton.onPressed, isNull);
    expect(copyCount, 0);
    expect(previewCount, 0);
    expect(saveCount, 0);
    expect(clearCount, 0);
  });

  testWidgets('calls header actions for visible log entries', (tester) async {
    var supportCount = 0;
    var previewCount = 0;
    var saveCount = 0;
    var copyCount = 0;
    var clearCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: ActivityLogSection(
          logs: [
            LogEntry(
              time: DateTime(2026, 5, 30, 8, 15),
              message: 'Model probe ready',
            ),
          ],
          onCopySupportBundle: () {
            supportCount += 1;
          },
          onPreviewSupportBundle: () {
            previewCount += 1;
          },
          onSaveSupportBundle: () {
            saveCount += 1;
          },
          onCopyLogs: () {
            copyCount += 1;
          },
          onClearLogs: () {
            clearCount += 1;
          },
        ),
      ),
    );

    expect(find.textContaining('Model probe ready'), findsOneWidget);

    await tester.tap(find.byTooltip('Copy redacted support bundle'));
    await tester.pump();
    await tester.tap(find.byTooltip('Preview redacted support bundle'));
    await tester.pump();
    await tester.tap(find.byTooltip('Save redacted support bundle'));
    await tester.pump();
    await tester.tap(find.byTooltip('Copy redacted activity log'));
    await tester.pump();
    await tester.tap(find.byTooltip('Clear activity log'));
    await tester.pump();

    expect(supportCount, 1);
    expect(previewCount, 1);
    expect(saveCount, 1);
    expect(copyCount, 1);
    expect(clearCount, 1);
  });
}
