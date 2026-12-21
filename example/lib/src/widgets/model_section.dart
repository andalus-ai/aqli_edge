import 'package:flutter/material.dart';
import 'package:aqli_edge/aqli_edge.dart';

import '../models/example_models.dart';
import '../services/model_library.dart';
import 'example_section.dart';
import 'model_action_controls.dart';
import 'model_acquisition_controls.dart';
import 'model_source_controls.dart';
import 'model_status_panel.dart';

/// Coordinates model source, acquisition, status, and action controls.
class ModelSection extends StatelessWidget {
  const ModelSection({
    required this.modelSource,
    required this.selectedFormat,
    required this.hfRepositoryController,
    required this.kaggleHandleController,
    required this.kaggleFilePathController,
    required this.kaggleCredentialsController,
    required this.downloadDirectoryController,
    required this.hfTokenController,
    required this.modelPathController,
    required this.pickingModel,
    required this.pickingModelDirectory,
    required this.pickingTokenizer,
    required this.pickingDownloadDirectory,
    required this.importingLocalModel,
    required this.downloading,
    required this.probingModel,
    required this.warmingModel,
    required this.hasSavedModel,
    required this.latestSavedModelLabel,
    required this.savedModelEntries,
    required this.selectedSavedModelEntry,
    required this.downloadProgress,
    required this.localImportStatus,
    required this.tokenizerImportStatus,
    required this.downloadStatus,
    required this.remoteCacheStatus,
    required this.modelLibraryStatus,
    this.currentModelLibraryCompatibility,
    required this.modelLabel,
    this.edgeModelDirectoryStatus = 'Not configured',
    this.edgeModelDirectoryScanStatus = 'Not configured',
    this.edgeModelDirectoryScanDetails,
    this.edgeModelDirectoryScannedAt,
    required this.modelLifecycleSummary,
    required this.modelPathReadiness,
    required this.runTargetSummary,
    required this.runPreflightSummary,
    required this.localModelImportDetails,
    this.localImportCacheStatus,
    required this.hasModelPath,
    required this.hasCurrentModelPath,
    required this.modelPathInAppSandbox,
    required this.hasPendingModelPathChange,
    required this.hasPendingModelPathClear,
    required this.nativeFormatReadiness,
    required this.nativeFormatNextStep,
    required this.modelProbeSummary,
    required this.warmModelStatus,
    this.directFfiCacheStatus,
    required this.showAdapterDiagnostics,
    required this.adapterSummary,
    required this.modelSegmentSummary,
    required this.decodePlanSummary,
    required this.adapterChecksSummary,
    required this.adapterNextStep,
    required this.canReleaseWarmModel,
    required this.onCopyModelDiagnostics,
    required this.onUseLatestSavedModel,
    required this.onUseSavedModel,
    required this.onForgetCurrentSavedModel,
    required this.onCleanMissingSavedModels,
    this.onChooseEdgeModelDirectory,
    this.onResetEdgeModelDirectory,
    this.onSyncEdgeModelDirectory,
    this.onCleanLocalModelImports,
    this.edgeModelDirectoryConfigured = false,
    this.edgeModelDirectoryResetAvailable = false,
    this.pickingEdgeModelDirectory = false,
    this.syncingEdgeModelDirectory = false,
    this.canCleanLocalModelImports = true,
    this.edgeModelDirectoryTooltip,
    this.localModelImportCleanupTooltip,
    required this.onModelSourceChanged,
    required this.onFormatChanged,
    required this.onChooseLocalModel,
    required this.onChooseLocalModelDirectory,
    required this.onChooseTokenizer,
    required this.onRepositoryChanged,
    required this.onResetRepository,
    required this.onKaggleHandleChanged,
    required this.onResetKaggleHandle,
    required this.onDownloadDirectoryChanged,
    required this.onChooseDownloadDirectory,
    required this.onUseDefaultDownloadDirectory,
    required this.onUseCachedModel,
    required this.onRefreshCache,
    required this.onDownloadModel,
    required this.onModelPathChanged,
    required this.onCopyModelPath,
    required this.onPasteModelPath,
    required this.onImportModelToSandbox,
    required this.onApplyModelPath,
    required this.onProbeModel,
    required this.onWarmModel,
    required this.onReleaseWarmModel,
    required this.onClearModelPath,
    super.key,
  });

