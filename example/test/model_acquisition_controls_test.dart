import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/widgets/model_acquisition_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('shows local model acquisition actions', (tester) async {
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: _controls(
          modelSource: ModelSource.local,
          hasModelPath: true,
          onChooseLocalModel: () => events.add('file'),
          onChooseLocalModelDirectory: () => events.add('folder'),
          onChooseTokenizer: () => events.add('tokenizer'),
        ),
      ),
    );

    expect(find.text('Choose local model file'), findsOneWidget);
    expect(find.text('Choose existing model folder'), findsOneWidget);
    expect(find.text('Import tokenizer.json (optional)'), findsOneWidget);
    expect(find.text('Local import'), findsOneWidget);
    expect(find.text('Tokenizer'), findsOneWidget);

    await tester.tap(find.text('Choose local model file'));
    await tester.tap(find.text('Choose existing model folder'));
    await tester.tap(find.text('Import tokenizer.json (optional)'));

    expect(events, ['file', 'folder', 'tokenizer']);
  });

  testWidgets('shows Hugging Face acquisition controls', (tester) async {
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: _controls(
          modelSource: ModelSource.huggingFace,
          onRepositoryChanged: (value) => events.add('repo:$value'),
          onResetRepository: () => events.add('reset-repo'),
          onUseCachedModel: () => events.add('cached'),
        ),
      ),
    );

    expect(find.text('Hugging Face repository'), findsOneWidget);
    expect(find.text('Hugging Face token'), findsOneWidget);
    expect(find.text('Kaggle model'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Hugging Face repository'),
      'litert-community/model',
    );
    await tester.tap(find.text('Reset repository'));
    await tester.tap(find.text('Use cached model'));

    expect(events, ['repo:litert-community/model', 'reset-repo', 'cached']);
  });

  testWidgets('shows Kaggle acquisition controls', (tester) async {
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: _controls(
          modelSource: ModelSource.kaggle,
          onKaggleHandleChanged: (value) => events.add('handle:$value'),
          onResetKaggleHandle: () => events.add('reset-kaggle'),
          onDownloadModel: () => events.add('download'),
        ),
      ),
    );

    expect(find.text('Kaggle model'), findsOneWidget);
    expect(find.text('Kaggle file path (optional)'), findsOneWidget);
    expect(find.text('Kaggle credentials'), findsOneWidget);
    expect(find.text('Hugging Face repository'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Kaggle model'),
      'google/gemma',
    );
    await tester.tap(find.text('Reset Kaggle model'));
    await tester.tap(find.text('Download model'));

    expect(events, ['handle:google/gemma', 'reset-kaggle', 'download']);
  });
}

Widget _controls({
  required ModelSource modelSource,
  bool pickingModel = false,
  bool pickingModelDirectory = false,
  bool pickingTokenizer = false,
  bool pickingDownloadDirectory = false,
  bool importingLocalModel = false,
  bool downloading = false,
  bool hasModelPath = false,
  double? downloadProgress,
  String localImportStatus = 'Idle',
  String tokenizerImportStatus = 'Idle',
  String downloadStatus = 'Idle',
  VoidCallback? onChooseLocalModel,
  VoidCallback? onChooseLocalModelDirectory,
  VoidCallback? onChooseTokenizer,
  ValueChanged<String>? onRepositoryChanged,
  VoidCallback? onResetRepository,
  ValueChanged<String>? onKaggleHandleChanged,
  VoidCallback? onResetKaggleHandle,
  ValueChanged<String>? onDownloadDirectoryChanged,
  VoidCallback? onChooseDownloadDirectory,
  VoidCallback? onUseDefaultDownloadDirectory,
  VoidCallback? onUseCachedModel,
  VoidCallback? onRefreshCache,
  VoidCallback? onDownloadModel,
}) {
  return ModelAcquisitionControls(
    modelSource: modelSource,
    hfRepositoryController: testTextController(text: 'owner/repo'),
    kaggleHandleController: testTextController(text: 'owner/model'),
    kaggleFilePathController: testTextController(),
    kaggleCredentialsController: testTextController(),
    downloadDirectoryController: testTextController(),
    hfTokenController: testTextController(),
    pickingModel: pickingModel,
    pickingModelDirectory: pickingModelDirectory,
    pickingTokenizer: pickingTokenizer,
    pickingDownloadDirectory: pickingDownloadDirectory,
    importingLocalModel: importingLocalModel,
    downloading: downloading,
    hasModelPath: hasModelPath,
    downloadProgress: downloadProgress,
    localImportStatus: localImportStatus,
    tokenizerImportStatus: tokenizerImportStatus,
    downloadStatus: downloadStatus,
    onChooseLocalModel: onChooseLocalModel ?? noopCallback,
    onChooseLocalModelDirectory: onChooseLocalModelDirectory ?? noopCallback,
    onChooseTokenizer: onChooseTokenizer ?? noopCallback,
    onRepositoryChanged: onRepositoryChanged ?? ignoreString,
    onResetRepository: onResetRepository ?? noopCallback,
    onKaggleHandleChanged: onKaggleHandleChanged ?? ignoreString,
    onResetKaggleHandle: onResetKaggleHandle ?? noopCallback,
    onDownloadDirectoryChanged: onDownloadDirectoryChanged ?? ignoreString,
    onChooseDownloadDirectory: onChooseDownloadDirectory ?? noopCallback,
    onUseDefaultDownloadDirectory:
        onUseDefaultDownloadDirectory ?? noopCallback,
    onUseCachedModel: onUseCachedModel ?? noopCallback,
    onRefreshCache: onRefreshCache ?? noopCallback,
    onDownloadModel: onDownloadModel ?? noopCallback,
  );
}
