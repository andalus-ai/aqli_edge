import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/remote_provider_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets(
    'composes remote source, extra fields, auth, and download actions',
    (tester) async {
      final events = <String>[];

      await tester.pumpWidget(
        WidgetHarness(
          child: _remoteProviderControls(
            onSourceChanged: (value) => events.add('source:$value'),
            onResetSource: () => events.add('reset'),
            onDownloadDirectoryChanged: (value) => events.add('dir:$value'),
            onUseCachedModel: () => events.add('cached'),
            onDownloadModel: () => events.add('download'),
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Provider model'),
        'new/model',
      );
      await tester.tap(find.text('Reset provider model'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Download directory'),
        '/tmp/provider-model',
      );
      await tester.tap(find.text('Use cached model'));
      await tester.tap(find.text('Download model'));

      expect(find.text('Provider extra field'), findsOneWidget);
      expect(find.text('Provider auth field'), findsOneWidget);
      expect(events, [
        'source:new/model',
        'reset',
        'dir:/tmp/provider-model',
        'cached',
        'download',
      ]);
    },
  );
}

Widget _remoteProviderControls({
  bool pickingDownloadDirectory = false,
  bool downloading = false,
  double? downloadProgress,
  String downloadStatus = 'Idle',
  ValueChanged<String>? onSourceChanged,
  VoidCallback? onResetSource,
  ValueChanged<String>? onDownloadDirectoryChanged,
  VoidCallback? onChooseDownloadDirectory,
  VoidCallback? onUseDefaultDownloadDirectory,
  VoidCallback? onUseCachedModel,
  VoidCallback? onRefreshCache,
  VoidCallback? onDownloadModel,
}) {
  return RemoteProviderControls(
    sourceController: testTextController(text: 'owner/model'),
    sourceLabel: 'Provider model',
    resetLabel: 'Reset provider model',
    onSourceChanged: onSourceChanged ?? ignoreString,
    onResetSource: onResetSource ?? noopCallback,
    extraControls: const [Text('Provider extra field')],
    downloadDirectoryController: testTextController(),
    pickingDownloadDirectory: pickingDownloadDirectory,
    downloading: downloading,
    downloadProgress: downloadProgress,
    downloadStatus: downloadStatus,
    onDownloadDirectoryChanged: onDownloadDirectoryChanged ?? ignoreString,
    onChooseDownloadDirectory: onChooseDownloadDirectory ?? noopCallback,
    onUseDefaultDownloadDirectory:
        onUseDefaultDownloadDirectory ?? noopCallback,
    onUseCachedModel: onUseCachedModel ?? noopCallback,
    onRefreshCache: onRefreshCache ?? noopCallback,
    onDownloadModel: onDownloadModel ?? noopCallback,
    authControl: const Text('Provider auth field'),
  );
}