  final ModelSource modelSource;
  final AqliEdgeModelFormat selectedFormat;
  final TextEditingController hfRepositoryController;
  final TextEditingController kaggleHandleController;
  final TextEditingController kaggleFilePathController;
  final TextEditingController kaggleCredentialsController;
  final TextEditingController downloadDirectoryController;
  final TextEditingController hfTokenController;
  final TextEditingController modelPathController;
  final bool pickingModel;
  final bool pickingModelDirectory;
  final bool pickingTokenizer;
  final bool pickingDownloadDirectory;
  final bool importingLocalModel;
  final bool downloading;
  final bool probingModel;
  final bool warmingModel;
  final bool hasSavedModel;
  final String? latestSavedModelLabel;
  final List<ModelLibraryEntry> savedModelEntries;
  final ModelLibraryEntry? selectedSavedModelEntry;
  final double? downloadProgress;
  final String localImportStatus;
  final String tokenizerImportStatus;
  final String downloadStatus;
  final String remoteCacheStatus;
  final String modelLibraryStatus;
  final String? currentModelLibraryCompatibility;
  final String edgeModelDirectoryStatus;
  final String edgeModelDirectoryScanStatus;
  final String? edgeModelDirectoryScanDetails;
  final String? edgeModelDirectoryScannedAt;
  final String? modelLabel;
  final String modelLifecycleSummary;
  final String modelPathReadiness;
  final String runTargetSummary;
  final String runPreflightSummary;
  final String? localModelImportDetails;
  final String? localImportCacheStatus;
  final bool hasModelPath;
  final bool hasCurrentModelPath;
  final bool modelPathInAppSandbox;
  final bool hasPendingModelPathChange;
  final bool hasPendingModelPathClear;
  final String nativeFormatReadiness;
  final String nativeFormatNextStep;
  final String modelProbeSummary;
  final String warmModelStatus;
  final String? directFfiCacheStatus;
  final bool showAdapterDiagnostics;
  final String adapterSummary;
  final String modelSegmentSummary;
  final String decodePlanSummary;
  final String adapterChecksSummary;
  final String adapterNextStep;
  final bool canReleaseWarmModel;
  final VoidCallback onCopyModelDiagnostics;
  final VoidCallback onUseLatestSavedModel;
  final ValueChanged<ModelLibraryEntry> onUseSavedModel;
  final VoidCallback onForgetCurrentSavedModel;
  final VoidCallback onCleanMissingSavedModels;
  final VoidCallback? onChooseEdgeModelDirectory;
  final VoidCallback? onResetEdgeModelDirectory;
  final VoidCallback? onSyncEdgeModelDirectory;
  final VoidCallback? onCleanLocalModelImports;
  final bool edgeModelDirectoryConfigured;
  final bool edgeModelDirectoryResetAvailable;
  final bool pickingEdgeModelDirectory;
  final bool syncingEdgeModelDirectory;
  final bool canCleanLocalModelImports;
  final String? edgeModelDirectoryTooltip;
  final String? localModelImportCleanupTooltip;
  final ValueChanged<ModelSource> onModelSourceChanged;
  final ValueChanged<AqliEdgeModelFormat> onFormatChanged;
  final VoidCallback onChooseLocalModel;
  final VoidCallback onChooseLocalModelDirectory;
  final VoidCallback onChooseTokenizer;
  final ValueChanged<String> onRepositoryChanged;
  final VoidCallback onResetRepository;
  final ValueChanged<String> onKaggleHandleChanged;
  final VoidCallback onResetKaggleHandle;
  final ValueChanged<String> onDownloadDirectoryChanged;
  final VoidCallback onChooseDownloadDirectory;
  final VoidCallback onUseDefaultDownloadDirectory;
  final VoidCallback onUseCachedModel;
  final VoidCallback onRefreshCache;
  final VoidCallback onDownloadModel;
  final ValueChanged<String> onModelPathChanged;
  final VoidCallback onCopyModelPath;
  final VoidCallback onPasteModelPath;
  final VoidCallback onImportModelToSandbox;
  final VoidCallback onApplyModelPath;
  final VoidCallback onProbeModel;
  final VoidCallback onWarmModel;
  final VoidCallback onReleaseWarmModel;
  final VoidCallback onClearModelPath;

