import 'package:flutter/material.dart';

import '../services/vision_image_files.dart';
import 'generated_tokens_control.dart';
import 'media_path_controls.dart';
import 'stacked_controls.dart';

class VisionModeControls extends StatelessWidget {
  const VisionModeControls({
    required this.imagePathController,
    required this.imagePathState,
    required this.pickingImage,
    required this.cleaningImageImports,
    required this.canCleanImageImports,
    required this.maxGeneratedTokens,
    required this.onPickImage,
    required this.onClearImage,
    required this.onMaxGeneratedTokensChanged,
    required this.onMaxGeneratedTokensChangeEnd,
    this.imageImportCacheStatus,
    this.imageImportCleanupTooltip,
    this.onCleanImageImports,
    super.key,
  });

  final TextEditingController imagePathController;
  final VisionImagePathState imagePathState;
  final bool pickingImage;
  final bool cleaningImageImports;
  final bool canCleanImageImports;
  final int maxGeneratedTokens;
  final String? imageImportCacheStatus;
  final String? imageImportCleanupTooltip;
  final VoidCallback onPickImage;
  final VoidCallback onClearImage;
  final VoidCallback? onCleanImageImports;
  final ValueChanged<int> onMaxGeneratedTokensChanged;
  final ValueChanged<int> onMaxGeneratedTokensChangeEnd;

  @override
  Widget build(BuildContext context) {
    return StackedControls(
      children: [
        MediaPathControls(
          controller: imagePathController,
          ready: imagePathState.ready,
          status: imagePathState.status,
          cacheStatus: imageImportCacheStatus,
          unsupportedText: _supportedVisionImageText,
          labelText: 'Image file',
          chooseTooltip: 'Choose image file',
          clearTooltip: 'Clear image file',
          cleanTooltip:
              imageImportCleanupTooltip ?? 'Clean old Vision image imports',
          chooseIcon: pickingImage ? Icons.hourglass_top : Icons.image,
          cleaningImports: cleaningImageImports,
          onPick: pickingImage ? null : onPickImage,
          onCleanImports:
              pickingImage || cleaningImageImports || !canCleanImageImports
              ? null
              : onCleanImageImports,
          onClear: imagePathController.text.trim().isEmpty
              ? null
              : onClearImage,
        ),
        GeneratedTokensControl(
          maxGeneratedTokens: maxGeneratedTokens,
          onMaxGeneratedTokensChanged: onMaxGeneratedTokensChanged,
          onMaxGeneratedTokensChangeEnd: onMaxGeneratedTokensChangeEnd,
        ),
      ],
    );
  }
}

final String _supportedVisionImageText =
    'Supported: ${supportedVisionImageExtensions.map((item) => item.toUpperCase()).join(', ')}';
