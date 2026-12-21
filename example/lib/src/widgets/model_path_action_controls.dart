import 'package:flutter/material.dart';

import '../services/model_paths.dart';
import 'guarded_action_button.dart';
import 'stacked_controls.dart';

class ModelPathActionControls extends StatelessWidget {
  const ModelPathActionControls({
    required this.modelPathController,
    required this.lifecycleBusyReason,
    required this.hasModelPath,
    required this.modelPathInAppSandbox,
    required this.hasPendingModelPathChange,
    required this.hasPendingModelPathClear,
    required this.probingModel,
    required this.warmingModel,
    required this.canReleaseWarmModel,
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
  final String? lifecycleBusyReason;
  final bool hasModelPath;
  final bool modelPathInAppSandbox;
  final bool hasPendingModelPathChange;
  final bool hasPendingModelPathClear;
  final bool probingModel;
  final bool warmingModel;
  final bool canReleaseWarmModel;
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
    final lifecycleBusy = lifecycleBusyReason != null;
    final applyModelPathLabel = hasPendingModelPathClear
        ? 'Apply clear'
        : 'Apply model path';
    final applyModelPathTooltip = hasPendingModelPathClear
        ? 'Apply model path clear'
        : 'Apply model path';
    final pendingModelPathTooltip = hasPendingModelPathChange
        ? 'Apply model path changes first'
        : null;

    return StackedControls(
      children: [
        TextField(
          controller: modelPathController,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Model path',
          ),
          onChanged: onModelPathChanged,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            GuardedActionButton.outlined(
              tooltip: !hasModelPath
                  ? 'No model path selected'
                  : hasPendingModelPathClear
                  ? modelPathClearPendingMessage
                  : 'Copy model path',
              onPressed: hasModelPath && !hasPendingModelPathClear
                  ? onCopyModelPath
                  : null,
              icon: Icons.content_copy,
              label: 'Copy model path',
            ),
            GuardedActionButton.outlined(
              tooltip: 'Paste model path from clipboard',
              onPressed: onPasteModelPath,
              icon: Icons.content_paste,
              label: 'Paste model path',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  (!hasModelPath
                      ? 'No model path selected'
                      : hasPendingModelPathClear
                      ? modelPathClearPendingMessage
                      : modelPathInAppSandbox
                      ? sandboxImportAlreadyReadyMessage
                      : 'Import model into app sandbox'),
              onPressed:
                  hasModelPath &&
                      !hasPendingModelPathClear &&
                      !modelPathInAppSandbox &&
                      !lifecycleBusy
                  ? onImportModelToSandbox
                  : null,
              icon: Icons.upload_file,
              label: 'Import sandbox',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  (hasPendingModelPathChange
                      ? applyModelPathTooltip
                      : modelPathAlreadyAppliedMessage),
              onPressed: hasPendingModelPathChange && !lifecycleBusy
                  ? onApplyModelPath
                  : null,
              icon: Icons.check,
              label: applyModelPathLabel,
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  pendingModelPathTooltip ??
                  (hasModelPath
                      ? 'Check model readiness'
                      : 'No model path selected'),
              onPressed:
                  hasModelPath && !hasPendingModelPathChange && !lifecycleBusy
                  ? onProbeModel
                  : null,
              icon: Icons.health_and_safety,
              label: probingModel ? 'Checking model' : 'Check model',
            ),
            GuardedActionButton.outlined(
              tooltip:
                  lifecycleBusyReason ??
                  pendingModelPathTooltip ??
                  (hasModelPath
                      ? 'Warm native model cache'
                      : 'No model path selected'),
              onPressed:
                  hasModelPath && !hasPendingModelPathChange && !lifecycleBusy
                  ? onWarmModel
                  : null,
              icon: Icons.local_fire_department,
              label: warmingModel ? 'Warming model' : 'Warm model',
            ),
            GuardedActionButton.outlined(
              tooltip: lifecycleBusyReason ?? 'Release native model cache',
              onPressed: canReleaseWarmModel && !lifecycleBusy
                  ? onReleaseWarmModel
                  : null,
              icon: Icons.power_settings_new,
              label: 'Release warm model',
            ),
            GuardedActionButton.outlined(
              tooltip: !hasModelPath
                  ? 'No model path selected'
                  : hasPendingModelPathClear
                  ? modelPathClearPendingMessage
                  : 'Clear model path',
              onPressed: hasModelPath && !hasPendingModelPathClear
                  ? onClearModelPath
                  : null,
              icon: Icons.clear,
              label: 'Clear model path',
            ),
          ],
        ),
      ],
    );
  }
}