  @override
  Widget build(BuildContext context) {
    return ExampleSection(
      title: 'Model',
      actions: [
        IconButton(
          tooltip: 'Copy redacted model diagnostics',
          onPressed: onCopyModelDiagnostics,
          icon: const Icon(Icons.analytics_outlined),
        ),
      ],
      children: [
        ModelSourceControls(
          modelSource: modelSource,
          selectedFormat: selectedFormat,
          onModelSourceChanged: onModelSourceChanged,
          onFormatChanged: onFormatChanged,
        ),
        ModelAcquisitionControls(
          modelSource: modelSource,
          hfRepositoryController: hfRepositoryController,
          kaggleHandleController: kaggleHandleController,
          kaggleFilePathController: kaggleFilePathController,
          kaggleCredentialsController: kaggleCredentialsController,
          downloadDirectoryController: downloadDirectoryController,
          hfTokenController: hfTokenController,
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
          onChooseLocalModel: onChooseLocalModel,
          onChooseLocalModelDirectory: onChooseLocalModelDirectory,
          onChooseTokenizer: onChooseTokenizer,
          onRepositoryChanged: onRepositoryChanged,
          onResetRepository: onResetRepository,
          onKaggleHandleChanged: onKaggleHandleChanged,
          onResetKaggleHandle: onResetKaggleHandle,
          onDownloadDirectoryChanged: onDownloadDirectoryChanged,
          onChooseDownloadDirectory: onChooseDownloadDirectory,
          onUseDefaultDownloadDirectory: onUseDefaultDownloadDirectory,
          onUseCachedModel: onUseCachedModel,
          onRefreshCache: onRefreshCache,
          onDownloadModel: onDownloadModel,
        ),
        ModelStatusPanel(
          modelSource: modelSource,
          modelLabel: modelLabel,
          modelLifecycleSummary: modelLifecycleSummary,
          modelPathReadiness: modelPathReadiness,
          runTargetSummary: runTargetSummary,
          runPreflightSummary: runPreflightSummary,
          localModelImportDetails: localModelImportDetails,
          localImportCacheStatus: localImportCacheStatus,
          modelLibraryStatus: modelLibraryStatus,
          currentModelLibraryStatus: modelLibraryCurrentStatus(
            hasModelPath: hasCurrentModelPath,
            selectedEntry: selectedSavedModelEntry,
          ),
          currentModelLibraryCompatibility: currentModelLibraryCompatibility,
          edgeModelDirectoryStatus: edgeModelDirectoryStatus,
          edgeModelDirectoryScanStatus: edgeModelDirectoryScanStatus,
          edgeModelDirectoryScanDetails: edgeModelDirectoryScanDetails,
          edgeModelDirectoryScannedAt: edgeModelDirectoryScannedAt,
          remoteCacheStatus: remoteCacheStatus,
          tokenizerImportStatus: tokenizerImportStatus,
          nativeFormatReadiness: nativeFormatReadiness,
          nativeFormatNextStep: nativeFormatNextStep,
          probingModel: probingModel,
          modelProbeSummary: modelProbeSummary,
          warmingModel: warmingModel,
          warmModelStatus: warmModelStatus,
          directFfiCacheStatus: directFfiCacheStatus,
          showAdapterDiagnostics: showAdapterDiagnostics,
          adapterSummary: adapterSummary,
          modelSegmentSummary: modelSegmentSummary,
          decodePlanSummary: decodePlanSummary,
          adapterChecksSummary: adapterChecksSummary,
          adapterNextStep: adapterNextStep,
        ),
        ModelActionControls(
          modelPathController: modelPathController,
          importingLocalModel: importingLocalModel,
          probingModel: probingModel,
          warmingModel: warmingModel,
          hasSavedModel: hasSavedModel,
          latestSavedModelLabel: latestSavedModelLabel,
          savedModelEntries: savedModelEntries,
          selectedSavedModelEntry: selectedSavedModelEntry,
          hasModelPath: hasModelPath,
          hasCurrentModelPath: hasCurrentModelPath,
          modelPathInAppSandbox: modelPathInAppSandbox,
          hasPendingModelPathChange: hasPendingModelPathChange,
          hasPendingModelPathClear: hasPendingModelPathClear,
          canReleaseWarmModel: canReleaseWarmModel,
          onUseLatestSavedModel: onUseLatestSavedModel,
          onUseSavedModel: onUseSavedModel,
          onForgetCurrentSavedModel: onForgetCurrentSavedModel,
          onCleanMissingSavedModels: onCleanMissingSavedModels,
          onChooseEdgeModelDirectory: onChooseEdgeModelDirectory,
          onResetEdgeModelDirectory: onResetEdgeModelDirectory,
          onSyncEdgeModelDirectory: onSyncEdgeModelDirectory,
          onCleanLocalModelImports: onCleanLocalModelImports,
          edgeModelDirectoryConfigured: edgeModelDirectoryConfigured,
          edgeModelDirectoryResetAvailable: edgeModelDirectoryResetAvailable,
          pickingEdgeModelDirectory: pickingEdgeModelDirectory,
          syncingEdgeModelDirectory: syncingEdgeModelDirectory,
          canCleanLocalModelImports: canCleanLocalModelImports,
          edgeModelDirectoryTooltip: edgeModelDirectoryTooltip,
          localModelImportCleanupTooltip: localModelImportCleanupTooltip,
          onModelPathChanged: onModelPathChanged,
          onCopyModelPath: onCopyModelPath,
          onPasteModelPath: onPasteModelPath,
          onImportModelToSandbox: onImportModelToSandbox,
          onApplyModelPath: onApplyModelPath,
          onProbeModel: onProbeModel,
          onWarmModel: onWarmModel,
          onReleaseWarmModel: onReleaseWarmModel,
          onClearModelPath: onClearModelPath,
        ),
      ],
    );
  }
}
