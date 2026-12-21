import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/remote_download_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('runs common remote download actions', (tester) async {
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: _remoteDownloadControls(
          onDownloadDirectoryChanged: (value) => events.add('dir:$value'),
          onChooseDownloadDirectory: () => events.add('choose'),
          onUseDefaultDownloadDirectory: () => events.add('default'),
          onUseCachedModel: () => events.add('cached'),
          onRefreshCache: () => events.add('refresh'),
          onDownloadModel: () => events.add('download'),
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Download directory'),
      '/tmp/aqli-edge',
    );
    await tester.tap(find.text('Choose download folder'));
    await tester.tap(find.text('Use default folder'));
    await tester.tap(find.text('Use cached model'));
    await tester.tap(find.text('Refresh cache'));
    await tester.tap(find.text('Download model'));

    expect(find.text('Auth control'), findsOneWidget);
    expect(find.text('Idle'), findsOneWidget);
    expect(events, [
      'dir:/tmp/aqli-edge',
      'choose',
      'default',
      'cached',
      'refresh',
      'download',
    ]);
  });

  testWidgets('blocks common remote download actions while downloading', (
    tester,
  ) async {
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: _remoteDownloadControls(
          downloading: true,
          downloadProgress: 0.25,
          downloadStatus: 'Downloading model',
          onDownloadModel: () => events.add('download'),
        ),
      ),
    );

    final downloadButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Downloading'),
    );

    expect(downloadButton.onPressed, isNull);
    expect(tooltipMessages(), contains('model download is still running'));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(events, isEmpty);
  });
}

Widget _remoteDownloadControls({
  bool pickingDownloadDirectory = false,
  bool downloading = false,
  double? downloadProgress,
  String downloadStatus = 'Idle',
  ValueChanged<String>? onDownloadDirectoryChanged,
  VoidCallback? onChooseDownloadDirectory,
  VoidCallback? onUseDefaultDownloadDirectory,
  VoidCallback? onUseCachedModel,
  VoidCallback? onRefreshCache,
  VoidCallback? onDownloadModel,
  Widget? authControl = const Text('Auth control'),
}) {
  return RemoteDownloadControls(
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
    authControl: authControl,
  );
}
