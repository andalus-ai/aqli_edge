import 'package:flutter/material.dart';

import '../models/example_models.dart';
import 'hugging_face_model_controls.dart';
import 'kaggle_model_controls.dart';
import 'local_model_controls.dart';

class ModelAcquisitionControls extends StatelessWidget {
  const ModelAcquisitionControls({
    required this.modelSource,
    required this.hfRepositoryController,
    required this.kaggleHandleController,
    required this.kaggleFilePathController,
    required this.kaggleCredentialsController,
    required this.downloadDirectoryController,
    required this.hfTokenController,
    required this.pickingModel,
    required this.pickingModelDirectory,
    required this.pickingTokenizer,
    required this.pickingDownloadDirectory,
    required this.importingLocalModel,
    required this.downloading,
    required this.hasModelPath,
    required this.downloadProgress,
    required this.localImportStatus,
    required this.tokenizerImportStatus,
    required this.downloadStatus,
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
    super.key,
  });

  final ModelSource modelSource;
  final TextEditingController hfRepositoryController;
  final TextEditingController kaggleHandleController;
  final TextEditingController kaggleFilePathController;
  final TextEditingController kaggleCredentialsController;
  final TextEditingController downloadDirectoryController;
  final TextEditingController hfTokenController;
  final bool pickingModel;
  final bool pickingModelDirectory;
  final bool pickingTokenizer;
  final bool pickingDownloadDirectory;
  final bool importingLocalModel;
  final bool downloading;
  final bool hasModelPath;
  final double? downloadProgress;
  final String localImportStatus;
  final String tokenizerImportStatus;
  final String downloadStatus;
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

  @override
  Widget build(BuildContext context) {
    return switch (modelSource) {
      ModelSource.local => LocalModelControls(
        pickingModel: pickingModel,
        pickingModelDirectory: pickingModelDirectory,
        pickingTokenizer: pickingTokenizer,
        importingLocalModel: importingLocalModel,
        hasModelPath: hasModelPath,
        localImportStatus: localImportStatus,
        tokenizerImportStatus: tokenizerImportStatus,
        onChooseLocalModel: onChooseLocalModel,
        onChooseLocalModelDirectory: onChooseLocalModelDirectory,
        onChooseTokenizer: onChooseTokenizer,
      ),
      ModelSource.huggingFace => HuggingFaceModelControls(
        hfRepositoryController: hfRepositoryController,
        downloadDirectoryController: downloadDirectoryController,
        hfTokenController: hfTokenController,
        pickingDownloadDirectory: pickingDownloadDirectory,
        downloading: downloading,
        downloadProgress: downloadProgress,
        downloadStatus: downloadStatus,
        onRepositoryChanged: onRepositoryChanged,
        onResetRepository: onResetRepository,
        onDownloadDirectoryChanged: onDownloadDirectoryChanged,
        onChooseDownloadDirectory: onChooseDownloadDirectory,
        onUseDefaultDownloadDirectory: onUseDefaultDownloadDirectory,
        onUseCachedModel: onUseCachedModel,
        onRefreshCache: onRefreshCache,
        onDownloadModel: onDownloadModel,
      ),
      ModelSource.kaggle => KaggleModelControls(
        kaggleHandleController: kaggleHandleController,
        kaggleFilePathController: kaggleFilePathController,
        kaggleCredentialsController: kaggleCredentialsController,
        downloadDirectoryController: downloadDirectoryController,
        pickingDownloadDirectory: pickingDownloadDirectory,
        downloading: downloading,
        downloadProgress: downloadProgress,
        downloadStatus: downloadStatus,
        onHandleChanged: onKaggleHandleChanged,
        onResetHandle: onResetKaggleHandle,
        onDownloadDirectoryChanged: onDownloadDirectoryChanged,
        onChooseDownloadDirectory: onChooseDownloadDirectory,
        onUseDefaultDownloadDirectory: onUseDefaultDownloadDirectory,
        onUseCachedModel: onUseCachedModel,
        onRefreshCache: onRefreshCache,
        onDownloadModel: onDownloadModel,
      ),
    };
  }
}
