import 'package:flutter/material.dart';

import '../runtime/action_guards.dart';
import 'guarded_action_button.dart';
import 'info_row.dart';
import 'stacked_controls.dart';

class RemoteDownloadControls extends StatelessWidget {
  const RemoteDownloadControls({
    required this.downloadDirectoryController,
    required this.pickingDownloadDirectory,
    required this.downloading,
    required this.downloadProgress,
    required this.downloadStatus,
    required this.onDownloadDirectoryChanged,
    required this.onChooseDownloadDirectory,
    required this.onUseDefaultDownloadDirectory,
    required this.onUseCachedModel,
    required this.onRefreshCache,
    required this.onDownloadModel,
    this.authControl,
    super.key,
  });

  final TextEditingController downloadDirectoryController;
  final bool pickingDownloadDirectory;
  final bool downloading;
  final double? downloadProgress;
  final String downloadStatus;
  final ValueChanged<String> onDownloadDirectoryChanged;
  final VoidCallback onChooseDownloadDirectory;
  final VoidCallback onUseDefaultDownloadDirectory;
  final VoidCallback onUseCachedModel;
  final VoidCallback onRefreshCache;
  final VoidCallback onDownloadModel;
  final Widget? authControl;

  @override
  Widget build(BuildContext context) {
    final downloadBusyReason = remoteDownloadBusyReason(
      downloading: downloading,
      pickingDownloadDirectory: pickingDownloadDirectory,
    );
    final downloadBusy = downloadBusyReason != null;

    return StackedControls(
      children: [
        TextField(
          controller: downloadDirectoryController,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Download directory',
          ),
          onChanged: onDownloadDirectoryChanged,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            GuardedActionButton.outlined(
              tooltip: downloadBusyReason ?? 'Choose download folder',
              onPressed: downloadBusy ? null : onChooseDownloadDirectory,
              icon: Icons.create_new_folder,
              label: pickingDownloadDirectory
                  ? 'Choosing folder'
                  : 'Choose download folder',
            ),
            GuardedActionButton.outlined(
              tooltip: downloadBusyReason ?? 'Use default download folder',
              onPressed: downloadBusy ? null : onUseDefaultDownloadDirectory,
              icon: Icons.home_work,
              label: 'Use default folder',
            ),
            GuardedActionButton.outlined(
              tooltip: downloadBusyReason ?? 'Use cached model',
              onPressed: downloadBusy ? null : onUseCachedModel,
              icon: Icons.restore,
              label: 'Use cached model',
            ),
            GuardedActionButton.outlined(
              tooltip: downloadBusyReason ?? 'Refresh cache',
              onPressed: downloadBusy ? null : onRefreshCache,
              icon: Icons.sync,
              label: 'Refresh cache',
            ),
          ],
        ),
        ?authControl,
        GuardedActionButton.filled(
          tooltip: downloadBusyReason ?? 'Download model',
          onPressed: downloadBusy ? null : onDownloadModel,
          icon: Icons.download,
          label: downloading
              ? 'Downloading'
              : pickingDownloadDirectory
              ? 'Choosing folder'
              : 'Download model',
        ),
        if (downloadProgress != null)
          LinearProgressIndicator(value: downloadProgress),
        InfoRow(label: 'Download', value: downloadStatus),
      ],
    );
  }
}
