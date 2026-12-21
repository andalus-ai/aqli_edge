import 'package:flutter/material.dart';

import 'remote_provider_controls.dart';

class KaggleModelControls extends StatelessWidget {
  const KaggleModelControls({
    required this.kaggleHandleController,
    required this.kaggleFilePathController,
    required this.kaggleCredentialsController,
    required this.downloadDirectoryController,
    required this.pickingDownloadDirectory,
    required this.downloading,
    required this.downloadProgress,
    required this.downloadStatus,
    required this.onHandleChanged,
    required this.onResetHandle,
    required this.onDownloadDirectoryChanged,
    required this.onChooseDownloadDirectory,
    required this.onUseDefaultDownloadDirectory,
    required this.onUseCachedModel,
    required this.onRefreshCache,
    required this.onDownloadModel,
    super.key,
  });

  final TextEditingController kaggleHandleController;
  final TextEditingController kaggleFilePathController;
  final TextEditingController kaggleCredentialsController;
  final TextEditingController downloadDirectoryController;
  final bool pickingDownloadDirectory;
  final bool downloading;
  final double? downloadProgress;
  final String downloadStatus;
  final ValueChanged<String> onHandleChanged;
  final VoidCallback onResetHandle;
  final ValueChanged<String> onDownloadDirectoryChanged;
  final VoidCallback onChooseDownloadDirectory;
  final VoidCallback onUseDefaultDownloadDirectory;
  final VoidCallback onUseCachedModel;
  final VoidCallback onRefreshCache;
  final VoidCallback onDownloadModel;

  @override
  Widget build(BuildContext context) {
    return RemoteProviderControls(
      sourceController: kaggleHandleController,
      sourceLabel: 'Kaggle model',
      resetLabel: 'Reset Kaggle model',
      onSourceChanged: onHandleChanged,
      onResetSource: onResetHandle,
      extraControls: [
        TextField(
          controller: kaggleFilePathController,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Kaggle file path (optional)',
          ),
        ),
      ],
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
      authControl: TextField(
        controller: kaggleCredentialsController,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          labelText: 'Kaggle credentials',
        ),
      ),
    );
  }
}
