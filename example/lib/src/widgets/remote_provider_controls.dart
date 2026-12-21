import 'package:flutter/material.dart';

import 'remote_download_controls.dart';
import 'remote_source_header_controls.dart';
import 'stacked_controls.dart';

class RemoteProviderControls extends StatelessWidget {
  const RemoteProviderControls({
    required this.sourceController,
    required this.sourceLabel,
    required this.resetLabel,
    required this.onSourceChanged,
    required this.onResetSource,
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
    this.resetTooltip,
    this.extraControls = const [],
    this.authControl,
    super.key,
  });

  final TextEditingController sourceController;
  final String sourceLabel;
  final String resetLabel;
  final ValueChanged<String> onSourceChanged;
  final VoidCallback onResetSource;
  final String? resetTooltip;
  final List<Widget> extraControls;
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
    return StackedControls(
      children: [
        RemoteSourceHeaderControls(
          sourceController: sourceController,
          sourceLabel: sourceLabel,
          resetLabel: resetLabel,
          resetTooltip: resetTooltip,
          onSourceChanged: onSourceChanged,
          onResetSource: onResetSource,
        ),
        ...extraControls,
        RemoteDownloadControls(
          downloadDirectoryController: downloadDirectoryController,
          pickingDownloadDirectory: pickingDownloadDirectory,
          downloading: downloading,
          downloadProgress: downloadProgress,
          downloadStatus: downloadStatus,
          onDownloadDirectoryChanged: onDownloadDirectoryChanged,
          onChooseDownloadDirectory: onChooseDownloadDirectory,
          onUseDefaultDownloadDirectory: onUseDefaultDownloadDirectory,
          onUseCachedModel: onUseCachedModel,
          onRefreshCache: onRefreshCache,
          onDownloadModel: onDownloadModel,
          authControl: authControl,
        ),
      ],
    );
  }
}
