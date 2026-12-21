import 'package:flutter/material.dart';

import '../services/model_library.dart';
import 'guarded_action_button.dart';
import 'saved_model_menu_item.dart';
import 'stacked_controls.dart';

class SavedModelControls extends StatelessWidget {
  const SavedModelControls({
    required this.lifecycleBusyReason,
    required this.hasSavedModel,
    required this.latestSavedModelLabel,
    required this.savedModelEntries,
    required this.selectedSavedModelEntry,
    required this.hasCurrentModelPath,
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
    super.key,
  });

  final String? lifecycleBusyReason;
  final bool hasSavedModel;
  final String? latestSavedModelLabel;
  final List<ModelLibraryEntry> savedModelEntries;
  final ModelLibraryEntry? selectedSavedModelEntry;
  final bool hasCurrentModelPath;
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

  @override
  Widget build(BuildContext context) {
    final lifecycleBusy = lifecycleBusyReason != null;
    final savedModelAvailable = savedModelEntries.isNotEmpty;
    final savedModelGroups = modelLibraryEntryFormatGroups(savedModelEntries);
    final currentSavedEntry = _matchingSavedEntry();
    final currentSavedModelAvailable = currentSavedEntry != null;
    final forgetSavedTooltip =
        lifecycleBusyReason ??
        (!savedModelAvailable
            ? 'No saved model available'
            : !hasCurrentModelPath
            ? 'No current model selected'
            : currentSavedModelAvailable
            ? 'Forget current saved model: ${currentSavedEntry.label}'
            : 'Current model is not saved');
    final dropdownKey = ValueKey(
      'saved-model-dropdown-${currentSavedEntry?.key ?? 'none'}',
    );

    return StackedControls(
      children: [
        KeyedSubtree(
          key: const Key('saved-model-dropdown'),
          child: DropdownButtonFormField<ModelLibraryEntry>(
            key: dropdownKey,
            isExpanded: true,
            initialValue: currentSavedEntry,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Saved models',
            ),
            hint: Text(
              savedModelAvailable ? 'Choose saved model' : 'No saved models',
            ),
            items: _dropdownItems(savedModelGroups),
            selectedItemBuilder: (context) {
              return _selectedItemWidgets(savedModelGroups);
            },
            onChanged: savedModelAvailable && !lifecycleBusy
                ? (entry) {
                    if (entry != null) {
                      onUseSavedModel(entry);
                    }
                  }
                : null,
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  (hasSavedModel
                      ? 'Use latest saved model: $latestSavedModelLabel'
                      : 'No saved model available'),
              onPressed: hasSavedModel && !lifecycleBusy
                  ? onUseLatestSavedModel
                  : null,
              icon: Icons.bookmark,
              label: 'Use latest saved',
            ),
            GuardedActionButton.outlined(
              tooltip: forgetSavedTooltip,
              onPressed: currentSavedModelAvailable && !lifecycleBusy
                  ? onForgetCurrentSavedModel
                  : null,
              icon: Icons.delete_outline,
              label: 'Forget current saved',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  (savedModelAvailable
                      ? 'Clean missing saved models'
                      : 'No saved model available'),
              onPressed: savedModelAvailable && !lifecycleBusy
                  ? onCleanMissingSavedModels
                  : null,
              icon: Icons.cleaning_services,
              label: 'Clean missing saved',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  (onChooseEdgeModelDirectory == null
                      ? 'Edge directory picker unavailable'
                      : pickingEdgeModelDirectory
                      ? 'Edge directory picker is already open'
                      : 'Choose edge model directory'),
              onPressed:
                  !lifecycleBusy &&
                      !pickingEdgeModelDirectory &&
                      onChooseEdgeModelDirectory != null
                  ? onChooseEdgeModelDirectory
                  : null,
              icon: Icons.folder_open,
              label: 'Choose edge dir',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  (onResetEdgeModelDirectory == null
                      ? 'Edge directory reset unavailable'
                      : !edgeModelDirectoryResetAvailable
                      ? 'No selected edge directory override'
                      : syncingEdgeModelDirectory
                      ? 'Edge directory sync is running'
                      : 'Reset edge directory to AQLI_EDGE_DIR'),
              onPressed:
                  !lifecycleBusy &&
                      edgeModelDirectoryResetAvailable &&
                      !syncingEdgeModelDirectory &&
                      onResetEdgeModelDirectory != null
                  ? onResetEdgeModelDirectory
                  : null,
              icon: Icons.restart_alt,
              label: 'Reset edge dir',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  edgeModelDirectoryTooltip ??
                  (onSyncEdgeModelDirectory == null
                      ? 'Edge directory sync unavailable'
                      : !edgeModelDirectoryConfigured
                      ? 'Set AQLI_EDGE_DIR to scan edge models'
                      : syncingEdgeModelDirectory
                      ? 'AQLI_EDGE_DIR sync is running'
                      : 'Sync saved models from AQLI_EDGE_DIR'),
              onPressed:
                  !lifecycleBusy &&
                      edgeModelDirectoryConfigured &&
                      !syncingEdgeModelDirectory
                  ? onSyncEdgeModelDirectory
                  : null,
              icon: Icons.sync,
              label: 'Sync edge dir',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  localModelImportCleanupTooltip ??
                  (onCleanLocalModelImports == null
                      ? 'Local import cleanup unavailable'
                      : !canCleanLocalModelImports
                      ? 'No orphaned sandbox model imports'
                      : 'Clean orphaned sandbox model imports'),
              onPressed: !lifecycleBusy && canCleanLocalModelImports
                  ? onCleanLocalModelImports
                  : null,
              icon: Icons.folder_delete_outlined,
              label: 'Clean local imports',
            ),
          ],
        ),
      ],
    );
  }

  List<DropdownMenuItem<ModelLibraryEntry>> _dropdownItems(
    List<ModelLibraryEntryFormatGroup> groups,
  ) {
    return [
      for (final group in groups) ...[
        DropdownMenuItem<ModelLibraryEntry>(
          enabled: false,
          child: SavedModelMenuGroupHeader(label: group.label),
        ),
        for (final entry in group.entries)
          DropdownMenuItem<ModelLibraryEntry>(
            value: entry,
            child: SavedModelMenuItem(entry: entry),
          ),
      ],
    ];
  }

  List<Widget> _selectedItemWidgets(List<ModelLibraryEntryFormatGroup> groups) {
    return [
      for (final group in groups) ...[
        const SizedBox.shrink(),
        for (final entry in group.entries)
          Text(
            modelLibraryEntryMenuLabel(entry),
            overflow: TextOverflow.ellipsis,
          ),
      ],
    ];
  }

  ModelLibraryEntry? _matchingSavedEntry() {
    final selected = selectedSavedModelEntry;
    if (selected == null) {
      return null;
    }
    for (final entry in savedModelEntries) {
      if (entry.key == selected.key) {
        return entry;
      }
    }
    return null;
  }
}
