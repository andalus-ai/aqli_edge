import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_dialog_actions.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('builds copy save and close actions', (tester) async {
    var copyCount = 0;
    var saveCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (dialogContext) {
                    return AlertDialog(
                      title: const Text('Preview'),
                      actions: buildSupportBundlePreviewDialogActions(
                        context: dialogContext,
                        onCopy: () {
                          copyCount += 1;
                        },
                        onSave: () {
                          saveCount += 1;
                        },
                      ),
                    );
                  },
                );
              },
              child: const Text('Open'),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Copy redacted'), findsOneWidget);
    expect(find.text('Save redacted'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);

    await tester.tap(find.text('Copy redacted'));
    await tester.tap(find.text('Save redacted'));

    expect(copyCount, 1);
    expect(saveCount, 1);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Preview'), findsNothing);
  });

  testWidgets('omits optional copy and save actions', (tester) async {
    await tester.pumpWidget(
      WidgetHarness(
        child: Builder(
          builder: (context) {
            return AlertDialog(
              actions: buildSupportBundlePreviewDialogActions(context: context),
            );
          },
        ),
      ),
    );

    expect(find.text('Copy redacted'), findsNothing);
    expect(find.text('Save redacted'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
  });
}
