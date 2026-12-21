import 'package:flutter/material.dart';

import '../models/example_models.dart';
import '../services/stt_audio_files.dart';
import '../services/vision_image_files.dart';
import 'generated_tokens_control.dart';
import 'run_mode_control.dart';
import 'stacked_controls.dart';
import 'stt_mode_controls.dart';
import 'tts_mode_controls.dart';
import 'vision_mode_controls.dart';

export 'run_mode_control.dart' show runModeIcon;

class ChatModeControls extends StatelessWidget {
  const ChatModeControls({
    required this.runMode,
    required this.ttsOutputMode,
    required this.maxGeneratedTokens,
    required this.voiceController,
    required this.sttAudioPathController,
    required this.sttAudioPathState,
    required this.visionImagePathController,
    required this.visionImagePathState,
    required this.pickingSttAudio,
    required this.pickingVisionImage,
    this.cleaningSttAudioImports = false,
    this.cleaningVisionImageImports = false,
    this.cleaningTtsAudioOutputs = false,
    this.sttAudioImportCacheStatus,
    this.canCleanSttAudioImports = true,
    this.sttAudioImportCleanupTooltip,
    this.visionImageImportCacheStatus,
    this.canCleanVisionImageImports = true,
    this.visionImageImportCleanupTooltip,
    this.ttsPlaybackAudioCacheStatus,
    this.canCleanTtsAudioOutputs = true,
    this.ttsPlaybackAudioCleanupTooltip,
    required this.onRunModeChanged,
    required this.onTtsOutputModeChanged,
    required this.onMaxGeneratedTokensChanged,
    required this.onMaxGeneratedTokensChangeEnd,
    required this.onPickSttAudio,
    required this.onClearSttAudio,
    this.onCleanSttAudioImports,
    required this.onPickVisionImage,
    required this.onClearVisionImage,
    this.onCleanVisionImageImports,
    this.onCleanTtsAudioOutputs,
    super.key,
  });

  final RunMode runMode;
  final TtsOutputMode ttsOutputMode;
  final int maxGeneratedTokens;
  final TextEditingController voiceController;
  final TextEditingController sttAudioPathController;
  final SttAudioPathState sttAudioPathState;
  final TextEditingController visionImagePathController;
  final VisionImagePathState visionImagePathState;
  final bool pickingSttAudio;
  final bool pickingVisionImage;
  final bool cleaningSttAudioImports;
  final bool cleaningVisionImageImports;
  final bool cleaningTtsAudioOutputs;
  final String? sttAudioImportCacheStatus;
  final bool canCleanSttAudioImports;
  final String? sttAudioImportCleanupTooltip;
  final String? visionImageImportCacheStatus;
  final bool canCleanVisionImageImports;
  final String? visionImageImportCleanupTooltip;
  final String? ttsPlaybackAudioCacheStatus;
  final bool canCleanTtsAudioOutputs;
  final String? ttsPlaybackAudioCleanupTooltip;
  final ValueChanged<RunMode> onRunModeChanged;
  final ValueChanged<TtsOutputMode> onTtsOutputModeChanged;
  final ValueChanged<int> onMaxGeneratedTokensChanged;
  final ValueChanged<int> onMaxGeneratedTokensChangeEnd;
  final VoidCallback onPickSttAudio;
  final VoidCallback onClearSttAudio;
  final VoidCallback? onCleanSttAudioImports;
  final VoidCallback onPickVisionImage;
  final VoidCallback onClearVisionImage;
  final VoidCallback? onCleanVisionImageImports;
  final VoidCallback? onCleanTtsAudioOutputs;

  @override
  Widget build(BuildContext context) {
    return StackedControls(
      children: [
        RunModeControl(runMode: runMode, onRunModeChanged: onRunModeChanged),
        if (runMode == RunMode.stt) ...[
          SttModeControls(
            audioPathController: sttAudioPathController,
            audioPathState: sttAudioPathState,
            pickingAudio: pickingSttAudio,
            cleaningAudioImports: cleaningSttAudioImports,
            canCleanAudioImports: canCleanSttAudioImports,
            audioImportCacheStatus: sttAudioImportCacheStatus,
            audioImportCleanupTooltip: sttAudioImportCleanupTooltip,
            onPickAudio: onPickSttAudio,
            onClearAudio: onClearSttAudio,
            onCleanAudioImports: onCleanSttAudioImports,
          ),
        ] else if (runMode == RunMode.vision) ...[
          VisionModeControls(
            imagePathController: visionImagePathController,
            imagePathState: visionImagePathState,
            pickingImage: pickingVisionImage,
            cleaningImageImports: cleaningVisionImageImports,
            canCleanImageImports: canCleanVisionImageImports,
            maxGeneratedTokens: maxGeneratedTokens,
            imageImportCacheStatus: visionImageImportCacheStatus,
            imageImportCleanupTooltip: visionImageImportCleanupTooltip,
            onPickImage: onPickVisionImage,
            onClearImage: onClearVisionImage,
            onCleanImageImports: onCleanVisionImageImports,
            onMaxGeneratedTokensChanged: onMaxGeneratedTokensChanged,
            onMaxGeneratedTokensChangeEnd: onMaxGeneratedTokensChangeEnd,
          ),
        ] else if (runMode == RunMode.tts) ...[
          TtsModeControls(
            ttsOutputMode: ttsOutputMode,
            voiceController: voiceController,
            cleaningTtsAudioOutputs: cleaningTtsAudioOutputs,
            canCleanTtsAudioOutputs: canCleanTtsAudioOutputs,
            ttsPlaybackAudioCacheStatus: ttsPlaybackAudioCacheStatus,
            ttsPlaybackAudioCleanupTooltip: ttsPlaybackAudioCleanupTooltip,
            onTtsOutputModeChanged: onTtsOutputModeChanged,
            onCleanTtsAudioOutputs: onCleanTtsAudioOutputs,
          ),
        ] else
          GeneratedTokensControl(
            maxGeneratedTokens: maxGeneratedTokens,
            onMaxGeneratedTokensChanged: onMaxGeneratedTokensChanged,
            onMaxGeneratedTokensChangeEnd: onMaxGeneratedTokensChangeEnd,
          ),
      ],
    );
  }
}
