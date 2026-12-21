import 'package:flutter/material.dart';

import '../runtime/action_guards.dart';
import '../services/model_library.dart';
import 'model_path_action_controls.dart';
import 'saved_model_controls.dart';
import 'stacked_controls.dart';

class ModelActionControls extends StatelessWidget {
  const ModelActionControls({
    required this.modelPathController,
    required this.importingLocalModel,
    required this.probingModel,
    required this.warmingModel,
    required this.hasSavedModel,
    required this.latestSavedModelLabel,
    required this.savedModelEntries,
    required this.selectedSavedModelEntry,
    required this.hasModelPath,
    required this.hasCurrentModelPath,
    required this.modelPathInAppSandbox,
    required this.hasPendingModelPathChange,
    required this.hasPendingModelPathClear,
    required this.canReleaseWarmModel,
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

  final TextEditingController modelPathController;
  final bool importingLocalModel;
  final bool probingModel;
  final bool warmingModel;
  final bool hasSavedModel;
  final String? latestSavedModelLabel;
  final List<ModelLibraryEntry> savedModelEntries;
  final ModelLibraryEntry? selectedSavedModelEntry;
  final bool hasModelPath;
  final bool hasCurrentModelPath;
  final bool modelPathInAppSandbox;
  final bool hasPendingModelPathChange;
  final bool hasPendingModelPathClear;
  final bool canReleaseWarmModel;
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
    final lifecycleBusyReason = modelLifecycleBusyReason(
      importingLocalModel: importingLocalModel,
      probingModel: probingModel,
      warmingModel: warmingModel,
    );

    return StackedControls(
      children: [
        SavedModelControls(
          lifecycleBusyReason: lifecycleBusyReason,
          hasSavedModel: hasSavedModel,
          latestSavedModelLabel: latestSavedModelLabel,
          savedModelEntries: savedModelEntries,
          selectedSavedModelEntry: selectedSavedModelEntry,
          hasCurrentModelPath: hasCurrentModelPath,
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
        ),
        ModelPathActionControls(
          modelPathController: modelPathController,
          lifecycleBusyReason: lifecycleBusyReason,
          hasModelPath: hasModelPath,
          modelPathInAppSandbox: modelPathInAppSandbox,
          hasPendingModelPathChange: hasPendingModelPathChange,
          hasPendingModelPathClear: hasPendingModelPathClear,
          probingModel: probingModel,
          warmingModel: warmingModel,
          canReleaseWarmModel: canReleaseWarmModel,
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
