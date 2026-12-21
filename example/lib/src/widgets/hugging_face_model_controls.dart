import 'package:flutter/material.dart';

import 'remote_provider_controls.dart';

class HuggingFaceModelControls extends StatelessWidget {
  const HuggingFaceModelControls({
    required this.hfRepositoryController,
    required this.downloadDirectoryController,
    required this.hfTokenController,
    required this.pickingDownloadDirectory,
    required this.downloading,
    required this.downloadProgress,
    required this.downloadStatus,
    required this.onRepositoryChanged,
    required this.onResetRepository,
    required this.onDownloadDirectoryChanged,
    required this.onChooseDownloadDirectory,
    required this.onUseDefaultDownloadDirectory,
    required this.onUseCachedModel,
    required this.onRefreshCache,
    required this.onDownloadModel,
    super.key,
  });

  final TextEditingController hfRepositoryController;
  final TextEditingController downloadDirectoryController;
  final TextEditingController hfTokenController;
  final bool pickingDownloadDirectory;
  final bool downloading;
  final double? downloadProgress;
  final String downloadStatus;
  final ValueChanged<String> onRepositoryChanged;
  final VoidCallback onResetRepository;
  final ValueChanged<String> onDownloadDirectoryChanged;
  final VoidCallback onChooseDownloadDirectory;
  final VoidCallback onUseDefaultDownloadDirectory;
  final VoidCallback onUseCachedModel;
  final VoidCallback onRefreshCache;
  final VoidCallback onDownloadModel;

  @override
  Widget build(BuildContext context) {
    return RemoteProviderControls(
      sourceController: hfRepositoryController,
      sourceLabel: 'Hugging Face repository',
      resetLabel: 'Reset repository',
      resetTooltip: 'Reset Hugging Face repository',
      onSourceChanged: onRepositoryChanged,
      onResetSource: onResetRepository,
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
        controller: hfTokenController,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          labelText: 'Hugging Face token',
        ),
      ),
    );
  }
}
