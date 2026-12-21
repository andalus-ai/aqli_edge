import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/services/model_library.dart';
import 'package:aqli_edge_example/src/widgets/model_section.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('copy model diagnostics action calls callback', (tester) async {
    final controllers = _ModelSectionControllers();
    addTearDown(controllers.dispose);
    var copyCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        scrollable: true,
        child: ModelSection(
          modelSource: ModelSource.local,
          selectedFormat: AqliEdgeModelFormat.litert,
          hfRepositoryController: controllers.hfRepository,
          kaggleHandleController: controllers.kaggleHandle,
          kaggleFilePathController: controllers.kaggleFilePath,
          kaggleCredentialsController: controllers.kaggleCredentials,
          downloadDirectoryController: controllers.downloadDirectory,
          hfTokenController: controllers.hfToken,
          modelPathController: controllers.modelPath,
          pickingModel: false,
          pickingModelDirectory: false,
          pickingTokenizer: false,
          pickingDownloadDirectory: false,
          importingLocalModel: false,
          downloading: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: false,
          latestSavedModelLabel: null,
          savedModelEntries: const <ModelLibraryEntry>[],
          selectedSavedModelEntry: null,
          downloadProgress: null,
          localImportStatus: 'Idle',
          tokenizerImportStatus: 'Idle',
          downloadStatus: 'Idle',
          remoteCacheStatus: 'Not checked',
          modelLibraryStatus: 'No saved models',
          modelLabel: null,
          modelLifecycleSummary:
              'No model: Choose, paste, download, or use a saved model',
          modelPathReadiness: 'No model path selected',
          runTargetSummary: 'Text on litert (native: text)',
          runPreflightSummary:
              'Blocked: Choose, paste, download, or use a saved model',
          localModelImportDetails: null,
          hasModelPath: false,
          hasCurrentModelPath: false,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          nativeFormatReadiness: 'LiteRT supported',
          nativeFormatNextStep: 'Choose a model',
          modelProbeSummary: 'Unchecked',
          warmModelStatus: 'Idle',
          showAdapterDiagnostics: false,
          adapterSummary: 'No adapter diagnostics',
          modelSegmentSummary: 'No segments',
          decodePlanSummary: 'No decode plan',
          adapterChecksSummary: 'No checks',
          adapterNextStep: '',
          canReleaseWarmModel: false,
          onCopyModelDiagnostics: () {
            copyCount += 1;
          },
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onModelSourceChanged: (_) {},
          onFormatChanged: (_) {},
          onChooseLocalModel: () {},
          onChooseLocalModelDirectory: () {},
          onChooseTokenizer: () {},
          onRepositoryChanged: (_) {},
          onResetRepository: () {},
          onKaggleHandleChanged: (_) {},
          onResetKaggleHandle: () {},
          onDownloadDirectoryChanged: (_) {},
          onChooseDownloadDirectory: () {},
          onUseDefaultDownloadDirectory: () {},
          onUseCachedModel: () {},
          onRefreshCache: () {},
          onDownloadModel: () {},
          onModelPathChanged: (_) {},
          onCopyModelPath: () {},
          onPasteModelPath: () {},
          onImportModelToSandbox: () {},
          onApplyModelPath: () {},
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    final copyButton = find.byTooltip('Copy redacted model diagnostics');
    expect(copyButton, findsOneWidget);

    await tester.tap(copyButton);
    await tester.pump();

    expect(copyCount, 1);
  });
}

class _ModelSectionControllers {
  _ModelSectionControllers()
    : hfRepository = TextEditingController(text: 'owner/repo'),
      kaggleHandle = TextEditingController(text: 'owner/model'),
      kaggleFilePath = TextEditingController(),
      kaggleCredentials = TextEditingController(),
      downloadDirectory = TextEditingController(),
      hfToken = TextEditingController(),
      modelPath = TextEditingController();

  final TextEditingController hfRepository;
  final TextEditingController kaggleHandle;
  final TextEditingController kaggleFilePath;
  final TextEditingController kaggleCredentials;
  final TextEditingController downloadDirectory;
  final TextEditingController hfToken;
  final TextEditingController modelPath;

  void dispose() {
    hfRepository.dispose();
    kaggleHandle.dispose();
    kaggleFilePath.dispose();
    kaggleCredentials.dispose();
    downloadDirectory.dispose();
    hfToken.dispose();
    modelPath.dispose();
  }
}
