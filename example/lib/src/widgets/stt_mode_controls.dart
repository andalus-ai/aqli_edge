import 'package:flutter/material.dart';

import '../services/stt_audio_files.dart';
import 'media_path_controls.dart';

class SttModeControls extends StatelessWidget {
  const SttModeControls({
    required this.audioPathController,
    required this.audioPathState,
    required this.pickingAudio,
    required this.cleaningAudioImports,
    required this.canCleanAudioImports,
    required this.onPickAudio,
    required this.onClearAudio,
    this.audioImportCacheStatus,
    this.audioImportCleanupTooltip,
    this.onCleanAudioImports,
    super.key,
  });

  final TextEditingController audioPathController;
  final SttAudioPathState audioPathState;
  final bool pickingAudio;
  final bool cleaningAudioImports;
  final bool canCleanAudioImports;
  final String? audioImportCacheStatus;
  final String? audioImportCleanupTooltip;
  final VoidCallback onPickAudio;
  final VoidCallback onClearAudio;
  final VoidCallback? onCleanAudioImports;

  @override
  Widget build(BuildContext context) {
    return MediaPathControls(
      controller: audioPathController,
      ready: audioPathState.ready,
      status: audioPathState.status,
      cacheStatus: audioImportCacheStatus,
      unsupportedText: _supportedSttAudioText,
      labelText: 'Audio file',
      chooseTooltip: 'Choose audio file',
      clearTooltip: 'Clear audio file',
      cleanTooltip: audioImportCleanupTooltip ?? 'Clean old STT audio imports',
      chooseIcon: pickingAudio ? Icons.hourglass_top : Icons.folder_open,
      cleaningImports: cleaningAudioImports,
      onPick: pickingAudio ? null : onPickAudio,
      onCleanImports:
          pickingAudio || cleaningAudioImports || !canCleanAudioImports
          ? null
          : onCleanAudioImports,
      onClear: audioPathController.text.trim().isEmpty ? null : onClearAudio,
    );
  }
}

final String _supportedSttAudioText =
    'Supported: ${supportedSttAudioExtensions.map((item) => item.toUpperCase()).join(', ')}';
