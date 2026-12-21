import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/hugging_face_model_controls.dart';
import 'package:aqli_edge_example/src/widgets/kaggle_model_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('Hugging Face controls can restore and refresh cached models', (
    tester,
  ) async {
    final events = <String>[];
    await tester.pumpWidget(
      WidgetHarness(
        child: _huggingFaceControls(
          onUseCachedModel: () => events.add('cached'),
          onRefreshCache: () => events.add('refresh'),
        ),
      ),
    );

    await tester.tap(find.text('Use cached model'));
    await tester.pump();
    await tester.tap(find.text('Refresh cache'));
    await tester.pump();

    expect(events, ['cached', 'refresh']);
  });

  testWidgets(
    'Hugging Face controls block download actions while choosing folder',
    (tester) async {
      final events = <String>[];
      await tester.pumpWidget(
        WidgetHarness(
          child: _huggingFaceControls(
            pickingDownloadDirectory: true,
            downloadStatus: 'Choosing folder',
            onUseDefaultDownloadDirectory: () => events.add('default'),
            onUseCachedModel: () => events.add('cached'),
            onRefreshCache: () => events.add('refresh'),
            onDownloadModel: () => events.add('download'),
          ),
        ),
      );

      expect(outlinedButtonEnabled('Choosing folder'), isFalse);
      expect(outlinedButtonEnabled('Use default folder'), isFalse);
      expect(outlinedButtonEnabled('Use cached model'), isFalse);
      expect(outlinedButtonEnabled('Refresh cache'), isFalse);
      expect(filledButtonEnabled('Choosing folder'), isFalse);
      expect(
        tooltipMessages(),
        contains('download directory picker is already open'),
      );

      await tester.tap(find.text('Use default folder'));
      await tester.tap(find.text('Use cached model'));
      await tester.tap(find.text('Refresh cache'));

      expect(events, isEmpty);
    },
  );

  testWidgets('Kaggle controls disable cache actions while downloading', (
    tester,
  ) async {
    final events = <String>[];
    await tester.pumpWidget(
      WidgetHarness(
        child: _kaggleControls(
          downloading: true,
          downloadProgress: 0.5,
          downloadStatus: 'Downloading model.tflite',
          onUseCachedModel: () => events.add('cached'),
          onRefreshCache: () => events.add('refresh'),
        ),
      ),
    );

    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Use cached model'),
    );
    final refresh = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Refresh cache'),
    );

    expect(button.onPressed, isNull);
    expect(refresh.onPressed, isNull);
    expect(outlinedButtonEnabled('Use default folder'), isFalse);
    expect(filledButtonEnabled('Downloading'), isFalse);
    expect(tooltipMessages(), contains('model download is still running'));
    expect(events, isEmpty);
  });
}

Widget _huggingFaceControls({
  bool pickingDownloadDirectory = false,
  bool downloading = false,
  double? downloadProgress,
  String downloadStatus = 'Idle',
  ValueChanged<String>? onRepositoryChanged,
  VoidCallback? onResetRepository,
  ValueChanged<String>? onDownloadDirectoryChanged,
  VoidCallback? onChooseDownloadDirectory,
  VoidCallback? onUseDefaultDownloadDirectory,
  VoidCallback? onUseCachedModel,
  VoidCallback? onRefreshCache,
  VoidCallback? onDownloadModel,
}) {
  return HuggingFaceModelControls(
    hfRepositoryController: testTextController(text: 'owner/model'),
    downloadDirectoryController: testTextController(),
    hfTokenController: testTextController(),
    pickingDownloadDirectory: pickingDownloadDirectory,
    downloading: downloading,
    downloadProgress: downloadProgress,
    downloadStatus: downloadStatus,
    onRepositoryChanged: onRepositoryChanged ?? ignoreString,
    onResetRepository: onResetRepository ?? noopCallback,
    onDownloadDirectoryChanged: onDownloadDirectoryChanged ?? ignoreString,
    onChooseDownloadDirectory: onChooseDownloadDirectory ?? noopCallback,
    onUseDefaultDownloadDirectory:
        onUseDefaultDownloadDirectory ?? noopCallback,
    onUseCachedModel: onUseCachedModel ?? noopCallback,
    onRefreshCache: onRefreshCache ?? noopCallback,
    onDownloadModel: onDownloadModel ?? noopCallback,
  );
}

Widget _kaggleControls({
  bool pickingDownloadDirectory = false,
  bool downloading = false,
  double? downloadProgress,
  String downloadStatus = 'Idle',
  ValueChanged<String>? onHandleChanged,
  VoidCallback? onResetHandle,
  ValueChanged<String>? onDownloadDirectoryChanged,
  VoidCallback? onChooseDownloadDirectory,
  VoidCallback? onUseDefaultDownloadDirectory,
  VoidCallback? onUseCachedModel,
  VoidCallback? onRefreshCache,
  VoidCallback? onDownloadModel,
}) {
  return KaggleModelControls(
    kaggleHandleController: testTextController(
      text: 'google/gemma/tfLite/gemma-2b-it',
    ),
    kaggleFilePathController: testTextController(),
    kaggleCredentialsController: testTextController(),
    downloadDirectoryController: testTextController(),
    pickingDownloadDirectory: pickingDownloadDirectory,
    downloading: downloading,
    downloadProgress: downloadProgress,
    downloadStatus: downloadStatus,
    onHandleChanged: onHandleChanged ?? ignoreString,
    onResetHandle: onResetHandle ?? noopCallback,
    onDownloadDirectoryChanged: onDownloadDirectoryChanged ?? ignoreString,
    onChooseDownloadDirectory: onChooseDownloadDirectory ?? noopCallback,
    onUseDefaultDownloadDirectory:
        onUseDefaultDownloadDirectory ?? noopCallback,
    onUseCachedModel: onUseCachedModel ?? noopCallback,
    onRefreshCache: onRefreshCache ?? noopCallback,
    onDownloadModel: onDownloadModel ?? noopCallback,
  );
}
