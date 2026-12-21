import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/download_directories.dart';
import 'package:aqli_edge_example/src/widgets/download_directory_choice_dialog.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('returns the selected download directory choice', (tester) async {
    Future<DownloadDirectoryChoice?> choose(String label) async {
      DownloadDirectoryChoice? result;
      await tester.pumpWidget(
        WidgetHarness(
          child: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  result = await showDownloadDirectoryChoiceDialog(
                    context: context,
                    defaultDirectoryPath: '/tmp/aqli-edge/models',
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

      expect(find.text('Download directory'), findsOneWidget);
      expect(find.text('/tmp/aqli-edge/models'), findsOneWidget);

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      return result;
    }

    expect(await choose('Cancel'), DownloadDirectoryChoice.cancel);
    expect(await choose('Browse'), DownloadDirectoryChoice.browse);
    expect(await choose('Use default'), DownloadDirectoryChoice.useDefault);
  });
}
